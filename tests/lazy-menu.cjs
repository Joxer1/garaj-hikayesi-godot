const {chromium}=require('playwright');
const assert=require('node:assert/strict');
(async()=>{
const url=process.env.GARAJ_TEST_URL||'http://127.0.0.1:8108/';
const browser=await chromium.launch({executablePath:process.env.CHROME_BIN||'/tmp/garaj-chrome/chrome-headless-shell-linux64/chrome-headless-shell',args:['--no-sandbox','--disable-dev-shm-usage','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
try{
 const p=await browser.newPage({viewport:{width:1280,height:800}});
 const requests=[],errors=[];
 p.on('request',r=>{const a=new URL(r.url()).pathname;if(/\.pck|\.wasm|v0-5-1\.html|v0-5-1\.js/.test(a))requests.push(a)});
 p.on('pageerror',e=>errors.push(String(e)));
 p.on('console',m=>{if(/SCRIPT ERROR|Parse Error/.test(m.text()))errors.push(m.text())});
 await p.addInitScript(()=>{
  if(window.top!==window)return;
  localStorage.setItem('garaj.settings.v1',JSON.stringify({quality:'low',shadowQuality:'low',fpsLimit:30}));
  window.q=[];window.addEventListener('message',e=>{if(e.data?.channel==='garaj-game'&&e.data.type==='state')window.q.push(e.data.state)});
 });
 const b=(name)=>p.getByRole('button',{name,exact:true});
 const shot=async n=>{if(process.env.SCREEN_DIR)await p.screenshot({path:process.env.SCREEN_DIR+'/'+n+'.jpg',quality:86,timeout:25000})};
 await p.goto(url,{waitUntil:'networkidle'});
 assert.equal(await p.locator('#game-frame').getAttribute('src'),null);
 await shot('title-desktop');
 await b('Ayarlar').click();
 for (const x of ['Oynanış','Ses','Kontroller','Görüntü']) await p.locator('.settings-tabs').getByRole('button',{name:x,exact:true}).click();
 await p.getByLabel('FPS limiti').selectOption('30');await b('Uygula').click();
 await p.getByText('Ayarlar kaydedildi.').waitFor();
 await shot('settings-desktop');await b('Ana Menü').click();
 await b('Yeni Oyun').click();await p.getByRole('textbox',{name:'Oyuncu adı',exact:true}).fill('Önizleme Test');await b('Devam et').click();
 await b('Selin').click();assert.equal(await b('Selin').getAttribute('aria-pressed'),'true');
 await shot('avatar-desktop');assert.deepEqual(requests,[]);
 await b('Galeriye gir').click();
 await p.locator('body.game-ready').waitFor({state:'attached',timeout:85000});
 await p.waitForFunction(()=>window.q.at(-1)?.visible_cars===0,{},{timeout:15000});
 assert(requests.some(x=>/\.pck\.gz\.part0$/.test(x)));
 const canvas=p.frameLocator('#game-frame').locator('canvas');await canvas.press('i');
 await p.getByRole('heading',{name:'Galeri Envanteri',exact:true}).waitFor();
 await b('Satın Al').first().click();await p.getByText('Galerine ait',{exact:true}).waitFor();await b('Kapat').click();
 await p.waitForFunction(()=>window.q.at(-1)?.visible_cars===1,{},{timeout:15000});
 await p.locator('#return-menu').click();assert.equal(await p.locator('#game-frame').getAttribute('src'),null);
 assert.deepEqual(errors,[]);
 const mobile=await browser.newPage({viewport:{width:390,height:844},hasTouch:true,isMobile:true});
 await mobile.goto(url,{waitUntil:'domcontentloaded'});await mobile.getByRole('button',{name:'Ayarlar',exact:true}).click();
 assert(await mobile.evaluate(()=>document.documentElement.scrollWidth<=innerWidth+1));
 if(process.env.SCREEN_DIR)await mobile.screenshot({path:process.env.SCREEN_DIR+'/settings-mobile.jpg',quality:86});
 console.log('PASS zero engine/scene requests until launch; portrait picker; settings persistence; zero stock cars then one paid car; unload on menu; mobile width');
}finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
