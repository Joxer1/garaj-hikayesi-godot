const { chromium } = require('playwright');
const assert = require('node:assert/strict');
const url=process.env.GARAJ_TEST_URL||'http://127.0.0.1:8060';
(async()=>{
 const b=await chromium.launch({executablePath:process.env.CHROME_BIN||'/tmp/garaj-chrome/chrome-headless-shell-linux64/chrome-headless-shell',args:['--no-sandbox','--disable-dev-shm-usage','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
 const p=await b.newPage({viewport:{width:900,height:620}});
 const errors=[];p.on('pageerror',e=>errors.push(String(e)));p.on('console',m=>{if(/SCRIPT ERROR|Failed to fetch|Parse Error/.test(m.text()))errors.push(m.text());});
 await p.addInitScript(()=>{window.qaEvents=[]; window.addEventListener('message',e=>{if(e.data?.channel==='garaj-game')window.qaEvents.push(e.data)});});
 const button=(name)=>p.getByRole('button',{name,exact:true});
 const shot=async name=>{if(process.env.SCREEN_DIR)await p.screenshot({path:process.env.SCREEN_DIR+'/'+name+'.png',timeout:35000});};
 try {
  await p.goto(url,{waitUntil:'domcontentloaded',timeout:50000});
  await p.waitForFunction(()=>document.body.classList.contains('game-ready'),{},{timeout:65000});
  await shot('menu');
  await button('Ayarlar').click();
  for(const name of ['Oynanış','Ses','Kontroller','Çok Oyunculu','Dil','Görüntü']) {
    await p.locator('.settings-tabs').getByRole('button',{name,exact:true}).click();
    await p.getByRole('heading',{name,exact:true}).last().waitFor();
  }
  await p.getByLabel('FPS limiti').selectOption('30');await button('Uygula').click();
  await p.getByText('Ayarlar kaydedildi.').waitFor();
  await button('Ana Menü').click();
  await button('Yeni Oyun').click();
  await p.getByRole('textbox',{name:'Oyuncu adı',exact:true}).fill('Galeri Test');
  await button('Devam et').click();
  await button('Selin').click();
  assert.equal(await button('Selin').getAttribute('aria-pressed'),'true');
  await shot('character');
  await button('Galeriye gir').click();
  await p.waitForFunction(()=>window.qaEvents.some(x=>x.type==='state'&&x.state.avatar===2),{},{timeout:45000});
  const initial=await p.evaluate(()=>window.qaEvents.filter(x=>x.type==='state').at(-1)?.state);
  await p.frameLocator('#game-frame').locator('canvas').click({position:{x:360,y:275}});
  await p.keyboard.down('w');await p.waitForTimeout(1200);await p.keyboard.up('w');
  await p.waitForFunction(before=>window.qaEvents.some(x=>x.type==='state'&&Math.abs(x.state.z-before)>.2),initial.z,{timeout:15000});
  await p.keyboard.press('i');
  await p.getByRole('heading',{name:'Galeri Envanteri',exact:true}).waitFor();
  await p.getByRole('button',{name:'Satın Al',exact:true}).first().click();
  await p.keyboard.press('i');
  await p.getByText('Galerine ait',{exact:true}).waitFor();
  await button('Kapat').click();
  await p.locator('#return-menu').click();
  await button('Kayıt Yükle').click();
  await p.getByText('Yeni Galeri',{exact:true}).waitFor();
  await button('Ana Menü').click();
  await button('Çok Oyunculu').click();
  await p.getByText(/Oyuncu: Galeri Test/).waitFor({timeout:22000});
  await p.getByRole('button',{name:'Yenile',exact:true}).waitFor();
  assert.equal(errors.length,0,JSON.stringify(errors));
  console.log('PASS menu, settings tabs/application, name, character, live Godot movement, economy, saves, real multiplayer guest');
 } finally {await b.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
