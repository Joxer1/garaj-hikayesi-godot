import {getSettings,gameSettings,renderSettings} from './settings.js';
import {getSaves,getLatestSave,makeSave,updateSave,renderSaves} from './saves.js';
import {createGuestSession,initRooms} from './rooms.js';
import {initAudio,setAudioVolumes,playCue,wireMenuAudio,setAudioMode} from './audio.js';

const $=s=>document.querySelector(s);
const frame=$('#game-frame'), view=$('#view-panel'), content=$('#view-content'), title=$('#view-title');
const describe=$('#menu-status'), main=$('#main-menu');
const roomsPane=document.createElement('div');
const enabledSettings=['headBob','headBobStrength','cameraSway','cameraSwayStrength','runCamera','cameraSmoothing','fullscreen','fpsLimit','quality','sensitivity','fov','tutorial','autosave','economy','volume','controls','multiplayer.publicRooms','multiplayer.maxPlayers','language'];
const names=['Deniz','Emir','Selin','Aras'];
const catalog=[
 {id:'city',name:'City Compact',price:7200,resale:6000},
 {id:'coupe',name:'Grand Tour Coupé',price:13200,resale:11300},
 {id:'utility',name:'Trail Utility',price:9600,resale:8200}
];
let state={owned:[],money:25000,sales:0,play_seconds:0,avatar:0}, slot=null, ready=false, playing=false, currentRoom=null, avatarRequest=null, guestName='';
let lastMembers=null, pending=[], loading=false, launchWatch=0, launchArgs=null;
let pickerDispose=null, parked=null, sentSettings='';
const cover=$('#launch-cover');
const portraits=['deniz','emir','selin','aras'];
function resetFrame(){
 clearInterval(launchWatch);
 ready=false;loading=false;pending=[];parked=null;sentSettings='';frame.hidden=true;
 frame.classList.remove('shell-parked');
 if(frame.hasAttribute('src')) frame.removeAttribute('src');
 document.body.classList.remove('game-ready','starting','launch-error');
 cover.hidden=true;
}
function failLaunch(message){
 if(!loading)return;
 resetFrame();setPlaying(false);
 document.body.classList.add('starting','launch-error');
 cover.hidden=false; $('#launch-title').textContent='Galeri açılamadı';
 $('#launch-description').textContent=message;
 $('#launch-retry').hidden=false;
}
function bootFrame(){
 if(loading||ready)return;
 loading=true;
 cover.hidden=false;$('#launch-retry').hidden=true;
 $('#launch-title').textContent='Galeri açılıyor';
 $('#launch-description').textContent='3B sahne yükleniyor. İlk açılış biraz sürebilir.';
 document.body.classList.add('starting');
 frame.hidden=false;
 frame.setAttribute('src',frame.dataset.src);
 const until=performance.now()+90000;
 launchWatch=setInterval(()=>{
   if(!loading)return;
   let message='';
   try{
    const notice=frame.contentDocument?.querySelector('#status-notice');
    if(notice && notice.getClientRects().length)message=notice.textContent.trim();
   }catch{}
   if(message&&/WebGL2/i.test(message))failLaunch('Bu tarayıcıda WebGL 2 kullanılamıyor. Güncel Chrome, Edge veya Firefox’ta donanım hızlandırması açıkken yeniden dene.');
   else if(message&&/failed|error|hata/i.test(message))failLaunch('3B dosyaları yüklenemedi. Bağlantını kontrol edip yeniden dene.');
   else if(performance.now()>until)failLaunch('3B sahne zamanında yüklenemedi. Yeniden deneyebilirsin.');
 },650);
}
$('#launch-retry').addEventListener('click',()=>{if(launchArgs)enter(launchArgs.initial,launchArgs.reset)});
let office=null, officeRequest=false, officeWatch=0;
const showroomOptions=[
 {category:'decor',key:'wall',value:'graphite',title:'Grafit duvarlar',cost:1200},
 {category:'decor',key:'wall',value:'sand',title:'Sıcak kireç sıva',cost:1000},
 {category:'decor',key:'lighting',value:'warm',title:'Sıcak aydınlatma',cost:850},
 {category:'decor',key:'lighting',value:'cool',title:'Soğuk vitrin ışığı',cost:850},
 {category:'decor',key:'floor',value:'stone',title:'Duman tonlu zemin',cost:1500},
 {category:'upgrades',key:'studioLight',value:'installed',title:'Araç fotoğraf ışığı',cost:3500}
];
const session=createGuestSession();
try {guestName=localStorage.getItem('garaj-display-name')||''} catch {}
const settings=()=>getSettings();
const el=(tag,label,cls)=>{const n=document.createElement(tag);if(label!=null)n.textContent=label;if(cls)n.className=cls;return n};
function action(label,fn,primary=false){
 const b=el('button',label,primary?'btn primary':'btn');b.type='button';b.onclick=fn;return b;
}
function post(type, extra={}){
 const m={channel:'garaj-shell',type,...extra};
 if(!ready){if(loading&&pending.length<70)pending.push(m);return}
 frame.contentWindow?.postMessage(m,location.origin);
}
function status(t,error=false){describe.textContent=t;if(error)playCue('error')}
function showProfile(){
 const who=session.value?.user;
 $('#profile-name').textContent=who?.username||guestName||'Misafir';
 $('#profile-level').textContent='Seviye '+(currentRoom?.state?.level||1+Math.floor((state.sales||0)/5));
 $('#profile-avatar').textContent=(who?.username||guestName||'G').slice(0,1).toLocaleUpperCase('tr');
}
function setPlaying(on){
 playing=on;document.body.classList.toggle('playing',on);document.body.classList.remove('picking');
 frame.tabIndex=on?0:-1;setAudioMode(on?'game':'menu');
 if(on)frame.focus();
}
function modal(heading,fill){
 const d=el('dialog',null,'game-dialog');
 const header=el('h2',heading);d.append(header);document.body.append(d);
 d.addEventListener('close',()=>d.remove(),{once:true});
 fill(d);d.showModal();playCue('open');
 return d;
}
function rememberName(next) {
 guestName=next;try {localStorage.setItem('garaj-display-name',next)} catch {}
 showProfile();
}
function promptName(next,always=false) {
 if(guestName&&!always){next?.();return}
 modal('Oyuncu adı',d=>{
   const f=el('form');const info=el('p','Sadece bir isim seç. E-posta ve şifre gerekmez.');
   const input=el('input');Object.assign(input,{required:true,minLength:2,maxLength:24,value:guestName,placeholder:'Örneğin Diyar',autocomplete:'nickname'});
   input.setAttribute('aria-label','Oyuncu adı');
   const controls=el('div',null,'actions');
   const submit=el('button','Devam et','btn primary');submit.type='submit';
   controls.append(action('Geri',()=>d.close()),submit);
   f.append(info,input,controls);d.append(f);
   f.onsubmit=e=>{e.preventDefault();const name=input.value.trim();if(name.length<2)return input.reportValidity();rememberName(name);d.close();next?.()};
 });
}
function panel(name,mode='normal'){
 if(mode!=='picker'&&pickerDispose)pickerDispose();
 if(mode!=='picker') document.body.classList.remove('picking');
 view.dataset.screen=mode!=='normal'?mode:(name==='Ayarlar'?'settings':name==='Çok Oyunculu'?'rooms':name==='Kayıt Yükle'?'saves':'default');
 document.body.classList.add('in-panel');
 rooms?.hide();content.replaceChildren();title.textContent=name;view.hidden=false;main.hidden=true;
 title.focus({preventScroll:true});
}
function home({discard=false}={}){
 if(pickerDispose)pickerDispose();
 if(office||officeRequest) releaseOffice();
 if(ready&&playing&&!currentRoom&&!avatarRequest&&settings().autosave)manualSave(false);
 avatarRequest=null;launchArgs=null;
 if(discard||loading)resetFrame();
 else if(ready&&playing){
   parked={saveId:slot?.id??null,roomId:currentRoom?.id??null};
   post('pause');
   if(!currentRoom)post('shell-park');
   frame.classList.add('shell-parked');
   document.body.classList.remove('game-ready');
 }
 setPlaying(false);document.body.classList.remove('in-panel');
 rooms?.hide();view.hidden=true;main.hidden=false;showProfile();
}
function wakeFrame(){
 if(!parked)return;
 parked=null;
 post('shell-wake');
 frame.classList.remove('shell-parked');
 document.body.classList.add('game-ready');
}
function continueGame(){
 if(ready&&parked&&parked.saveId===(slot?.id??null)&&parked.roomId===(currentRoom?.id??null)){
   wakeFrame();
   view.hidden=true;main.hidden=true;rooms?.hide();setPlaying(true);
   applySettings(settings());
   post('resume');
 }else if(getLatestSave())resumeSave(getLatestSave());
 else createGame();
}
function applySettings(s) {
 setAudioVolumes(s.volume);
 if(ready&&!parked){
   const graphics=gameSettings(s,{
     coarse:matchMedia('(pointer: coarse)').matches,
     height:Math.round(frame.clientHeight*(devicePixelRatio||1))
   });
   const signature=JSON.stringify(graphics);
   if(signature!==sentSettings){post('settings',{settings:graphics});sentSettings=signature;}
 }
 document.documentElement.lang=s.language==='en'?'en':'tr';
 const english={continue:'Continue',new:'New Game',multiplayer:'Multiplayer',load:'Load Game',settings:'Settings',exit:'Exit'};
 const turkish={continue:'Oyuna Devam Et',new:'Yeni Oyun',multiplayer:'Çok Oyunculu',load:'Kayıt Yükle',settings:'Ayarlar',exit:'Çıkış'};
 for (const [route,label] of Object.entries(s.language==='en'?english:turkish)){
   const n=document.querySelector('[data-route="'+route+'"] span');if(n)n.textContent=label;
 }
}
function manualSave(sound=true){
 if (!slot || currentRoom) return false;
 const updated=updateSave(slot.id,state);
 if(sound&&updated?.persisted!==false&&updated)playCue('save');
 return updated;
}
function createGame(name='Yeni Galeri') {
 promptName(()=>{
   const cash={easy:32000,normal:25000,hard:18000}[settings().economy]||25000;
   const first={owned:[],money:cash,sales:0,garage_value:0,play_seconds:0,avatar:state.avatar||0};
   pickAvatar(first, avatar=>{slot=makeSave(name,{...first,avatar});enter({...first,avatar},true)});
 });
}
function pickAvatar(initial,confirm){
 if(pickerDispose)pickerDispose();
 setPlaying(false);panel('Karakter Seçimi','picker');document.body.classList.add('picking');
 let selected=Math.max(0,Math.min(3,Number(initial?.avatar)||0)), viewer=null, alive=true,autoSpin=true;
 avatarRequest=confirm;
 const desc=el('p','Galeriye girmeden önce karakterini seç.','picker-description');
 const buttons=el('div',null,'avatar-options');
 const stage=el('aside',null,'avatar-stage');stage.setAttribute('aria-label','Seçilen karakterin önizlemesi');
 const stand=el('div',null,'avatar-stand'), canvasWrap=el('div',null,'avatar-canvas');
 const loadingText=el('div','Karakter hazırlanıyor…','avatar-stage-loading');loadingText.setAttribute('aria-live','polite');
 const note=el('p','360°  ·  Sürükleyerek döndür','avatar-gesture'), title=el('strong',null,'avatar-stage-name');
 const marker=el('span','SEÇİLEN KARAKTER','avatar-stage-marker'), tag=el('div',null,'avatar-stage-tag');tag.append(marker,title);
 const autoButton=action('Otomatik dönüş: Açık',()=>{
   autoSpin=!autoSpin;viewer?.setAuto(autoSpin);
   autoButton.textContent='Otomatik dönüş: '+(autoSpin?'Açık':'Kapalı');
   autoButton.setAttribute('aria-pressed',String(autoSpin));
 });
 autoButton.classList.add('avatar-auto');autoButton.setAttribute('aria-pressed','true');autoButton.disabled=true;
 stage.append(stand,canvasWrap,loadingText,tag,note,autoButton);
 document.body.append(stage); // Separate, motion-free menu layout when the picker is not visible.
 const previews=names.map((name,index)=>{
   const button=action('',()=>choose(index));const img=el('img');img.alt='';img.decoding='async';img.src='avatar-'+portraits[index]+'.webp';
   const label=el('span',name);button.append(img,label);return button;
 });
 const dispose=()=>{
   if(!alive)return;
   alive=false;viewer?.destroy();stage.remove();
   if(pickerDispose===dispose)pickerDispose=null;
 };
 pickerDispose=dispose;
 const start=action('Galeriye gir',()=>{if(!avatarRequest)return;const run=avatarRequest;avatarRequest=null;dispose();run(selected)},true);
 const modelUrl=()=>new URL('turn-'+portraits[selected]+'.glb',location.href).href;
 function choose(i){selected=i;title.textContent=names[i];
   for(let k=0;k<4;k++)previews[k].setAttribute('aria-pressed',String(k===i));
   viewer?.select(modelUrl());
 }
 const footer=el('div',null,'picker-footer');footer.append(start);
 buttons.append(...previews);content.append(desc,buttons,footer);choose(selected);
 import('./avatar-preview.js').then(({mountAvatarSpinner})=>{
   if(!alive)return;
   const showError=msg=>{
     stage.classList.remove('model-ready');loadingText.hidden=false;loadingText.textContent=msg;
     note.textContent='Karakterinle oyuna girebilirsin.';autoButton.disabled=true;
   };
   viewer=mountAvatarSpinner(canvasWrap,{
     pending:()=>{stage.classList.remove('model-ready');loadingText.textContent='Karakter hazırlanıyor…';loadingText.hidden=false;autoButton.disabled=true;},
     ready:()=>{stage.classList.add('model-ready');loadingText.hidden=true;autoButton.disabled=false;note.textContent='360°  ·  Sürükleyerek döndür';},
     error:()=>showError('3B önizleme yüklenemedi.')
   });
   if(viewer){viewer.setAuto(autoSpin);viewer.select(modelUrl());}
   else showError('Tarayıcın bu 3B önizlemeyi açamıyor.');
 }).catch(()=>{if(alive){loadingText.textContent='3B önizleme yüklenemedi.';note.textContent='Karakterinle oyuna girebilirsin.';}});

}
function enter(initial,reset=false){
 if(pickerDispose)pickerDispose();
 if(parked)wakeFrame();
 state={...initial};launchArgs={initial,reset};
 view.hidden=true;main.hidden=true;rooms?.hide();setPlaying(true);
 if(!ready){bootFrame();}
 post('play',{state,reset,multiplayer:Boolean(currentRoom)});
 post('office-decor',{decor:currentRoom?{}:state.office?.decor||{}});
 if(currentRoom)post('room',{room:currentRoom,user_id:session.value?.id});
 applySettings(settings());
}
function resumeSave(s){
 if(!s)return createGame();
 currentRoom=null;slot=s;enter({...s.state},true);
}
function renderLoad(){
 panel('Kayıt Yükle');
 renderSaves(content,{resumeSave,back:home,newSave:name=>createGame(name),manualSave:slot?manualSave:undefined});
}
function money(n){return new Intl.NumberFormat('tr-TR',{maximumFractionDigits:0}).format(n||0)+' ₺'}
function itemPrice(item){return Math.round(item.price*({easy:.84,normal:1,hard:1.16}[settings().economy]||1))}
function garage(carId){
 const owned=state.owned||[];
 const entry=carId?catalog.filter(x=>x.id===carId):catalog;
 if (!entry.length)return;
 post('pause');
 modal(carId?'Araç inceleme':'Galeri Envanteri',d=>{
   d.addEventListener('close',()=>post('resume'),{once:true});
   d.append(el('p','Bakiye: '+money(state.money)));
   for (const c of entry){
     const row=el('section',null,'garage-row');row.append(el('h3',c.name),el('p',owned.includes(c.id)?'Galerine ait':money(currentRoom?c.price:itemPrice(c))));
     const buttons=el('div',null,'actions');
     if(!owned.includes(c.id))buttons.append(action('Satın Al',()=>trade('buy',c,d),true));
     else buttons.append(action('Sat · '+money(c.resale),()=>trade('sell',c,d)),action('Araca bin',()=>{d.close();if(currentRoom)rooms.enterVehicle(c.id);else post('drive-granted',{car_id:c.id})},true));
     row.append(buttons);d.append(row);
   }
   d.append(action('Kapat',()=>d.close()));
 });
}
function storeOffice(next){
 state.office={...(state.office||{}),...next};
 if(!currentRoom) manualSave(false);
}
function shopTrade(verb,c){
 if(currentRoom) return rooms[verb](c.id);
 const owned=new Set(state.owned||[]);let amount;
 if(verb==='buy'){
   amount=itemPrice(c);
   if(owned.has(c.id)||state.money<amount){status('Bakiye yetersiz.',true);return false}
   state.money-=amount;owned.add(c.id);
 }else{
   if(!owned.delete(c.id))return false;
   amount=c.resale;state.money+=amount;state.sales=(state.sales||0)+1;
 }
 state.owned=[...owned];
 state.garage_value=catalog.filter(x=>owned.has(x.id)).reduce((s,x)=>s+x.resale,0);
 const o=state.office||{};
 const ledger=[{title:(verb==='buy'?'Satın alındı: ':'Satıldı: ')+c.name,delta:verb==='buy'?-amount:amount,date:Date.now()},...(o.ledger||[])].slice(0,120);
 const listings=(o.listings||[]).map(row=>owned.has(row.car_id||row.carId)?row:{...row,active:false});
 state.office={...o,ledger,listings};
 post('economy',{economy:state});showProfile();playCue('save');
 if(settings().autosave) manualSave(false);
 return true;
}
function trade(verb,c,dialog){
 if(!shopTrade(verb,c))return;
 if(!currentRoom)dialog.addEventListener('close',()=>garage(),{once:true});
 dialog.close();if(currentRoom)playCue('confirm');
}
function releaseOffice(){
 const closing=office;office=null;
 clearTimeout(officeWatch);officeRequest=false;
 closing?.close();post('office-decor',{decor:currentRoom?{}:state.office?.decor||{}});post('office-leave');
 if(currentRoom?.started&&currentRoom?.office_user_id===session.value?.id){
   rooms.sendGame({type:'office_exit'});
 }
 if(playing)frame.focus();
}
async function openOfficeNow(){
 if(!officeRequest||!playing||office)return;
 clearTimeout(officeWatch);officeRequest=false;
 if(currentRoom?.started && currentRoom.office_user_id!==session.value?.id){post('office-leave');return}
 try{
  const {openOffice}=await import('./office.js');
  if(!playing||office||currentRoom?.started && currentRoom.office_user_id!==session.value?.id){post('office-leave');return}
  office=openOffice({
   getState:()=>state,
   catalog:currentRoom?catalog:catalog.map(c=>({...c,price:itemPrice(c)})),
   ownerName:()=>session.value?.name||guestName,
   playCue:(name)=>playCue(name,{channel:'ui'}),
   onClose:()=>{if(office){office=null;releaseOffice()}},
   trade:(verb,id)=>{const car=catalog.find(x=>x.id===id);return Boolean(car&&shopTrade(verb,car))},
   onOfficeUpdate:next=>{if(!currentRoom)storeOffice(next)},
   online:Boolean(currentRoom),
   listingAction:(op,row)=>rooms.sendGame({...row,type:op==='create'?'office_listing_create':'office_listing_remove'}),
   preview:(key,value)=>{
    if(!currentRoom)post('office-decor',{decor:{...(state.office?.decor||{}),[key]:value}});
   },
   customize:(key,value)=>{
    if(currentRoom)return false;
    const chosen=showroomOptions.find(x=>x.key===key&&x.value===value);
    const previous=state.office||{};
    if(!chosen||state.money<chosen.cost||previous.decor?.[key]===value)return false;
    state.money-=chosen.cost;
    const decor={...(previous.decor||{}),[key]:value};
    const ledger=[{title:chosen.title,delta:-chosen.cost,date:Date.now()},...(previous.ledger||[])].slice(0,120);
    storeOffice({...previous,decor,ledger});
    post('office-decor',{decor});showProfile();
    return true;
   },
   customizations:currentRoom?[]:showroomOptions
  });
  post('office-suspend-render');
 }catch(e){releaseOffice();status('Galeri OS açılamadı: '+e.message,true)}
}
function requestOffice(pose){
 if(!playing||office||officeRequest)return;
 officeRequest=true;
 if(currentRoom?.started){
   if(currentRoom.office_user_id&&currentRoom.office_user_id!==session.value?.id){
     officeRequest=false;
     post('office-busy');
     return;
   }
   if(pose)rooms.sendPose(pose);
   if(!rooms.sendGame({type:'office_enter'})){officeRequest=false;return}
 }else post('office-focus');
 officeWatch=setTimeout(()=>{if(officeRequest)releaseOffice()},5000);
}
const rooms=initRooms(roomsPane,{
 getDefaults:()=>settings().multiplayer,
 session,onGuest:guest=>{if(guest?.name)rememberName(guest.name);showProfile()},
 onGameStart:room=>{currentRoom=room;const st={money:room.state?.money??25000,owned:room.state?.cars||[],avatar:state.avatar||0};
   if(!playing) pickAvatar(st,avatar=>{enter({...st,avatar},true);post('room',{room,user_id:session.value?.id});});
 },
 onRoomUpdate:room=>{
   currentRoom=room;
   if(room?.state){state.money=room.state.money;state.owned=room.state.cars||[];state.sales=room.state.sales||0;
     state.office={...(state.office||{}),listings:room.state.listings||[]};
     office?.refresh();
   }
   if(office&&room?.office_user_id!==session.value?.id)releaseOffice();
   post('room',{room,user_id:session.value?.id});showProfile();
   const ids=new Set(room?.members?.filter(m=>m.connected).map(m=>m.id)||[]);
   if(!lastMembers && room)playCue(room.owner_id===session.value?.id?'room-create':'room-join');
   if(lastMembers&&room){
     if([...ids].some(x=>!lastMembers.has(x)&&x!==session.value?.id))playCue('player-in');
     else if([...lastMembers].some(x=>!ids.has(x)&&x!==session.value?.id))playCue('player-out');
   }
   lastMembers=room?ids:null;
 },
 onPose:pose=>post('peer',{pose}),
 onGameEvent:event=>{
   if(event.type==='office'&&currentRoom){
     currentRoom={...currentRoom,office_user_id:event.user_id||''};
     if(officeRequest&&event.user_id===session.value?.id)post('office-focus');
     else if(!office&&event.user_id===session.value?.id)rooms.sendGame({type:'office_exit'});
     if(office&&event.user_id!==session.value?.id)releaseOffice();
   }
   post('online-event',{event,user_id:session.value?.id});
   if(event.type==='inspect'&&event.user_id!==session.value?.id)status('Bir oyuncu '+event.car.name+' inceliyor.');
 },
 onLeave:()=>{currentRoom=null;lastMembers=null;slot=null;post('room',{room:null});home({discard:true});},
 onError:e=>status(String(e),true)
});
function openRooms(){panel('Çok Oyunculu');content.append(roomsPane);rooms.show();}
function requestRooms(){
 promptName(async()=>{
   openRooms();
   if(!session.value) try{await session.enter(guestName);showProfile();rooms.show();}catch(e){status(e.message,true)}
   if(!session.value)status('Çevrim içi sunucu bu yayında bağlı değilse tek oyunculu açık kalır.');
   void rooms.refresh();
 });
}
addEventListener('message',e=>{
 if(e.source!==frame.contentWindow||e.origin!==location.origin||e.data?.channel!=='garaj-game')return;
 const m=e.data;
 if(m.type==='ready'&&loading){ready=true;loading=false;clearInterval(launchWatch);cover.hidden=true;document.body.classList.remove('starting','launch-error');document.body.classList.add('game-ready');for(const q of pending)frame.contentWindow?.postMessage(q,location.origin);pending=[];applySettings(settings());frame.focus();}
 if(m.type==='state'&&playing){const e={money:state.money,owned:state.owned,sales:state.sales,garage_value:state.garage_value};state={...state,...m.state,...e};}
 if(m.type==='pose'&&playing&&currentRoom?.started)rooms.sendPose(m.pose);
 if(m.type==='inspect'&&playing){if(currentRoom)rooms.inspect(m.car_id);garage(m.car_id)}
 if(m.type==='inventory'&&playing)garage();
 if(m.type==='office-request')requestOffice(m.pose);
 if(m.type==='office-focused')void openOfficeNow();
 if(m.type==='office-cancel')releaseOffice();
 if(m.type==='drive-request'&&playing){
   if(!state.owned.includes(m.car_id))return status('Önce aracı satın al.',true);
   if(currentRoom)rooms.enterVehicle(m.car_id);else post('drive-granted',{car_id:m.car_id});
 }
 if(m.type==='vehicle-pose'&&playing&&currentRoom)rooms.sendVehicle(m.pose);
 if(m.type==='drive-exit'&&currentRoom)rooms.exitVehicle(m.car_id);
 if(m.type==='return'&&playing)home();
 if(m.type==='save'&&playing)manualSave(true);
 if(m.type==='cue')playCue(m.name);
});
document.addEventListener('click',e=>{
 const target=e.target.closest('[data-route]');
 if(!target)return;
 switch(target.dataset.route){
   case 'home':home();break;
   case 'continue':continueGame();break;
   case 'new':createGame();break;
   case 'load':renderLoad();break;
   case 'multiplayer':requestRooms();break;
   case 'settings':panel('Ayarlar');renderSettings(content,{applySettings:s=>{applySettings(s);playCue('apply')},previewAudio:setAudioVolumes,back:home,supportedSettings:k=>!['volume.npc','volume.music','volume.engine','volume.mechanics'].includes(k)&&(enabledSettings.includes(k)||enabledSettings.includes(k.split('.')[0]))});break;
   case 'exit':modal('Oturumu kapat',d=>{
     d.append(el('p','Tek oyunculu ilerlemen otomatik kayıt açıksa kaydedilir. Tarayıcı sekmesini sen kapatabilirsin.'));
     d.append(action('Vazgeç',()=>d.close()),action('Oturumu kapat',()=>{if(settings().autosave)manualSave(false);d.close();home({discard:true});setAudioMode('silent');status('Oturum durduruldu.');},true));
   });break;
 }
});
$('#profile-button').addEventListener('click',()=>promptName(undefined,true));
$('#version-label').textContent=document.documentElement.dataset.version||'Galeri';
let graphicsResize=0;
addEventListener('resize',()=>{clearTimeout(graphicsResize);graphicsResize=setTimeout(()=>{if(playing)applySettings(settings());},200);});
setInterval(()=>{if(playing&&settings().autosave)manualSave(false)},18000);
addEventListener('pagehide',()=>{if(playing&&settings().autosave)manualSave(false)});
initAudio();wireMenuAudio(document);applySettings(settings());showProfile();
