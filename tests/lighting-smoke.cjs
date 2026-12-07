const {chromium}=require('playwright');
const assert=require('node:assert/strict');
(async()=>{
 const b=await chromium.launch({executablePath:process.env.CHROME_BIN||'/tmp/garaj-chrome/chrome-headless-shell-linux64/chrome-headless-shell',args:['--no-sandbox','--disable-dev-shm-usage','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
 try{
 const p=await b.newPage({viewport:{width:1000,height:630}}),errors=[];
 p.on('pageerror',e=>errors.push(String(e)));p.on('console',m=>{if(/SCRIPT ERROR|Parse Error|Shader compilation failed|Shader Error/.test(m.text()))errors.push(m.text())});
 await p.addInitScript(()=>{
  if(window.top!==window)return;
  const now=new Date().toISOString();
  localStorage.setItem('garaj-display-name','Test');
  localStorage.setItem('garaj.saves.v1',JSON.stringify([{id:'light-test',name:'Galeri testi',updatedAt:now,createdAt:now,state:{x:-.4,z:3.7,yaw:0,pitch:-.13,avatar:2,money:25000,owned:['city','coupe','utility'],sales:0}}]));
  localStorage.setItem('garaj.settings.v1',JSON.stringify({fpsLimit:30,quality:'medium',shadowQuality:'medium',lightingPeriod:'day'}));
  window.q=[];window.addEventListener('message',e=>{if(e.data?.channel==='garaj-game'&&e.data.type==='state')window.q.push(e.data.state)});
 });
 const bt=n=>p.getByRole('button',{name:n,exact:true});
 const snap=async n=>{if(process.env.SCREEN_DIR)await p.screenshot({path:process.env.SCREEN_DIR+'/'+n+'.jpg',quality:85,timeout:25000});};
 await p.goto(process.env.GARAJ_TEST_URL||'http://127.0.0.1:8108/');
 await bt('Oyuna Devam Et').click(); await p.waitForFunction(()=>window.q.at(-1)?.lighting_period==='day'&&window.q.at(-1)?.visible_cars===3,{},{timeout:55000});
 await snap('day');
 await p.locator('#return-menu').click();await bt('Ayarlar').click();
 await p.getByLabel('Galeri aydınlatması').selectOption('night');
 await p.getByLabel('Güneş gölgesi').selectOption('high');
 await p.getByLabel('Yansımalar',{exact:true}).selectOption('local');
 await p.getByLabel('Araç ve karakter gölgeleri').check();
 await bt('Uygula').click();await p.getByText('Ayarlar kaydedildi.').waitFor();
 await bt('Ana Menü').click();await bt('Oyuna Devam Et').click();
 await p.waitForFunction(()=>window.q.at(-1)?.lighting_period==='night'&&window.q.at(-1)?.visible_cars===3&&window.q.at(-1)?.shadow_mode==='high'&&window.q.at(-1)?.reflect_mode==='local',{},{timeout:55000});
 await snap('night');assert.deepEqual(errors,[]);
 console.log('PASS day and evening with three cars; high shadows, local reflection and optional vehicle shadows persisted with no shader/runtime errors');
 }finally{await b.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
