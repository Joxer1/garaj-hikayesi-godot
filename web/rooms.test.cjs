// Run with a local server at GARAJ_TEST_URL serving web/rooms.js at /rooms.js
// and the FastAPI application at its normal /api + /ws endpoints.
const { chromium } = require('playwright');
const assert = require('node:assert/strict');
const base = process.env.GARAJ_TEST_URL || 'http://127.0.0.1:8068';
(async () => {
  const browser = await chromium.launch({executablePath:process.env.CHROME_BIN || '/usr/bin/chromium',headless:true,args:['--no-sandbox','--disable-features=LocalNetworkAccessChecks,LocalNetworkAccessChecksWebSocket']});
  try {
    const [a,b] = await Promise.all([browser.newPage(),browser.newPage()]);
    if (process.env.GARAJ_TEST_DEBUG) for (const page of [a,b]) { page.on("console", m=>console.error(m.text().replace(/ticket=[^ '"]+/g,"ticket=[redacted]"))); page.on("pageerror", e=>console.error(e)); page.on("websocket", w=>{ console.error("websocket opening",new URL(w.url()).pathname); w.on("socketerror",e=>console.error(String(e).replace(/ticket=[^ '"]+/g,"ticket=[redacted]"))); }); }
    const register = async (page,name) => {
      await page.route(base + '/__rooms_test__', route=>route.fulfill({contentType:'text/html',body:`<main></main>
        <script type=module>
        import {initRooms} from "/rooms.js";
        window.started=[];window.pose=[];window.updates=[];
        window.rooms=initRooms(document.querySelector('main'),{onGameStart:r=>started.push(r),onPose:p=>pose.push(p),onRoomUpdate:r=>updates.push(r)});
        rooms.show();
        </script>`}));
      await page.goto(base + '/__rooms_test__');
      await page.getByLabel('Oyuncu adı').fill(name);
      await page.getByRole('button',{name:'Devam Et'}).click();
      await page.getByText('Oyuncu: '+name).waitFor();
    };
    const suffix = Math.random().toString(36).slice(2,8);
    const author = 'Ömer '+suffix;
    const roomName = 'Çığ '+suffix;
    await register(a,author);
    await register(b,'Yağmur '+suffix);
    await a.locator('summary').click();
    await a.getByLabel('Oda adı').fill(roomName);
    await a.getByLabel('Oda şifresi (isteğe bağlı)').fill('sadece-test');
    await a.getByRole('button',{name:'Odayı Oluştur'}).click();
    await a.getByText('Odaya bağlı').waitFor();
    await b.getByRole('button',{name:'Yenile'}).click();
    await b.getByRole('button',{name:roomName+': Katıl'}).waitFor();
    await b.getByRole('searchbox').fill('zzy-no-match');
    await b.getByText('Aramana uygun oda yok.').waitFor();
    await b.getByRole('searchbox').fill(roomName.toLocaleUpperCase('tr'));
    await b.getByRole('button',{name:roomName+': Katıl'}).click();
    await b.locator('dialog[open]').getByLabel('Oda şifresi').fill('yanlış');
    await b.locator('dialog[open]').getByRole('button',{name:'Katıl'}).click();
    await b.getByText('Oda şifresi yanlış.').waitFor();
    await b.locator('dialog[open]').getByLabel('Oda şifresi').fill('sadece-test');
    await b.locator('dialog[open]').getByRole('button',{name:'Katıl'}).click();
    await b.getByText('Odaya bağlı').waitFor();
    await a.getByText('2/8 oyuncu',{exact:false}).waitFor();
    await a.getByRole('button',{name:'Oyunu Başlat'}).click();
    await Promise.all([a.waitForFunction(()=>started.length===1),b.waitForFunction(()=>started.length===1)]);
    await a.evaluate(()=>rooms.sendPose({x:1,y:0,z:3,yaw:1,avatar:0,animation:'walk'}));
    await b.waitForFunction(()=>pose.some(p=>p.z===3 && p.animation==='walk'));
    await a.evaluate(()=>rooms.buy('city'));
    await b.waitForFunction(()=>rooms.room?.state?.cars?.includes('city'));
    const originalId = await b.evaluate(()=>rooms.session.value.id);
    await b.reload();
    await b.getByText('Odaya bağlı').waitFor();
    await b.waitForFunction(()=>started.length===1);
    assert.equal(await b.evaluate(()=>rooms.session.value.id), originalId);
    await a.getByRole('button',{name:'Odayı Kapat'}).click();
    await a.locator('dialog[open]').getByRole('button',{name:'Onayla'}).click();
    await b.getByText('Oda kapatıldı.',{exact:true}).waitFor();
    console.log('rooms: name-only guest, discovery/filter, locked join, live launch, pose, economy, reload reconnect, owner close: OK');
  } finally { await browser.close(); }
})().catch(err=>{console.error(err);process.exit(1);});
