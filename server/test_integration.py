"""Exercise HTTP/WS against a running server with two independent identities."""
import asyncio
import json
import os
import urllib.request
import urllib.error
import unittest
from uuid import uuid4

import websockets

BASE=os.getenv("GARAGE_TEST_URL","http://127.0.0.1:8000")
WS="ws"+BASE[4:]

def request(path, data=None, token=None, method=None, code=200):
    headers={"Content-Type":"application/json"}
    if token: headers["Authorization"]="Bearer "+token
    req=urllib.request.Request(BASE+"/api"+path,None if data is None else json.dumps(data).encode(),headers,method=method)
    try:
        response=urllib.request.urlopen(req,timeout=6)
    except urllib.error.HTTPError as e:
        response=e
    with response:
        actual=response.code
        result=json.load(response)
        assert actual==code, f"{req.get_method()} {path}: expected {code} got {actual}: {result}"
        return result

def guest():
    return request("/auth/guest",{"username":"Test "+uuid4().hex[:7]})

def ticket(r,t):
    value=request(f"/rooms/{r}/ticket",{},t)["ticket"]
    return f"{WS}/ws/{r}?ticket={value}"

async def event(ws,kind,predicate=lambda _:True):
    for _ in range(30):
        frame=json.loads(await asyncio.wait_for(ws.recv(),3))
        if frame["type"]==kind and predicate(frame): return frame
    raise AssertionError(f"no {kind} event")

class EndToEnd(unittest.IsolatedAsyncioTestCase):
    async def test_two_clients(self):
        a,b,c=[guest() for _ in range(3)]
        ta,tb,tc=[x["token"] for x in (a,b,c)]
        ua,ub=[x["user"]["id"] for x in (a,b)]
        self.assertNotEqual(ta,tb)
        self.assertEqual(request("/auth/me",token=ta)["user"]["id"],ua)
        save=request("/saves",{"name":"Bir","state":{"checkpoint":42},"money":500},ta)["save"]
        self.assertEqual(request("/saves",token=tb)["saves"],[])
        request("/saves/"+save["id"],{},tb,"DELETE",404)
        self.assertEqual(request("/saves",token=ta)["saves"][0]["state"]["checkpoint"],42)
        request("/saves/"+save["id"],{"name":"İki","state":{"checkpoint":43}},ta,"PUT")
        self.assertEqual(request("/saves",token=ta)["saves"][0]["name"],"İki")
        request("/saves/"+save["id"],token=ta,method="DELETE")
        self.assertEqual(request("/saves",token=ta)["saves"],[])
        r=request("/rooms",{"name":"Entegrasyon","mode":"economy","map":"showroom","limit":2,"password":"private"},ta)["room"]["id"]
        room=f"/rooms/{r}"
        async with websockets.connect(ticket(r,ta)) as wa:
            self.assertTrue(any(x["id"]==r for x in request("/rooms")["rooms"]))
            request(room+"/join",{"password":"bad"},tb,code=403)
            request(room+"/join",{"password":"private"},tb)
            request(room+"/join",{"password":"private"},tc,code=409)
            request(room+"/start",{},tb,code=403)
            request(room+"/limit",{"limit":3},ta)
            async with websockets.connect(ticket(r,tb)) as wb:
                request(room+"/start",{},ta)
                for sock in (wa,wb):
                    frame=await event(sock,"room",lambda m:m["room"]["started"])
                    self.assertEqual(frame["room"]["count"],2)
                await wa.send(json.dumps({"type":"ping","nonce":11}))
                self.assertEqual((await event(wa,"pong"))["nonce"],11)
                await wb.send(json.dumps({"type":"pose","x":1,"y":2,"z":3,"yaw":0.5,"avatar":2,"animation":"walk","user_id":ua}))
                self.assertEqual((await event(wa,"pose"))["user_id"],ub)
                await wa.send(json.dumps({"type":"buy","car_id":"city","price":1}))
                for sock in (wa,wb):
                    state=(await event(sock,"room",lambda m:"city" in m["room"]["state"]["cars"]))["room"]["state"]
                    self.assertEqual(state["money"],17800)
                await wb.send(json.dumps({"type":"inspect","car_id":"city"}))
                self.assertEqual((await event(wa,"inspect"))["car"]["id"],"city")
                await wa.send(json.dumps({"type":"vehicle_enter","car_id":"city"}))
                self.assertEqual((await event(wb,"vehicle_enter"))["user_id"],ua)
                move={"type":"vehicle_pose","car_id":"city","x":2,"y":0,"z":5,"yaw":0.1}
                await wb.send(json.dumps(move))
                self.assertEqual((await event(wb,"error"))["error"],"not_driver")
                await wa.send(json.dumps(move))
                self.assertEqual((await event(wb,"vehicle_pose"))["z"],5)
            async with websockets.connect(ticket(r,tb)) as wb:
                room_state=(await event(wb,"room"))["room"]
                self.assertTrue(room_state["started"])
                self.assertEqual(room_state["vehicles"][0]["z"],5)
                await wa.send(json.dumps({"type":"vehicle_exit","car_id":"city"}))
                await event(wb,"vehicle_exit")
                await wa.send(json.dumps({"type":"sell","car_id":"city","resale":99999}))
                state=(await event(wb,"room",lambda m:m["room"]["state"]["sales"]==1))["room"]["state"]
                self.assertEqual(state["money"],23800)
                request(room+"/kick",{"user_id":ub},ta)
                self.assertEqual((await event(wb,"closed"))["reason"],"kicked")
            request(room+"/join",{"password":"private"},tb,code=403)
            request(room+"/close",{},ta)
            self.assertEqual((await event(wa,"closed"))["reason"],"host_closed")
        request("/auth/logout",{},ta)
        request("/auth/me",token=ta,code=401)

if __name__=="__main__":
    unittest.main()
