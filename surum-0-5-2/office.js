const cash = new Intl.NumberFormat("tr-TR",{style:"currency",currency:"TRY",maximumFractionDigits:0});
const number = new Intl.NumberFormat("tr-TR");
const clock = new Intl.DateTimeFormat("tr-TR",{hour:"2-digit",minute:"2-digit"});
const date = new Intl.DateTimeFormat("tr-TR",{dateStyle:"short",timeStyle:"short"});
const enc=(tag,txt,klass)=>{const node=document.createElement(tag);if(txt!=null)node.textContent=txt;if(klass)node.className=klass;return node;};
const glyphs={dashboard:"▣",stock:"◇",listings:"▤",finance:"₺",decor:"▧",upgrades:"↗",notify:"•"};
const modules = new Map();
export function registerOfficeApp(id, spec){
 if(!/^[a-z][a-z0-9-]*$/.test(id)||!spec?.title||typeof spec.render!=="function")throw new TypeError("Geçersiz ofis uygulaması");
 modules.set(id,spec);
}
const menu = (title,subtitle,render)=>({title,subtitle,render});
function storedState(value){
 return {...(value&&typeof value==="object"?value:{}),listings:Array.isArray(value?.listings)?value.listings.slice(0,100).map(o=>({...o,id:o.id||o.car_id,carId:o.carId||o.car_id,km:o.km??o.mileage,active:o.active!==false,date:o.date||o.published_at||o.created_at||0})):[],ledger:Array.isArray(value?.ledger)?value.ledger.slice(0,250).map(o=>({...o})):[]};
}
function serverListing(l){
 return {car_id:l.carId,title:l.title,description:l.description,price:l.price,mileage:l.km??0,year:l.year??new Date().getFullYear(),condition:l.condition||"Belirtilmedi"};
}
function uuid(){return globalThis.crypto?.randomUUID?.()||Date.now().toString(36)+Math.random().toString(36).slice(2);}
function input(placeholder,type="text",value=""){const n=enc("input");n.type=type;n.placeholder=placeholder;n.value=value;n.setAttribute("aria-label",placeholder);return n;}
function label(name, control){const e=enc("label",name,"garageos-field");e.append(control);return e;}
function makeCard(labelText,value,token){
 const e=enc("div",null,"garageos-card");e.append(enc("span",token,"garageos-card-symbol"),enc("small",labelText),enc("strong",value));return e;
}
function status(text){return enc("p",text,"garageos-note");}
function dateTime(n){const t=typeof n==="string"?Date.parse(n):n;if(!Number.isFinite(t)||!t)return "—";return date.format(t<1e11?t*1000:t);}
function truncate(s,m){return String(s||"").trim().slice(0,m);}
function cleanFinite(value){const x=Number(value);return Number.isFinite(x)?x:0;}
function owned(state){return new Set(Array.isArray(state.owned)?state.owned:Array.isArray(state.cars)?state.cars:[]);}
function dialogTable(headers){
 const tbl=enc("table",null,"garageos-table"), head=enc("thead"), row=enc("tr"), body=enc("tbody");
 headers.forEach(k=>row.append(enc("th",k)));head.append(row);tbl.append(head,body);return{tbl,body};
}
registerOfficeApp("dashboard",menu("Ana Panel","İşletme özeti",(body,ctx)=>{
 const s=ctx.getState(), market=ctx.office.listings.filter(l=>l.active), month=new Date(), net=ctx.office.ledger.filter(l=>l.delta>0&&l.date>=new Date(month.getFullYear(),month.getMonth(),1).valueOf()).reduce((v,l)=>v+l.delta,0);
 const hero=enc("section",null,"garageos-hero");hero.append(enc("p","GALERİ YÖNETİM SİSTEMİ"),enc("h2",ctx.ownerName()+" Galeri"),enc("small","Seviye "+(1+Math.floor(cleanFinite(s.sales)/5))),ctx.action("Stoku yönet",()=>ctx.focus("stock"),"accent"));body.append(hero);
 const cards=enc("section",null,"garageos-cards");cards.append(makeCard("Toplam bakiye",cash.format(cleanFinite(s.money)),"₺"),makeCard("Araç stoku",number.format(owned(s).size),"◇"),makeCard("Aktif ilan",number.format(market.length),"▤"),makeCard("Toplam satış",number.format(cleanFinite(s.sales)),"↔"),makeCard("Bu ayın kayıtlı geliri",cash.format(net),"↗"));body.append(cards);
 const details=enc("div",null,"garageos-overview"), last=enc("section",null,"garageos-box"), shortcuts=enc("section",null,"garageos-box");
 last.append(enc("h3","Son ilanlar"));
 if(!market.length)last.append(status("Henüz aktif ilan yok."));
 else for(const l of market.slice(0,4)){const e=enc("div",null,"garageos-mini-row");e.append(enc("span",l.title),enc("strong",cash.format(l.price)));last.append(e);}
 shortcuts.append(enc("h3","Hızlı işlemler"),ctx.action("Araç al / sat",()=>ctx.focus("stock")),ctx.action("İlan oluştur",()=>ctx.focus("listings")),ctx.action("Finansı aç",()=>ctx.focus("finance")));
 details.append(last,shortcuts);body.append(details);
}));
registerOfficeApp("stock",menu("Araç Stoku","Galeri ve katalog",(body,ctx)=>{
 const state=ctx.getState(), mine=owned(state), controls=enc("div",null,"garageos-filters"), q=input("Marka, model veya fiyat ara"), select=enc("select"), rows=enc("div",null,"garageos-rows");
 select.setAttribute("aria-label","Stok filtresi");for(const [value,name] of [["all","Tümü"],["owned","Galerim"],["market","Satın alınabilir"],["price","En düşük fiyat"]]){const o=enc("option",name);o.value=value;select.append(o);}
 const filter=()=>{const str=q.value.trim().toLocaleLowerCase("tr");let list=ctx.catalog.filter(x=>(select.value==="owned"?mine.has(x.id):select.value==="market"?!mine.has(x.id):true)&&String(x.brand||"").concat(" ",x.name," ",x.price," ",x.resale).toLocaleLowerCase("tr").includes(str));if(select.value==="price")list.sort((a,b)=>a.price-b.price);
 rows.replaceChildren();
 if(!list.length)rows.append(status("Bu filtreye uygun araç yok."));
 for(const c of list){
  const o=mine.has(c.id), g=enc("article",null,"garageos-stock-row"), desc=enc("div");
  desc.append(enc("strong",c.name),enc("small",o?"Galeride • "+cash.format(c.resale):"Katalog • "+cash.format(c.price)));
  const meta=[c.year?String(c.year):null,Number.isFinite(c.mileage)?number.format(c.mileage)+" km":null,c.condition].filter(Boolean);
  if(meta.length)desc.append(enc("small",meta.join(" · ")));
  const img=c.image?enc("img"):enc("span","◇","garageos-stock-glyph");if(c.image){img.alt="";img.src=c.image;img.loading="lazy";}
  g.append(img,desc,ctx.action(o?"Sat":"Satın al",async(btn)=>{
   btn.disabled=true;try {await ctx.trade(o?"sell":"buy",c);}finally{if(btn.isConnected)btn.disabled=false;}
  },o?"":"accent"));rows.append(g);
 }};
 controls.append(q,select);body.append(controls,rows);q.oninput=filter;select.onchange=filter;filter();
}));
registerOfficeApp("listings",menu("İlanlar","Galerinin ilan panosu",(body,ctx)=>{
 const s=ctx.getState(), market=ctx.office.listings, mine=ctx.catalog.filter(c=>owned(s).has(c.id)), controls=enc("div",null,"garageos-filters"), edit=enc("section",null,"garageos-editor"), list=enc("div",null,"garageos-rows");
 function form(prev){
  edit.replaceChildren();
  if(ctx.online&&!ctx.listingAction){edit.append(status("Ortak oda ilanları bu sunucuda etkin değil."));return;}
  if(!mine.length){edit.append(status("İlan oluşturmak için galerine önce bir araç satın al."));return;}
  const f=enc("form",null,"garageos-form"), car=enc("select"), title=input("İlan başlığı","text",prev?.title||""), price=input("Satış fiyatı","number",prev?.price||""), year=input("Model yılı","number",prev?.year||""), km=input("Kilometre","number",prev?.km??""), cond=enc("select"), description=enc("textarea");
  title.maxLength=80;title.minLength=2;title.required=true;price.min=1;price.max=10000000;price.required=true;year.min=1886;year.max=2100;km.min=0;km.max=2000000;description.maxLength=500;description.rows=2;description.value=prev?.description||"";
  for(const c of mine){const o=enc("option",c.name);o.value=c.id;car.append(o);}
  for(const c of ["Belirtilmedi","Çok iyi","İyi","Bakım gerekli"]){const o=enc("option",c);o.value=c;cond.append(o);}
  if(prev&&mine.some(v=>v.id===prev.carId))car.value=prev.carId;
  if(prev?.condition)cond.value=prev.condition;
  const submit=enc("button",prev?"Değişiklikleri kaydet":"İlanı yayımla","accent");submit.type="submit";
  f.append(label("Araç",car),label("Başlık",title),label("Fiyat",price),label("Model yılı",year),label("Kilometre",km),label("Durum",cond),label("Açıklama",description),submit);
  f.onsubmit=async e=>{
   e.preventDefault();
   if(title.value.trim().length<2)return ctx.notice("İlan başlığı en az iki karakter olmalı.",true);
   if(!prev&&market.some(l=>l.active&&l.carId===car.value))return ctx.notice("Bu araç için zaten aktif bir ilan var.",true);
   if(!prev&&market.length>=100)return ctx.notice("İlan sınırına ulaşıldı.",true);
   const item={id:prev?.id||uuid(),carId:car.value,title:truncate(title.value,80),price:Number(price.value),year:Number(year.value)||null,km:km.value===""?null:Number(km.value),condition:cond.value,description:truncate(description.value,500),active:prev?.active??true,date:prev?.date||Date.now()};
   const listings=prev?market.map(x=>x.id===prev.id?item:x):[item,...market];
   submit.disabled=true;try{if(ctx.online){
     if(await ctx.listingAction("create",serverListing(item))){edit.replaceChildren();ctx.notice("İlan odaya gönderildi.");}
     else ctx.notice("İlan gönderilemedi.",true);
    }else if(await ctx.update({listings}))ctx.notice(prev?"İlan güncellendi.":"İlan panosunda yayımlandı.");}finally{if(submit.isConnected)submit.disabled=false;}
  };
  edit.append(f);
 }
 controls.append(ctx.action("Yeni ilan",()=>form(null),"accent"));body.append(controls,edit,list);
 if(!market.length) list.append(status("Galerinin ilan panosu boş."));
 for(const l of market){
  const row=enc("article",null,"garageos-stock-row"), meta=enc("div");
  meta.append(enc("strong",l.title),enc("small",cash.format(l.price)+" · "+(l.active?"Yayında":"Yayından kalktı")),enc("small",dateTime(l.date)));
  if(l.description)meta.append(enc("p",l.description));
  const controls2=enc("div",null,"garageos-row-controls");
  if(!ctx.online)controls2.append(ctx.action("Düzenle",()=>form(l)));
  if(!ctx.online||ctx.listingAction)controls2.append(ctx.action(l.active?"Yayından kaldır":"Sil",async()=>{
   const listings=l.active?market.map(x=>x.id===l.id?{...x,active:false}:x):market.filter(x=>x.id!==l.id);
   if(ctx.online){
    if(await ctx.listingAction("remove",{car_id:l.carId}))ctx.notice("Yayından kaldırma isteği gönderildi.");
    else ctx.notice("İşlem odaya gönderilemedi.",true);
   }else if(await ctx.update({listings}))ctx.notice(l.active?"İlan yayından kaldırıldı.":"İlan silindi.");
  }));
  row.append(enc("span","▤","garageos-stock-glyph"),meta,controls2);list.append(row);
 }
}));
registerOfficeApp("finance",menu("Finans / Banka","Gerçek işlem kayıtları",(body,ctx)=>{
 const ledger=ctx.office.ledger, start=new Date();start.setHours(0,0,0,0);
 const daily=ledger.filter(l=>l.date>=+start), income=daily.reduce((n,l)=>n+Math.max(0,l.delta),0), cost=-daily.reduce((n,l)=>n+Math.min(0,l.delta),0);
 const cards=enc("div",null,"garageos-cards");cards.append(makeCard("Bakiye",cash.format(cleanFinite(ctx.getState().money)),"₺"),makeCard("Günlük kayıtlı gelir",cash.format(income),"↗"),makeCard("Günlük kayıtlı gider",cash.format(cost),"↘"));body.append(cards);
 if(!ledger.length){body.append(status("Bu kayıt için henüz finans hareketi yok."));return;}
 const t=dialogTable(["Tarih","İşlem","Tutar"]), wrap=enc("div",null,"garageos-table-wrap"); 
 for(const l of ledger.slice(0,100)){const r=enc("tr");r.append(enc("td",dateTime(l.date)),enc("td",l.title),enc("td",cash.format(l.delta)));t.body.append(r);}
 wrap.append(t.tbl);body.append(wrap);
}));
function renderCatalogOps(body,ctx,category){
 const entries=ctx.customizations?.filter(x=>x.category===category)||[];
 if(!entries.length||!ctx.customize){body.append(status("Bu dünyada satın alınabilir seçenek henüz tanımlı değil."));return;}
 for(const item of entries){
  const row=enc("article",null,"garageos-stock-row"), d=enc("div");d.append(enc("strong",item.title),enc("small",cash.format(item.cost)));if(item.description)d.append(enc("p",item.description));
  const actions=enc("div",null,"garageos-row-controls");if(ctx.preview)actions.append(ctx.action("Önizle",()=>ctx.preview(item.key,item.value)));
  actions.append(ctx.action("Satın al",async(btn)=>{btn.disabled=true;try{if(await ctx.customize(item.key,item.value,item.cost))ctx.refresh();else ctx.notice("Satın alma tamamlanamadı.",true);}finally{if(btn.isConnected)btn.disabled=false;}},"accent"));
  row.append(enc("span","▧","garageos-stock-glyph"),d,actions);body.append(row);
 }
}
registerOfficeApp("decor",menu("Dükkan Özelleştirme","Galerinin fiziksel düzeni",(body,ctx)=>renderCatalogOps(body,ctx,"decor")));
registerOfficeApp("upgrades",menu("Geliştirmeler","İşletme yükseltmeleri",(body,ctx)=>renderCatalogOps(body,ctx,"upgrades")));
registerOfficeApp("notify",menu("Bildirimler","Son işletme bildirimleri",(body,ctx)=>{
 if(!ctx.notices.length){body.append(status("Yeni bildirim yok."));return;}
 for(const entry of ctx.notices){const row=enc("div",entry.message,"garageos-box");row.append(enc("small",clock.format(entry.date)));body.append(row);}
}));
export function openOffice(opts={}){
 const prev=document.activeElement;
 const root=enc("section",null,"garageos"), sky=enc("div",null,"garageos-sky"), shortcuts=enc("nav",null,"garageos-shortcuts"), task=enc("div",null,"garageos-task"), launch=enc("nav",null,"garageos-start"), windows=enc("main",null,"garageos-windows"), active=enc("div",null,"garageos-tabs"), clockNode=enc("time"), banner=enc("div",null,"garageos-toast");
 root.setAttribute("role","dialog");root.setAttribute("aria-modal","true");root.setAttribute("aria-label","Galeri OS");banner.setAttribute("aria-live","polite");sky.setAttribute("aria-hidden","true");launch.hidden=true;
 let z=2,closed=false,toastTimer,office=storedState(opts.getState?.()?.office),focusId=null;
 const open=new Map(), notices=[];
 const cue=(name)=>opts.playCue?.(name);
 function action(label,fn,klass,said=label){const b=enc("button",label,klass);b.type="button";b.setAttribute("aria-label",said);b.onclick=()=>{cue("click");fn(b);};return b;}
 function notice(message,error=false){if(closed)return;notices.unshift({message,date:Date.now()});if(notices.length>20)notices.pop();banner.textContent=message;banner.classList.toggle("error",error);banner.classList.add("show");clearTimeout(toastTimer);toastTimer=setTimeout(()=>banner.classList.remove("show"),2800);cue(error?"error":"confirm");if(open.has("notify"))render(open.get("notify"));}
 function officeState(){return storedState(opts.getState?.()?.office||office);}
 async function update(next){
  const value=storedState({...officeState(),...next});
  try{if(await opts.onOfficeUpdate?.(value)===false)return false;}catch{return false;}
  office=value;refresh();return true;
 }
 async function trade(verb,c){
  let ok;try{ok=await opts.trade?.(verb,c.id);}catch{ok=false;}
  if(!ok){notice("İşlem gerçekleşmedi. Bakiyeyi ve stoku kontrol et.",true);return false;}
  if(opts.online){refresh();notice("İşlem sunucuya gönderildi.");return true;}
  refresh();
  notice(verb==="buy"?"Araç satın alma işlemi tamamlandı.":"Araç satışı tamamlandı.");
  return true;
 }
 const context=()=>({getState:()=>opts.getState?.()||{},ownerName:()=>truncate(opts.ownerName?.()||"Misafir",24),catalog:opts.catalog||[],online:!!opts.online,listingAction:opts.listingAction,office:officeState(),notices,action,notice,update,trade,focus,refresh,customizations:opts.customizations,preview:opts.preview,customize:opts.customize});
 function render(w){w.body.replaceChildren();w.app.render(w.body,context());}
 function refresh(){if(closed)return;for(const w of open.values())if(!w.el.hidden&&!(opts.online&&w.body.querySelector("form:focus-within")))render(w);}
 function front(w){const wasHidden=w.el.hidden;focusId=w.id;w.el.hidden=false;w.el.style.zIndex=String(++z);if(wasHidden)render(w);for(const p of open.values())p.btn.setAttribute("aria-pressed",String(!p.el.hidden&&p===w));}
 function remove(w){open.delete(w.id);w.el.remove();w.btn.remove();if(focusId===w.id)focusId=null;cue("back");}
 function focus(id){
  if(closed)return;
  launch.hidden=true;
  let w=open.get(id);
  if(w){front(w);return;}
  const app=modules.get(id);if(!app)return;
  const box=enc("article",null,"garageos-window"), bar=enc("div",null,"garageos-titlebar"), label=enc("span","GALERİ OS  /  "+app.title), buttons=enc("div",null,"garageos-window-actions"), body=enc("div",null,"garageos-window-body"), btn=action(app.title,()=>{
   if(!w.el.hidden&&focusId===id){w.el.hidden=true;w.btn.setAttribute("aria-pressed","false");focusId=null;}else front(w);
  },"","Pencere: "+app.title);
  box.setAttribute("aria-label",app.title);
  bar.append(label,buttons);
  buttons.append(action("–",()=>{box.hidden=true;btn.setAttribute("aria-pressed","false");focusId=null;},"","Küçült"),action("□",()=>box.classList.toggle("maximized"),"","Büyüt / Geri yükle"),action("×",()=>remove(w),"window-close","Uygulamayı kapat"));
  box.append(bar,body);windows.append(box);active.append(btn);w={id,app,el:box,body,btn};open.set(id,w);
  if(open.size>1){const shift=Math.min((open.size-1)*18,72);box.style.transform="translate("+shift+"px,"+shift+"px)";w.x=shift;w.y=shift;}
  box.addEventListener("pointerdown",()=>front(w));
  bar.addEventListener("dblclick",e=>{if(!e.target.closest("button"))box.classList.toggle("maximized");});
  let drag=null;
  bar.onpointerdown=e=>{if(e.button!==0||e.target.closest("button")||box.classList.contains("maximized")||matchMedia("(max-width:700px)").matches)return;front(w);bar.setPointerCapture(e.pointerId);drag=[e.pointerId,e.clientX,e.clientY,w.x||0,w.y||0];};
  bar.onpointermove=e=>{if(!drag||e.pointerId!==drag[0])return;const r=box.getBoundingClientRect(), limit=windows.getBoundingClientRect();const margin=50;const x=Math.max(limit.left+margin-r.right+(w.x||0),Math.min(drag[3]+e.clientX-drag[1],limit.right-margin-r.left+(w.x||0)));const y=Math.max(limit.top-r.top+(w.y||0),Math.min(drag[4]+e.clientY-drag[2],limit.bottom-margin-r.top+(w.y||0)));w.x=x;w.y=y;box.style.transform="translate("+x+"px,"+y+"px)";};
  bar.onlostpointercapture=()=>{drag=null;};
  render(w);front(w);cue("open");
 }
 function close(){
  if(closed)return;closed=true;clearInterval(timer);clearTimeout(toastTimer);document.removeEventListener("keydown",keys,true);root.remove();cue("back");opts.onClose?.();if(prev?.isConnected)prev.focus({preventScroll:true});
 }
 function keys(e){
  if(e.key==="Escape"){e.preventDefault();e.stopPropagation();if(!launch.hidden)launch.hidden=true;else close();return;}
  if(e.key==="Tab"){
   const takes=[...root.querySelectorAll("button:not(:disabled),select,input,textarea")].filter(el=>el.getClientRects().length);
   if(!takes.length)return;
   if(e.shiftKey&&document.activeElement===takes[0]){e.preventDefault();takes.at(-1).focus();}
   if(!e.shiftKey&&document.activeElement===takes.at(-1)){e.preventDefault();takes[0].focus();}
  }
 }
 for(const [id,app] of modules){
   if(id!=="notify"){const icon=action(glyphs[id]||"◇",()=>focus(id),"garageos-shortcut",app.title+" kısayolu");icon.append(enc("small",app.title));shortcuts.append(icon);}
   launch.append(action(app.title,()=>focus(id)));
 }
 const start=action("▦  Başlat",()=>{launch.hidden=!launch.hidden;if(!launch.hidden)launch.querySelector("button")?.focus();},"accent");
 task.append(start,active,action("Bildirim",()=>focus("notify"),"","Bildirim merkezi"),clockNode,action("Bilgisayardan çık",close,"garageos-exit"));
 function tick(){clockNode.textContent=clock.format(new Date());}
 const timer=setInterval(tick,10000);tick();
 root.append(sky,shortcuts,windows,launch,task,banner);
 root.addEventListener("contextmenu",e=>{if(e.target===root||e.target===sky||e.target===windows){e.preventDefault();launch.hidden=!launch.hidden;}});
 document.body.append(root);document.addEventListener("keydown",keys,true);focus("dashboard");start.focus({preventScroll:true});
 return {close,refresh,focus};
}
