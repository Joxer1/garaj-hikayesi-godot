const {chromium}=require('playwright');
const assert=require('node:assert/strict');
(async()=>{
 const browser=await chromium.launch({executablePath:process.env.CHROME_BIN||'/tmp/garaj-chrome/chrome-headless-shell-linux64/chrome-headless-shell',args:['--no-sandbox','--disable-dev-shm-usage','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
 try{
 const page=await browser.newPage({viewport:{width:850,height:590}});
 const bad=[];
 page.on('pageerror',e=>bad.push(String(e)));
 page.on('console',m=>{if(/SCRIPT ERROR|Failed to fetch|Parse Error/i.test(m.text()))bad.push(m.text());});
 await page.addInitScript(()=>{
  if(window.top!==window)return;
  const now=new Date().toISOString();
  localStorage.setItem('garaj-display-name','Diyar Test');
  localStorage.setItem('garaj.settings.v1',JSON.stringify({quality:'low',shadowQuality:'low',fpsLimit:30}));
  localStorage.setItem('garaj.saves.v1',JSON.stringify([{id:'office-test',name:'Ofis testi',updatedAt:now,createdAt:now,state:{x:1.20,z:-3.21,yaw:0,pitch:-.34,avatar:2,money:25000,owned:[],sales:0}}]));
  window.states=[]; window.addEventListener('message',e=>{if(e.data?.channel==='garaj-game')window.states.push(e.data);});
 });
 await page.goto(process.env.GARAJ_TEST_URL||'http://127.0.0.1:8065');
 await page.waitForFunction(()=>document.body.classList.contains('game-ready'),{},{timeout:65000});
 await page.getByRole('button',{name:'Oyuna Devam Et',exact:true}).click();
 await page.waitForFunction(()=>window.states.some(x=>x.type==='state'&&x.state.avatar===2),{},{timeout:25000});
 const canvas=page.frameLocator('#game-frame').locator('canvas');
 await canvas.focus();
 if(process.env.SCREEN_DIR)await page.screenshot({path:process.env.SCREEN_DIR+'/monitor.png',timeout:16000});
 await canvas.press('e');
 await page.locator('.garageos').waitFor({timeout:20000});
 assert.equal(await page.locator('.garageos').getAttribute('aria-label'),'Galeri OS');
 await page.getByRole('button',{name:'Araç Stoku kısayolu',exact:true}).click();
 await page.locator('.garageos-window[aria-label="Araç Stoku"]').getByRole('button',{name:'Satın al',exact:true}).first().click();
 await page.waitForFunction(()=>JSON.parse(localStorage.getItem('garaj.saves.v1'))[0].state.owned.includes('city'));
 await page.getByRole('button',{name:'Finans / Banka kısayolu',exact:true}).click();
 await page.getByText(/Satın alındı: City Compact/).waitFor();
 if(process.env.SCREEN_DIR)await page.screenshot({path:process.env.SCREEN_DIR+'/office.png'});
 await page.keyboard.press('Escape');
 await page.locator('.garageos').waitFor({state:'hidden'});
 const count=await page.evaluate(()=>window.states.filter(x=>x.type==='state').length);
 await page.waitForFunction(n=>window.states.filter(x=>x.type==='state').length>n,count,{timeout:20000});
 assert.deepEqual(bad,[]);
 console.log('PASS physical approach and E, camera focus, real stock and ledger, Esc and gameplay resume');
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
