const CODE = /^[A-F0-9]{12}$/;
const MAX = 8;
const PHONE_LIMIT = 58000;
const CALL_TTL = 25000;
const KEY = /^[a-f0-9]{16}$/;
const B64 = /^[A-Za-z0-9+/]+={0,2}$/;
const audioValid = s => typeof s === "string" && s.length === 640 && B64.test(s);
const photoValid = s => typeof s === "string" && s.length >= 32 && s.length <= 57600 && s.length % 4 === 0 && B64.test(s);
const BASE = { mode: "Ortak galeri", map: "Galeri", state: { cars: [] }, vehicles: [] };
const reply = (payload, status = 200) => Response.json(payload, { status, headers: {"Cache-Control":"no-store"} });
const clean = (v, max) => {
  if (typeof v !== "string") return "";
  const s = v.trim();
  return s.length >= 2 && s.length <= max && !/[\p{Cc}\p{Cf}]/u.test(s) ? s : "";
};
function makeCode() {
  return Array.from(crypto.getRandomValues(new Uint8Array(6)), v=>v.toString(16).padStart(2,"0")).join("").toUpperCase();
}
export default {
  async fetch(req, env) {
    const u = new URL(req.url);
    if (u.pathname === "/health" && req.method === "GET") return reply({ ok:true, protocol:1, phone_protocol:1 });
    const create = u.pathname === "/v1/create";
    const candidate = u.pathname.match(/^\/v1\/join\/([^/]+)$/)?.[1] ?? "";
    if ((!create && !CODE.test(candidate)) || req.method !== "GET") return reply({error:"not_found"},404);
    if (req.headers.get("Upgrade")?.toLowerCase() !== "websocket") return reply({error:"websocket_required"},426);
    const name = clean(u.searchParams.get("name"),24);
    const title = clean(u.searchParams.get("title"),32);
    const capacity = Number(u.searchParams.get("capacity"));
    if (!name || (create && (!title || !Number.isInteger(capacity) || capacity < 2 || capacity > MAX))) return reply({error:"bad_input"},400);
    const code = create ? makeCode() : candidate;
    const internal = new URL(req.url);
    internal.searchParams.set("room_code", code);
    return env.ROOMS.get(env.ROOMS.idFromName(code)).fetch(new Request(internal,req));
  }
};

export class GarageRoom {
  constructor(ctx) { this.ctx = ctx; this.poses = new Map();
    this.phoneRate = new Map();
    this.pendingPhotos = new Map();
  }
  send(ws, event) { try { ws.send(JSON.stringify(event)); } catch {} }
  participants() {
    return this.ctx.getWebSockets().flatMap(ws=>{
      const p=ws.deserializeAttachment();
      return p && ws.readyState===1 ? [[ws,p]] : [];
    });
  }
  lobby(exclude) {
    const clients=this.participants().filter(([ws])=>ws!==exclude);
    const host=clients.find(([,p])=>p.id===1)?.[1];
    if (!host) return;
    const room={...BASE,id:host.code,name:host.title,started:host.started,capacity:host.capacity,host_id:"1",phone_protocol:1,
      members:clients.map(([,p])=>({id:String(p.id),name:p.name,connected:true,phone:p.phone===true})),poses:[]};
    for (const [ws,p] of clients) this.send(ws,{kind:"room",id:p.id,room});
  }
  async fetch(req) {
    const u=new URL(req.url), create=u.pathname==="/v1/create";
    const clients=this.participants();
    const host=clients.find(([,p])=>p.id===1)?.[1];
    const pair=new WebSocketPair();
    const [client, ws]=Object.values(pair);
    this.ctx.acceptWebSocket(ws);
    const reject=(message)=>{
      this.send(ws,{kind:"error",message});
      ws.close(1008,message);
      return new Response(null,{status:101,webSocket:client});
    };
    if (create && host) return reject("Oda oluşturulamadı, tekrar dene.");
    if (!create && !host) return reject("Oda bulunamadı. Kodu kontrol et.");
    if (!create && (host.started || clients.length>=host.capacity)) return reject(host.started?"Oyun başlamış. Yeni bir oda açın.":"Oda dolu.");
    const name=clean(u.searchParams.get("name"),24);
    if (!name) return reject("Oyuncu adı geçersiz.");
    let p;
    if (create) {
      // Stable object identity scopes each room. A separate random code is not generated here.
      p={id:1,name,title:clean(u.searchParams.get("title"),32),capacity:Number(u.searchParams.get("capacity")),
        started:false,code:u.searchParams.get("room_code"),last:0};
    } else {
      const used=new Set(clients.map(([,m])=>m.id));
      let id=2; while (used.has(id)) id++;
      p={id,name,last:0};
    }
    ws.serializeAttachment(p);
    this.lobby();
    return new Response(null,{status:101,webSocket:client});
  }
  webSocketMessage(ws,msg) {
    const p=ws.deserializeAttachment();
    if (!p || typeof msg!=="string" || msg.length>PHONE_LIMIT) { ws.close(1008,"Bad message"); return; }
    let m; try { m=JSON.parse(msg); } catch { return; }
    if (!m || typeof m!=="object") return;
    if (m.kind==="phone_hello" && msg.length<=256 && !p.phone) {
      p.phone=true; ws.serializeAttachment(p); this.lobby(); return;
    }
    if (m.kind==="phone") {
      if (p.phone) this.phone(ws,p,m,msg.length);
      return;
    }
    if (msg.length>1024) { ws.close(1008,"Bad message"); return; }
    if (m.kind==="start" && p.id===1 && !p.started) {
      p.started=true;ws.serializeAttachment(p);this.lobby();return;
    }
    if (m.kind!=="pose") return;
    const now=Date.now();
    if (now-(this.poses.get(p.id)??0)<120) return;
    const r=m.pose;
    if (!r || !["x","y","z","yaw"].every(k=>Number.isFinite(r[k]) && Math.abs(r[k])<=10000)) return;
    const clients=this.participants();
    if (!clients.find(([,entry])=>entry.id===1)?.[1].started) return;
    this.poses.set(p.id,now);
    const event={kind:"pose",pose:{user_id:String(p.id),x:r.x,y:r.y,z:r.z,yaw:r.yaw,
      crouch:Number.isFinite(r.crouch)?Math.min(1,Math.max(0,r.crouch)):0,
      avatar:Number.isInteger(r.avatar)&&r.avatar>=0&&r.avatar<=3?r.avatar:0,
      animation:["idle","walk","run"].includes(r.animation)?r.animation:"idle"}};
    for (const [other] of clients) if(other!==ws) this.send(other,event);
  }
  phoneEvent(ws, op, id, peer, extra={}) {
    if (!ws) return;
    this.send(ws,{kind:"phone",op,id,from:peer?.id??0,name:peer?.name??"",...extra});
  }
  closeCall(ws,p, reason="Arama sona erdi.") {
    if (!p?.call) return;
    const {id,to}=p.call;
    delete p.call;
    ws.serializeAttachment(p);
    const match=this.participants().find(([,x])=>x.id===to && x.call?.id===id && x.call.to===p.id);
    if (match) {
      const [other,q]=match;
      delete q.call; other.serializeAttachment(q);
      this.phoneEvent(other,"ended",id,p,{message:reason});
    }
    this.phoneEvent(ws,"ended",id,match?.[1],{message:reason});
  }
  phone(ws,p,m,size) {
    const now=Date.now();
    if (!Number.isInteger(m.to) || m.to===p.id || m.to<1 || m.to>MAX || typeof m.id!=="string" || !KEY.test(m.id)) return;
    if (m.op==="voice" && size>1024 || !["voice","photo"].includes(m.op) && size>512) return;
    const clients=this.participants();
    if (!clients.find(([,x])=>x.id===1)?.[1].started) return;
    const peer=clients.find(([,x])=>x.id===m.to && x.phone===true);
    let [other,q]=peer??[];
    const error=(message)=>this.phoneEvent(ws,"rejected",m.id,q??{id:m.to},{message});
    if (!peer) {
      if (m.op!=="voice") error("Oyuncu artık odada değil veya sürümü eski.");
      return;
    }
    if (p.call && p.call.until<=now) { this.closeCall(ws,p,"Arama süresi doldu."); p=ws.deserializeAttachment(); }
    if (q.call && q.call.until<=now) { this.closeCall(other,q,"Arama süresi doldu."); q=other.deserializeAttachment(); }
    const mutual = p.call?.id===m.id && p.call.to===q.id && q.call?.id===m.id && q.call.to===p.id;
    if (m.op==="voice") {
      if (!mutual || p.call.state!=="active" || q.call.state!=="active" || !audioValid(m.data)) return;
      const key="voice:"+p.id;
      const saved=this.phoneRate.get(key)??{at:now,credit:4};
      const credit=Math.min(4,saved.credit+Math.max(0,now-saved.at)/34);
      if (credit<1) return;
      this.phoneRate.set(key,{at:now,credit:credit-1});
      this.phoneEvent(other,"voice",m.id,p,{data:m.data});
      return;
    }
    if (m.op==="invite") {
      if (p.call || q.call) return error("Hat meşgul.");
      const key="invite:"+p.id;
      if (now-(this.phoneRate.get(key)??0)<1800) return error("Tekrar aramak için biraz bekle.");
      this.phoneRate.set(key,now);
      p.call={id:m.id,to:q.id,state:"out",until:now+CALL_TTL};
      q.call={id:m.id,to:p.id,state:"in",until:now+CALL_TTL};
      ws.serializeAttachment(p);other.serializeAttachment(q);
      this.phoneEvent(ws,"dialing",m.id,q);this.phoneEvent(other,"incoming",m.id,p);return;
    }
    if (m.op==="accept") {
      if (!mutual || p.call.state!=="in" || q.call.state!=="out") return;
      p.call.state="active";q.call.state="active";
      p.call.until=q.call.until=now+7200000;
      ws.serializeAttachment(p);other.serializeAttachment(q);
      this.phoneEvent(ws,"connected",m.id,q);this.phoneEvent(other,"connected",m.id,p);return;
    }
    if (m.op==="end") {
      if (mutual) this.closeCall(ws,p,p.call.state==="in"?"Arama reddedildi.":"Arama sona erdi.");
      return;
    }
    const key=p.id+":"+m.id;
    if (m.op==="photo") {
      if (!photoValid(m.data)) return error("Fotoğraf verisi geçersiz.");
      const send="photo:"+p.id, recv="receive:"+q.id;
      if (now-(this.phoneRate.get(send)??0)<2000 || now-(this.phoneRate.get(recv)??0)<1200) return error("Yeni fotoğraf için biraz bekle.");
      this.phoneRate.set(send,now);this.phoneRate.set(recv,now);
      for(const [k,v] of this.pendingPhotos) if(v.until<=now) this.pendingPhotos.delete(k);
      if (this.pendingPhotos.size>=64 || this.pendingPhotos.has(key)) return error("Fotoğraf sırası dolu.");
      this.pendingPhotos.set(key,{to:q.id,until:now+12000});
      this.phoneEvent(other,"photo",m.id,p,{data:m.data});return;
    }
    if (m.op==="photo_ok" || m.op==="photo_failed") {
      const ackKey=q.id+":"+m.id;
      const photo=this.pendingPhotos.get(ackKey);
      if (!photo || photo.to!==p.id || photo.until<=now) return;
      this.pendingPhotos.delete(ackKey);
      this.phoneEvent(other,m.op==="photo_ok"?"delivered":"rejected",m.id,p,
        {message:m.op==="photo_ok"?"Fotoğraf oyuncunun Galeri’sine ulaştı.":"Fotoğraf alıcının Galeri’sine kaydedilemedi."});
    }
  }
  webSocketClose(ws) {
    const p=ws.deserializeAttachment();
    if (!p) return;
    this.poses.delete(p.id);
    if (p.call) this.closeCall(ws,p,"Oyuncu bağlantıyı kapattı.");
    for(const k of ["voice","invite","photo","receive"]) this.phoneRate.delete(k+":"+p.id);
    for(const [k,v] of this.pendingPhotos) if(k.startsWith(p.id+":")||v.to===p.id) this.pendingPhotos.delete(k);
    if (p.id===1) {
      for(const [other] of this.participants()) if(other!==ws) {
        this.send(other,{kind:"error",message:"Oda sahibi bağlantıyı kapattı."});
        try { other.close(1001,"Oda sahibi bağlantıyı kapattı."); } catch {}
      }
    } else this.lobby(ws);
  }
  webSocketError(ws) { try { ws.close(1011,"Connection error"); } catch {} }
}
