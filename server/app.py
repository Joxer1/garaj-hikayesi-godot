"""Garaj guest identity, saves and authoritative single-process lobby."""
from collections import defaultdict, deque
from contextlib import asynccontextmanager, contextmanager
import asyncio
import hashlib
import hmac
import json
import math
import os
import secrets
import sqlite3
import time
from pathlib import Path
from uuid import uuid4

from fastapi import Body, FastAPI, HTTPException, Request, WebSocket, WebSocketDisconnect
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

DB = Path(os.getenv("GARAGE_DB", "data/garage.sqlite3"))
ORIGINS = tuple(s.strip().rstrip("/") for s in os.getenv("GARAGE_ORIGINS", "http://localhost:8060,http://127.0.0.1:8060,http://localhost:8000,http://127.0.0.1:8000").split(",") if s.strip())
MODES = {"free", "economy", "competitive"}
MAPS = {"showroom"}
CATALOG = {c["id"]: c for c in [
    {"id":"city", "name":"City Compact", "price":7200,"resale":6000},
    {"id":"coupe", "name":"Grand Tour Coupé", "price":13200,"resale":11300},
    {"id":"utility", "name":"Trail Utility", "price":9600,"resale":8200},
]}
START_MONEY = 25000
MAX_ROOMS, OFFLINE_GRACE = 100, 45
rooms, tickets, attempts = {}, {}, {}

@contextmanager
def db():
    conn = sqlite3.connect(DB)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys=ON")
    try:
        with conn:
            yield conn
    finally:
        conn.close()

@asynccontextmanager
async def lifespan(_):
    DB.parent.mkdir(parents=True, exist_ok=True)
    with db() as d:
        d.execute("PRAGMA journal_mode=WAL")
        d.executescript("""
            CREATE TABLE IF NOT EXISTS guest(id TEXT PRIMARY KEY,username TEXT NOT NULL);
            CREATE TABLE IF NOT EXISTS session(hash TEXT PRIMARY KEY,id TEXT NOT NULL REFERENCES guest(id),expires INTEGER NOT NULL);
            CREATE TABLE IF NOT EXISTS save(id TEXT PRIMARY KEY,uid TEXT NOT NULL REFERENCES guest(id),data TEXT NOT NULL,updated INTEGER NOT NULL);
            CREATE INDEX IF NOT EXISTS save_uid ON save(uid,updated);
        """)
        d.execute("DELETE FROM session WHERE expires<?",(int(time.time()),))
    task = asyncio.create_task(cleanup_loop())
    try:
        yield
    finally:
        task.cancel()

app = FastAPI(lifespan=lifespan, docs_url=None, redoc_url=None, openapi_url=None)
app.add_middleware(CORSMiddleware,allow_origins=ORIGINS,allow_methods=["GET","POST","PUT","DELETE"],allow_headers=["Authorization","Content-Type"])

def error(status,code):
    raise HTTPException(status,detail=code)

@app.middleware("http")
async def wrappers(req, call):
    if req.url.path.startswith("/api/"):
        try:
            if int(req.headers.get("content-length","0")) > 131072:
                return JSONResponse({"detail":"request_too_large"},status_code=413)
        except ValueError:
            return JSONResponse({"detail":"invalid_body"},status_code=400)
    response = await call(req)
    if req.url.path.startswith("/api/"):
        response.headers["Cache-Control"] = "no-store"
    return response

def digest(s):
    return hashlib.sha256(s.encode()).hexdigest()

def auth(token):
    if not isinstance(token,str) or not 30 <= len(token) <= 100:
        raise ValueError("invalid_session")
    with db() as d:
        row = d.execute("SELECT guest.id,username FROM session JOIN guest ON guest.id=session.id WHERE hash=? AND expires>?",(digest(token),int(time.time()))).fetchone()
    if row is None:
        raise ValueError("invalid_session")
    return {**dict(row),"level":1,"avatar_url":""}

def who(req):
    try:
        return auth(req.headers.get("authorization","").removeprefix("Bearer "))
    except ValueError as e:
        error(401,str(e))

def field(payload,key,minimum,maximum):
    value=payload.get(key,"")
    if not isinstance(value,str) or not minimum<=len(value.strip())<=maximum or any(ord(c)<32 or ord(c)==127 for c in value):
        error(422,f"invalid_{key}")
    return value.strip()

def count(value,minval,maxval,key):
    if type(value) is not int or not minval<=value<=maxval:
        error(422,f"invalid_{key}")
    return value

def throttle(key, limit, window):
    now=time.monotonic()
    log=attempts.setdefault(key,deque())
    while log and now-log[0]>=window: log.popleft()
    if len(log)>=limit: error(429,"too_many_requests")
    log.append(now)

@app.get("/api/health")
async def health():
    return {"ok":True}

@app.post("/api/auth/guest")
async def guest(req:Request,payload:dict=Body(...)):
    throttle(("guest",req.client.host if req.client else "unknown"),30,60)
    username=field(payload,"username",2,24)
    uid,token=uuid4().hex,secrets.token_urlsafe(32)
    with db() as d:
        d.execute("INSERT INTO guest VALUES(?,?)",(uid,username))
        d.execute("INSERT INTO session VALUES(?,?,?)",(digest(token),uid,int(time.time())+90*86400))
    return {"token":token,"user":{"id":uid,"username":username,"level":1,"avatar_url":""}}

@app.get("/api/auth/me")
async def me(req:Request):
    return {"user":who(req)}

@app.post("/api/auth/logout")
async def logout(req:Request):
    user=who(req)
    with db() as d:
        d.execute("DELETE FROM session WHERE hash=?",(digest(req.headers["authorization"].removeprefix("Bearer ")),))
    for code, item in list(tickets.items()):
        if item[1] == user["id"]: tickets.pop(code,None)
    for room in list(rooms.values()):
        if user["id"] in room["members"]: await depart(room,user["id"],"logged_out")
    return {"ok":True}

def save_data(payload):
    name=field(payload,"name",1,50)
    state=payload.get("state",{})
    if not isinstance(state,dict):
        error(422,"invalid_state")
    data={"name":name,"state":state}
    for key in ("play_seconds","car_count","garage_value","money"):
        data[key]=count(payload.get(key,0),-1000000000 if key=="money" else 0,1000000000,key)
    try:
        value=json.dumps(data,allow_nan=False,ensure_ascii=False)
    except (TypeError,ValueError,RecursionError):
        error(422,"invalid_state")
    if len(value.encode())>100000:
        error(413,"save_too_large")
    return data,value

def save_public(row):
    return {"id":row["id"],"updated_at":row["updated"],**json.loads(row["data"])}

@app.get("/api/saves")
async def saves(req:Request):
    uid=who(req)["id"]
    with db() as d:
        return {"saves":[save_public(r) for r in d.execute("SELECT * FROM save WHERE uid=? ORDER BY updated DESC,id",(uid,))]}

@app.post("/api/saves")
async def new_save(req:Request,payload:dict=Body(...)):
    uid=who(req)["id"]
    data,value=save_data(payload)
    sid,now=uuid4().hex,int(time.time())
    with db() as d:
        if d.execute("SELECT COUNT(*) FROM save WHERE uid=?",(uid,)).fetchone()[0]>=30: error(409,"save_limit")
        d.execute("INSERT INTO save VALUES(?,?,?,?)",(sid,uid,value,now))
    return {"save":{"id":sid,"updated_at":now,**data}}

@app.put("/api/saves/{sid}")
async def update_save(sid:str,req:Request,payload:dict=Body(...)):
    uid=who(req)["id"]
    data,value=save_data(payload)
    now=int(time.time())
    with db() as d:
        if not d.execute("UPDATE save SET data=?,updated=? WHERE id=? AND uid=?",(value,now,sid,uid)).rowcount: error(404,"save_not_found")
    return {"save":{"id":sid,"updated_at":now,**data}}

@app.delete("/api/saves/{sid}")
async def delete_save(sid:str,req:Request):
    uid=who(req)["id"]
    with db() as d:
        if not d.execute("DELETE FROM save WHERE id=? AND uid=?",(sid,uid)).rowcount: error(404,"save_not_found")
    return {"ok":True}

def brief(r):
    owner=r["members"].get(r["owner_id"],{})
    return {**{k:r[k] for k in ("id","name","mode","map","limit","started","owner_id")},
            "owner":owner.get("username",""),"count":len(r["members"]),"locked":bool(r["salt"])}

def snapshot(r):
    return {**brief(r),"members":[{**u, "connected":uid in r["sockets"]} for uid,u in r["members"].items()],
            "state":{"money":r["money"],"cars":list(r["cars"]),"sales":r["sales"],"level":1+r["sales"]//5,
                     "owned_cars":[CATALOG[c] for c in r["cars"]],"listings":list(r["listings"].values())},
            "office_user_id":r["office_user_id"],
            "poses":list(r["poses"].values()),"vehicles":list(r["vehicles"].values())}

async def send(ws,event):
    try:
        await asyncio.wait_for(ws.send_json(event),2.0)
    except (RuntimeError,WebSocketDisconnect,TimeoutError,OSError):
        pass

async def broadcast(r,event):
    await asyncio.gather(*(send(ws,event) for ws in tuple(r["sockets"].values())))

async def state_changed(r):
    r["version"]+=1
    await broadcast(r,{"type":"room","room":{**snapshot(r),"version":r["version"]}})

def release_office(r,uid):
    if r["office_user_id"]!=uid: return False
    r["office_user_id"]=""
    return True

async def office_changed(r):
    await broadcast(r,{"type":"office","user_id":r["office_user_id"]})

async def disconnect(ws,reason):
    if ws is None: return
    await send(ws,{"type":"closed","reason":reason})
    try:
        await ws.close(code=4000,reason=reason)
    except (RuntimeError,WebSocketDisconnect,OSError):
        pass

async def depart(r,uid,reason):
    if uid==r["owner_id"]:
        rooms.pop(r["id"],None)
        sockets=list(r["sockets"].values())
        r["sockets"].clear()
        await asyncio.gather(*(disconnect(ws,reason if reason in ("host_closed","host_offline") else "host_left") for ws in sockets))
        return
    socket=r["sockets"].pop(uid,None)
    r["members"].pop(uid,None)
    r["offline"].pop(uid,None)
    r["poses"].pop(uid,None)
    office_released=release_office(r,uid)
    for car,driver in list(r["drivers"].items()):
        if driver==uid: r["drivers"].pop(car,None)
    if office_released: await office_changed(r)
    await disconnect(socket,reason)
    await state_changed(r)

async def cleanup_loop():
    while True:
        await asyncio.sleep(4)
        now=time.monotonic()
        for code, (_,_,expiry) in list(tickets.items()):
            if now>expiry: tickets.pop(code,None)
        for key,log in list(attempts.items()):
            if not log or now-log[-1]>300: attempts.pop(key,None)
        for r in list(rooms.values()):
            if r["id"] not in rooms: continue
            for uid,t in list(r["offline"].items()):
                if now-t>OFFLINE_GRACE and uid not in r["sockets"]:
                    await depart(r,uid,"host_offline" if uid==r["owner_id"] else "offline")
                    if r["id"] not in rooms: break

def room_for(rid,uid=None,owner=False):
    r=rooms.get(rid)
    if r is None: error(404,"room_not_found")
    if uid and uid not in r["members"]: error(403,"not_member")
    if owner and r["owner_id"]!=uid: error(403,"host_only")
    return r

def password_hash(password,salt):
    return hashlib.scrypt(password.encode(),salt=salt,n=2**14,r=8,p=1)

@app.get("/api/rooms")
async def room_list():
    return {"rooms":[brief(r) for r in rooms.values()]}

@app.get("/api/catalog")
async def catalog():
    return {"cars":list(CATALOG.values())}

@app.post("/api/rooms")
async def create_room(req:Request,payload:dict=Body(...)):
    user=who(req); uid=user["id"]
    throttle(("create",uid),8,60)
    if len(rooms)>=MAX_ROOMS: error(503,"room_limit")
    if any(uid in r["members"] for r in rooms.values()): error(409,"already_in_room")
    name=field(payload,"name",2,50)
    mode=field(payload,"mode",1,30)
    game_map=field(payload,"map",1,30)
    if mode not in MODES or game_map not in MAPS: error(422,"invalid_mode_or_map")
    limit=count(payload.get("limit",8),2,8,"limit")
    password=field(payload,"password",0,64)
    salt=secrets.token_bytes(16) if password else b""
    hashed=await asyncio.to_thread(password_hash,password,salt) if password else b""
    if len(rooms)>=MAX_ROOMS: error(503,"room_limit")
    if any(uid in r["members"] for r in rooms.values()): error(409,"already_in_room")
    rid=uuid4().hex
    r={"id":rid,"name":name,"mode":mode,"map":game_map,"limit":limit,"started":False,"owner_id":uid,
       "salt":salt,"password":hashed,"members":{uid:user},"offline":{uid:time.monotonic()},"sockets":{},
       "poses":{},"vehicles":{},"drivers":{},"money":START_MONEY,"cars":set(),"sales":0,"banned":set(),"version":0,
       "office_user_id":"","listings":{}}
    rooms[rid]=r
    return {"room":snapshot(r)}

@app.post("/api/rooms/{rid}/join")
async def join(rid:str,req:Request,payload:dict=Body(default={})):
    user=who(req); uid=user["id"]
    throttle(("join",uid,req.client.host if req.client else "?"),12,60)
    r=room_for(rid)
    if uid in r["members"]: return {"room":snapshot(r)}
    if uid in r["banned"]: error(403,"removed_from_room")
    if any(uid in other["members"] for other in rooms.values()): error(409,"already_in_room")
    if r["started"]: error(409,"room_started")
    if len(r["members"])>=r["limit"]: error(409,"room_full")
    if r["salt"]:
        password=field(payload,"password",0,64)
        hashed=await asyncio.to_thread(password_hash,password,r["salt"])
        if not hmac.compare_digest(hashed,r["password"]): error(403,"invalid_room_password")
        if rooms.get(rid) is not r: error(404,"room_not_found")
        if uid in r["members"]: return {"room":snapshot(r)}
        if uid in r["banned"]: error(403,"removed_from_room")
        if r["started"]: error(409,"room_started")
        if len(r["members"])>=r["limit"]: error(409,"room_full")
        if any(uid in other["members"] for other in rooms.values()): error(409,"already_in_room")
    r["members"][uid]=user
    r["offline"][uid]=time.monotonic()
    await state_changed(r)
    return {"room":snapshot(r)}

@app.get("/api/rooms/{rid}")
async def room_info(rid:str,req:Request):
    return {"room":snapshot(room_for(rid,who(req)["id"]))}

@app.post("/api/rooms/{rid}/ticket")
async def ticket(rid:str,req:Request):
    uid=who(req)["id"]
    room_for(rid,uid)
    throttle(("ticket",uid),24,60)
    ticket=secrets.token_urlsafe(32)
    tickets[ticket]=(rid,uid,time.monotonic()+20)
    return {"ticket":ticket}

@app.post("/api/rooms/{rid}/{action}")
async def room_action(rid:str,action:str,req:Request,payload:dict=Body(default={})):
    uid=who(req)["id"]
    if action not in ("leave","close","start","limit","kick"): error(404,"unknown_action")
    r=room_for(rid,uid,owner=action!="leave")
    if action in ("leave","close"):
        await depart(r,uid,"host_closed" if action=="close" else "left")
        return {"ok":True}
    if action=="kick":
        target=field(payload,"user_id",1,64)
        if target==uid or target not in r["members"]: error(422,"invalid_target")
        r["banned"].add(target)
        await depart(r,target,"kicked")
    elif action=="limit":
        limit=count(payload.get("limit"),2,8,"limit")
        if limit<len(r["members"]): error(409,"below_room_count")
        r["limit"]=limit
        await state_changed(r)
    elif action=="start":
        r["started"]=True
        await state_changed(r)
    return {"ok":True,"room":snapshot(r)}

def num(raw, bound):
    if type(raw) not in (int,float) or abs(raw)>bound or not math.isfinite(raw):
        raise ValueError("invalid_pose")
    return float(raw)

def listing_field(data,key,maximum,minimum=0):
    value=data.get(key,"")
    if not isinstance(value,str) or not minimum<=len(value.strip())<=maximum:
        raise ValueError("invalid_listing")
    return value.strip()

def listing_integer(data,key,minimum,maximum):
    value=data.get(key)
    if type(value) is not int or not minimum<=value<=maximum:
        raise ValueError("invalid_listing")
    return value

@app.websocket("/ws/{rid}")
async def socket(ws:WebSocket,rid:str):
    origin=ws.headers.get("origin")
    if origin and origin.rstrip("/") not in ORIGINS and origin.split("://",1)[-1]!=ws.headers.get("host"):
        await ws.close(code=4403); return
    r=rooms.get(rid)
    grant=tickets.pop(ws.query_params.get("ticket"),None)
    try:
        token=ws.headers.get("authorization","").removeprefix("Bearer ")
        if grant and grant[0]==rid and grant[2]>=time.monotonic():
            uid=grant[1]
        elif token:
            uid=auth(token)["id"]
        else:
            raise ValueError
        if r is None or uid not in r["members"]: raise ValueError
    except ValueError:
        await ws.close(code=4401); return
    await ws.accept()
    if rooms.get(rid) is not r or uid not in r["members"]:
        await ws.close(code=4401); return
    old=r["sockets"].get(uid)
    r["sockets"][uid]=ws
    r["offline"].pop(uid,None)
    if old:
        if release_office(r,uid): await office_changed(r)
        await disconnect(old,"replaced")
    await state_changed(r)
    last_pose=last_vehicle=0.0
    received=deque()
    try:
        while uid in r["members"] and r["sockets"].get(uid) is ws and rooms.get(rid) is r:
            raw=await ws.receive_text()
            if r["sockets"].get(uid) is not ws or rooms.get(rid) is not r: break
            now=time.monotonic()
            while received and now-received[0]>=1: received.popleft()
            if len(raw)>8192 or len(received)>=90:
                await ws.close(code=4408); break
            received.append(now)
            try:
                msg=json.loads(raw)
                if not isinstance(msg,dict): raise ValueError("invalid_message")
                kind=msg.get("type")
                if kind=="ping":
                    nonce=msg.get("nonce",0)
                    if not isinstance(nonce,(float,int,str)) or len(str(nonce))>80 or (type(nonce) is float and not math.isfinite(nonce)): raise ValueError("invalid_nonce")
                    await send(ws,{"type":"pong","nonce":nonce}); continue
                if not r["started"]: raise ValueError("room_not_started")
                if kind=="pose":
                    if now-last_pose<0.048: continue
                    last_pose=now
                    avatar=msg.get("avatar",0)
                    if type(avatar) is not int or not 0<=avatar<=3: avatar=0
                    event={"type":"pose","user_id":uid,"avatar":avatar,"x":num(msg.get("x"),3000),
                           "y":num(msg.get("y"),1000),"z":num(msg.get("z"),3000),"yaw":num(msg.get("yaw"),20)}
                    event["crouch"] = max(0,min(1,num(msg.get("crouch",0),1)))
                    event["grounded"] = msg.get("grounded",True) is True
                    animation=msg.get("animation","idle")
                    if animation in ("idle","walk","run","interact","drive"): event["animation"]=animation
                    r["poses"][uid]=event
                    await broadcast(r,event); continue
                if kind=="office_enter":
                    if r["office_user_id"] not in ("",uid): raise ValueError("office_in_use")
                    if uid in r["drivers"].values(): raise ValueError("vehicle_in_use")
                    if r["office_user_id"]==uid:
                        await send(ws,{"type":"office","user_id":uid}); continue
                    r["office_user_id"]=uid
                    await office_changed(r)
                    await state_changed(r)
                    continue
                if kind=="office_exit":
                    if not release_office(r,uid): raise ValueError("not_office_user")
                    await office_changed(r)
                    await state_changed(r)
                    continue
                car=msg.get("car_id")
                if not isinstance(car,str) or car not in CATALOG: raise ValueError("invalid_car")
                offer=CATALOG[car]
                if kind=="inspect":
                    await broadcast(r,{"type":"inspect","user_id":uid,"car":offer})
                elif kind=="buy":
                    if car in r["cars"]: raise ValueError("already_owned")
                    if r["money"]<offer["price"]: raise ValueError("insufficient_balance")
                    r["money"]-=offer["price"]
                    r["cars"].add(car)
                    await state_changed(r)
                elif kind=="sell":
                    if car not in r["cars"]: raise ValueError("not_owned")
                    if car in r["drivers"]: raise ValueError("vehicle_in_use")
                    r["money"]+=offer["resale"]
                    r["cars"].remove(car)
                    r["listings"].pop(car,None)
                    r["vehicles"].pop(car,None)
                    r["sales"]+=1
                    await state_changed(r)
                elif kind=="vehicle_enter":
                    if car not in r["cars"]: raise ValueError("not_owned")
                    if car in r["drivers"] or uid in r["drivers"].values(): raise ValueError("vehicle_in_use")
                    if r["office_user_id"]==uid: raise ValueError("office_in_use")
                    r["drivers"][car]=uid
                    await broadcast(r,{"type":"vehicle_enter","car_id":car,"user_id":uid})
                elif kind=="vehicle_exit":
                    if r["drivers"].get(car)!=uid: raise ValueError("not_driver")
                    r["drivers"].pop(car)
                    await broadcast(r,{"type":"vehicle_exit","car_id":car,"user_id":uid})
                elif kind=="vehicle_pose":
                    if r["drivers"].get(car)!=uid: raise ValueError("not_driver")
                    if now-last_vehicle<0.048: continue
                    last_vehicle=now
                    event={"type":"vehicle_pose","car_id":car,"user_id":uid,"x":num(msg.get("x"),3000),
                           "y":num(msg.get("y"),1000),"z":num(msg.get("z"),3000),"yaw":num(msg.get("yaw"),20)}
                    r["vehicles"][car]=event
                    await broadcast(r,event)
                elif kind=="interact":
                    await broadcast(r,{"type":"inspect","user_id":uid,"car":offer})
                elif kind=="office_listing_create":
                    if r["office_user_id"]!=uid: raise ValueError("not_office_user")
                    if car not in r["cars"]: raise ValueError("not_owned")
                    if car in r["listings"]: raise ValueError("already_listed")
                    r["listings"][car]={
                        "car_id":car,
                        "title":listing_field(msg,"title",80,2),
                        "description":listing_field(msg,"description",500),
                        "price":listing_integer(msg,"price",1,10_000_000),
                        "mileage":listing_integer(msg,"mileage",0,2_000_000),
                        "year":listing_integer(msg,"year",1886,2100),
                        "condition":listing_field(msg,"condition",40,1),
                        "published_at":int(time.time()),
                    }
                    await state_changed(r)
                elif kind=="office_listing_remove":
                    if r["office_user_id"]!=uid: raise ValueError("not_office_user")
                    if car not in r["listings"]: raise ValueError("listing_not_found")
                    r["listings"].pop(car)
                    await state_changed(r)
                else: raise ValueError("unknown_event")
            except (ValueError,RecursionError) as e:
                detail=str(e)
                await send(ws,{"type":"error","error":detail if detail.isidentifier() else "invalid_message"})
    except (WebSocketDisconnect,RuntimeError):
        pass
    finally:
        if r["sockets"].get(uid) is ws:
            r["sockets"].pop(uid,None)
            r["offline"][uid]=time.monotonic()
            office_released=release_office(r,uid)
            for car,driver in list(r["drivers"].items()):
                if driver==uid: r["drivers"].pop(car,None)
            if office_released: await office_changed(r)
            await state_changed(r)

# Include after API and websocket routes so that the static frontend cannot
# consume requests intended for the backend.
asset_path = os.getenv("GARAGE_STATIC_DIR")
if asset_path:
    from starlette.staticfiles import StaticFiles
    app.mount("/", StaticFiles(directory=asset_path, html=True),name="web")
