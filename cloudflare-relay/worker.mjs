const CODE = /^[A-F0-9]{12}$/;
const MAX = 8;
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
    if (u.pathname === "/health" && req.method === "GET") return reply({ ok:true, protocol:1 });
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
  constructor(ctx) { this.ctx = ctx; this.poses = new Map(); }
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
    const room={...BASE,id:host.code,name:host.title,started:host.started,capacity:host.capacity,host_id:"1",
      members:clients.map(([,p])=>({id:String(p.id),name:p.name,connected:true})),poses:[]};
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
    if (!p || typeof msg!=="string" || msg.length>1024) { ws.close(1008,"Bad message"); return; }
    let m; try { m=JSON.parse(msg); } catch { return; }
    if (!m || typeof m!=="object") return;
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
  webSocketClose(ws) {
    const p=ws.deserializeAttachment();
    if (!p) return;
    this.poses.delete(p.id);
    if (p.id===1) {
      for(const [other] of this.participants()) if(other!==ws) {
        this.send(other,{kind:"error",message:"Oda sahibi bağlantıyı kapattı."});
        try { other.close(1001,"Oda sahibi bağlantıyı kapattı."); } catch {}
      }
    } else this.lobby(ws);
  }
  webSocketError(ws) { try { ws.close(1011,"Connection error"); } catch {} }
}
