import test from "node:test";
import assert from "node:assert/strict";
import { GarageRoom, default as worker } from "./worker.mjs";

test("only explicit WebSocket routes, validated inputs, and server-assigned codes", async()=>{
  let last;
  const env={ROOMS:{idFromName:x=>x,get:id=>({fetch(req){last={id,u:new URL(req.url)};return new Response("upgraded");}})}};
  const go=p=>worker.fetch(new Request("https://test.invalid"+p,{headers:{Upgrade:"websocket"}}),env);
  assert.equal((await go("/health")).status,200);
  assert.equal((await go("/v1/create?name=Host&title=Bright%20Garage&capacity=9")).status,400);
  assert.equal((await go("/v1/join/ABC")).status,404);
  assert.equal((await go("/v1/create?name=Host&title=Bright%20Garage&capacity=8&room_code=EVIL")).status,200);
  assert.match(last.id,/^[0-9A-F]{12}$/);
  assert.equal(last.u.searchParams.get("room_code"),last.id);
});

test("actual Durable Object event handlers enforce capacity, start authority and pose identity",async()=>{
  class Endpoint {
    #data; readyState=1; messages=[];
    send(s){this.messages.push(JSON.parse(s));}
    close(){this.readyState=3;}
    serializeAttachment(x){this.#data=structuredClone(x);}
    deserializeAttachment(){return this.#data&&structuredClone(this.#data);}
  }
  const NativeResponse=globalThis.Response;
  globalThis.Response=class extends NativeResponse { constructor(body,opt){super(body,opt?.status===101?{status:200}:opt);}};
  globalThis.WebSocketPair=class {0=new Endpoint();1=new Endpoint();};
  const all=[],ctx={getWebSockets:()=>all,acceptWebSocket:ws=>all.push(ws)};
  const room=new GarageRoom(ctx);
  try {
    const call=p=>room.fetch(new Request("https://local.invalid"+p));
    await call("/v1/join/ABCDEF123456?name=Ghost");
    assert.equal(all.at(-1).messages[0].kind,"error");
    await call("/v1/create?name=Host&title=Room&capacity=2&room_code=ABCDEF123456");
    const host=all.at(-1);
    await call("/v1/join/ABCDEF123456?name=Friend");
    const friend=all.at(-1);
    assert.equal(host.messages.at(-1).room.members.length,2);
    assert.equal(friend.messages.at(-1).id,2);
    await call("/v1/join/ABCDEF123456?name=Extra");
    assert.match(all.at(-1).messages[0].message,/dolu/);
    room.webSocketMessage(friend,JSON.stringify({kind:"start"}));
    assert.equal(host.messages.at(-1).room.started,false);
    room.webSocketMessage(host,JSON.stringify({kind:"start"}));
    assert.equal(friend.messages.at(-1).room.started,true);
    room.webSocketMessage(friend,JSON.stringify({kind:"pose",pose:{user_id:"1",x:1,y:0,z:2,yaw:0,avatar:1,animation:"walk"}}));
    assert.deepEqual(host.messages.at(-1).pose,{user_id:"2",x:1,y:0,z:2,yaw:0,crouch:0,avatar:1,animation:"walk"});
    await call("/v1/join/ABCDEF123456?name=Late");
    assert.match(all.at(-1).messages[0].message,/başlamış/);
    room.webSocketClose(host);
    assert.equal(friend.readyState,3);
  } finally {
    globalThis.Response=NativeResponse;
    delete globalThis.WebSocketPair;
  }
});
