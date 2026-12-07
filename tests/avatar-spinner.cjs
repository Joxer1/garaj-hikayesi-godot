const {chromium}=require('playwright');
const assert=require('node:assert/strict');
(async()=>{
 const b=await chromium.launch({executablePath:process.env.CHROME_BIN||'/tmp/garaj-chrome/chrome-headless-shell-linux64/chrome-headless-shell',args:['--no-sandbox','--disable-dev-shm-usage','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
 try{
 const p=await b.newPage({viewport:{width:1220,height:780}}),req=[],errors=[];
 p.on('request',r=>req.push(new URL(r.url()).pathname));
 p.on('pageerror',e=>errors.push(String(e)));
 await p.addInitScript(()=>{if(window.top===window)localStorage.setItem('garaj-display-name','Test Kullanıcı')});
 await p.goto(process.env.GARAJ_TEST_URL||'http://127.0.0.1:8108/');assert(!req.some(q=>q.includes('turn-')||q.includes('avatar-preview')));
 await p.getByRole('button',{name:'Yeni Oyun',exact:true}).click();
 const c=p.locator('.avatar-stage.model-ready canvas');
 await c.waitFor({timeout:35000});await p.waitForFunction(()=>document.querySelector('.avatar-stage canvas')?.dataset.yaw);
 const start=await c.getAttribute('data-yaw');await p.waitForFunction(v=>document.querySelector('.avatar-stage canvas')?.dataset.yaw!==v,start);
 assert.equal(await p.locator('.avatar-stage img').count(),0);
 const auto=p.getByRole('button',{name:'Otomatik dönüş: Açık',exact:true});
 await auto.click();const off=p.getByRole('button',{name:'Otomatik dönüş: Kapalı',exact:true});
 assert.equal(await off.getAttribute('aria-pressed'),'false');
 await off.click();const resumed=await c.getAttribute('data-yaw');
 await p.waitForFunction(before=>document.querySelector('.avatar-stage canvas')?.dataset.yaw!==before,resumed);
 const grid=await c.boundingBox(),left=await p.locator('#view-panel').boundingBox(); assert(grid.x>left.x+left.width-2);
 await p.mouse.move(grid.x+grid.width*.30,grid.y+grid.height*.52);await p.mouse.down();const yaw=Number(await c.getAttribute('data-yaw'));await p.mouse.move(grid.x+grid.width*.70,grid.y+grid.height*.52,{steps:6});
 await p.waitForFunction(y=>Math.abs(Number(document.querySelector('.avatar-stage canvas').dataset.yaw)-y)>45,yaw);
 await p.mouse.up();
 await p.getByRole('button',{name:'Selin',exact:true}).click();await c.waitFor({timeout:35000});await p.getByText('SEÇİLEN KARAKTER',{exact:true}).waitFor();
 assert(req.some(q=>q.endsWith('turn-selin.glb'))&&!req.some(q=>/\.pck|\.wasm|v0-5-[23]\.html/.test(q)));
 if(process.env.SCREEN_DIR)await p.screenshot({path:process.env.SCREEN_DIR+'/turn-picker.jpg',quality:85,timeout:25000});
 await p.getByRole('button',{name:'Ana Menü',exact:true}).click();
 assert.equal(await p.locator('.avatar-stage').count(),0);
 assert.deepEqual(errors,[]);
 console.log('PASS character only on picker, real drag rotation, idle autoplay, switching, no full game request and teardown');
 }finally{await b.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
