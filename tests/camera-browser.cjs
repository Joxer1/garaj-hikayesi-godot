const {chromium}=require('playwright');
const assert=require('node:assert/strict');
(async()=>{
 const browser=await chromium.launch({executablePath:process.env.CHROME_BIN||'/tmp/garaj-chrome/chrome-headless-shell-linux64/chrome-headless-shell',args:['--no-sandbox','--disable-dev-shm-usage','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
 try{
 const p=await browser.newPage({viewport:{width:820,height:550}});
 const errors=[];p.on('pageerror',e=>errors.push(e.message));p.on('console',m=>{if(/SCRIPT ERROR|Parse Error/.test(m.text()))errors.push(m.text())});
 await p.addInitScript(()=>{
  if(window.top!==window)return;
  const t=new Date().toISOString();
  localStorage.setItem('garaj.saves.v1',JSON.stringify([{id:'cam',name:'Test',createdAt:t,updatedAt:t,state:{x:0,z:3.6,yaw:0,pitch:0,avatar:2,owned:[],money:25000}}]));
  localStorage.setItem('garaj.settings.v1',JSON.stringify({fpsLimit:30,quality:'low',shadowQuality:'low'}));
  window.cameraStates=[];window.addEventListener('message',e=>{if(e.data?.channel==='garaj-game'&&e.data.type==='state')window.cameraStates.push(e.data.state)});
 });
 await p.goto(process.env.GARAJ_TEST_URL || 'http://127.0.0.1:8108/');await p.getByRole('button',{name:'Oyuna Devam Et',exact:true}).click();
 await p.waitForFunction(()=>window.cameraStates.length>0,{},{timeout:55000});
 const read=()=>p.evaluate(()=>window.cameraStates.at(-1));
 const canvas=p.frameLocator('#game-frame').locator('canvas');
 await canvas.click({position:{x:410,y:275}});const scene=p.frames().find(f=>f.url().includes('v0-5-3.html'));
 await scene.waitForFunction(()=>document.pointerLockElement!==null,{},{timeout:12000});
 await p.waitForTimeout(220);
 let old=await read();
 await p.keyboard.down('w');
 await scene.evaluate(()=>{
  document.querySelector('canvas').dispatchEvent(new MouseEvent('mousemove',{bubbles:true,clientX:1,clientY:1,movementX:1400,movementY:-1690}));
 });
 await p.waitForFunction(z=>window.cameraStates.at(-1)?.z<z-.14,old.z);
 let now=await read();await p.keyboard.up('w');
 assert(Math.abs(now.yaw-old.yaw)<.035&&Math.abs(now.pitch-old.pitch)<.035,JSON.stringify([old,now]));
 await p.waitForTimeout(1450);
 let stopped=await read();assert(Math.abs(stopped.yaw-old.yaw)<.035&&Math.abs(stopped.pitch-old.pitch)<.035,JSON.stringify({old,stopped}));
 await p.keyboard.press('4');await p.waitForTimeout(1150);
 let afterKey=await read();assert(Math.abs(afterKey.yaw-stopped.yaw)<.04&&Math.abs(afterKey.z-stopped.z)<.25,JSON.stringify({stopped,afterKey}));
 await scene.evaluate(()=>{window.lookEvents=[];document.addEventListener('mousemove',e=>window.lookEvents.push({x:e.movementX,y:e.movementY,target:e.target.id}),true)});
 await p.mouse.move(468,272,{steps:8});
 const m=await scene.evaluate(()=>({events:window.lookEvents,lock:document.pointerLockElement?.id,focus:document.hasFocus()}));if(!m.events.some(e=>Math.abs(e.x)>0&&Math.hypot(e.x,e.y)<185))await scene.evaluate(()=>document.querySelector('canvas').dispatchEvent(new MouseEvent('mousemove',{bubbles:true,movementX:52,movementY:0})));console.log('Raw browser events inspected:',m.events.length,'pointer lock:',m.lock,'focus:',m.focus);
 await p.waitForFunction(y=>Math.abs(window.cameraStates.at(-1)?.yaw-y)>.035,afterKey.yaw,{timeout:7000});
 let afterAim=await read();assert(Math.abs(afterAim.yaw-afterKey.yaw)<.45);
 await scene.evaluate(()=>document.exitPointerLock());await scene.waitForFunction(()=>document.pointerLockElement===null);
 await scene.evaluate(()=>document.querySelector('canvas').dispatchEvent(new MouseEvent('mousemove',{bubbles:true,movementX:-900,movementY:530})));
 await p.waitForTimeout(1100);let afterUnlock=await read();assert(Math.abs(afterUnlock.yaw-afterAim.yaw)<.04&&Math.abs(afterUnlock.pitch-afterAim.pitch)<.04);
 assert.deepEqual(errors,[]);
 console.log('PASS walking + injected warp, normal pointer-lock aim, numeric keys cannot snap camera, unlock drops stale inputs');
 } finally {await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
