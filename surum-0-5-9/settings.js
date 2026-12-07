const KEY = 'garaj.settings.v1';
const defaults = {
  fullscreen: false, fpsLimit: 0, quality: 'medium',
  sensitivity: 1, fov: 75, headBob:true, headBobStrength:68, cameraSway:true, cameraSwayStrength:44, runCamera:true, cameraSmoothing:25, tutorial: true, autosave: true, damage: true,
  economy: 'normal', traffic: 50, customers: 50,
  volume: {master: 100, menu: 65, ui: 75, game: 85, engine: 75, mechanics: 75, ambience: 65, music: 50, npc: 75},
  controls: {forward:'KeyW', back:'KeyS', left:'KeyA', right:'KeyD', interact:'KeyE',
    drive:'KeyF', brake:'Space', sprint:'ShiftLeft', inventory:'KeyI', menu:'Escape'},
  language:'tr', multiplayer:{publicRooms:true,maxPlayers:8}
};
const clone = v => JSON.parse(JSON.stringify(v));
const profiles = Object.freeze({
  low:    {height:720,  mobileHeight:560, viewDistance:42, shadowQuality:'low',    shadowDistance:12, textureQuality:'low',    reflectionQuality:'sky', floorGloss:63},
  medium: {height:900,  mobileHeight:720, viewDistance:65, shadowQuality:'medium', shadowDistance:21, textureQuality:'medium', reflectionQuality:'local', floorGloss:74},
  high:   {height:1200, mobileHeight:900, viewDistance:85, shadowQuality:'high',   shadowDistance:30, textureQuality:'high',   reflectionQuality:'local', floorGloss:81}
});
const validQuality = value => Object.hasOwn(profiles,value) ? value : 'medium';
export function gameSettings(saved,{coarse=false,height=0}={}) {
  const quality=validQuality(saved.quality);
  const {height:target, mobileHeight, ...shading}=profiles[quality];
  const budget=coarse?mobileHeight:target;
  return {...saved,...shading,quality,
    resolution:height>budget?'1280x'+budget:'auto',
    lightingPeriod:'day',sunStrength:78,
    dynamicShadows:quality==='high'&&!coarse,
    ...(coarse?{shadowQuality:quality==='high'?'medium':shading.shadowQuality,shadowDistance:Math.min(shading.shadowDistance,21),reflectionQuality:'sky'}:{})
  };
}
let active = null;
export function getSettings() {
  if (active) return clone(active);
  let saved;
  try { saved = JSON.parse(globalThis.localStorage.getItem(KEY)); } catch {}
  const result = clone(defaults);
  for (const k of Object.keys(result)) {
    const value = saved?.[k];
    if (typeof result[k] === 'object') {
      for (const subkey of Object.keys(result[k])) {
        if (typeof value?.[subkey] === typeof result[k][subkey]) result[k][subkey] = value[subkey];
      }
    } else if (typeof value === typeof result[k]) result[k] = value;
  }
  result.quality=validQuality(result.quality);
  return result;
}
export function storeSettings(settings) {
  active = clone(settings);
  try { globalThis.localStorage.setItem(KEY, JSON.stringify(active)); return true; } catch { return false; }
}
const qual = [['low','Düşük'],['medium','Orta'],['high','Yüksek']];
const categories = {
  'Görüntü':[
    ['quality','Grafik kalitesi',qual,'Çözünürlüğü, dokuları, gölgeleri ve yansımaları birlikte ayarlar.'],
    ['fullscreen','Tam ekran','bool'],
    ['fpsLimit','FPS limiti',[[0,'Sınırsız'],[30,'30'],[60,'60'],[120,'120'],[144,'144']]]],
  'Oynanış':[
    ['sensitivity','Kamera hassasiyeti',[.2,3,.1,'×'],'','range'], ['fov','Kamera görüş açısı',[55,105,1,'°'],'','range'],
    ['headBob','Adım kamera hareketi','bool'],['headBobStrength','Adım hareketi şiddeti',[0,100,1,'%'],'','range'],['cameraSway','Kamera ağırlık aktarımı','bool'],['cameraSwayStrength','Ağırlık aktarımı şiddeti',[0,100,1,'%'],'','range'],['runCamera','Koşu kamera hareketi','bool'],['cameraSmoothing','Kamera yumuşatma',[0,100,1,'%'],'','range'],['motionBlur','Motion Blur','bool','Web akıcılığı için devre dışı.'],['tutorial','Rehber görevlerini göster','bool'],['autosave','Otomatik kaydet','bool'],['damage','Araç hasarı','bool'],
    ['economy','Ekonomi zorluğu',[['easy','Kolay'],['normal','Normal'],['hard','Zor']]],
    ['traffic','NPC trafiği',[0,100,5,'%'],'','range'], ['customers','Müşteri yoğunluğu',[0,100,5,'%'],'','range']],
  'Ses': ['Genel ses','Menü sesleri','Arayüz efektleri','Oyun içi sesler','Motor sesleri','Araç mekanik sesleri','Ortam sesleri','Müzik','İnsan ve NPC sesleri'].map((name,i)=>[
    'volume.'+Object.keys(defaults.volume)[i],name,[0,100,1,'%'],'','range']),
  'Kontroller': ['İleri','Geri','Sol','Sağ','Etkileşim','Araç kullanma','El freni','Koşma','Envanter','Menü'].map((name,i)=>[
    'controls.'+Object.keys(defaults.controls)[i],name,'key']),
  'Çok Oyunculu': [['multiplayer.publicRooms','Yeni odalar herkese açık','bool'],['multiplayer.maxPlayers','Varsayılan oyuncu limiti',Array.from({length:7},(_,i)=>[i+2,String(i+2)])]],
  'Dil': [['language','Arayüz dili',[['tr','Türkçe'],['en','English']],'İngilizce çeviri bu sürümde yok.']]
};
function node(tag,cls,value) {
  const el=document.createElement(tag);
  if(cls)el.className=cls;
  if(value!==undefined)el.textContent=value;
  return el;
}
function button(label,action,cls='button') {
  const el=node('button',cls,label);el.type='button';el.onclick=action;return el;
}
const read = (data,key) => key.includes('.') ? data[key.split('.')[0]][key.split('.')[1]] : data[key];
function write(data,key,value) {
  if(key.includes('.')) { const [a,b]=key.split('.');data[a][b]=value; }
  else data[key]=value;
}
const friendly = c => ({Escape:'Esc',Space:'Boşluk',ShiftLeft:'Sol Shift',ShiftRight:'Sağ Shift'})[c] || c.replace(/^(Key|Digit)/,'');
export function renderSettings(container,ctx={}) {
  let draft=getSettings(), category=Object.keys(categories)[0], cancelKeys=()=>{}, busy=false;
  const panel=node('section','settings-screen panel');
  const nav=node('nav','settings-tabs'); nav.setAttribute('aria-label','Ayar kategorileri');
  const body=node('div','settings-rows');
  const content=node('div','settings-layout');
  const art=node('aside','settings-art');art.setAttribute('aria-hidden','true');
  art.append(node('div','settings-art-image'),node('small','settings-art-caption','GALERİ / GÖRÜNTÜ PROFİLİ'));
  content.append(nav,body,art);
  const headings={'Görüntü':'Görüntü Ayarları','Oynanış':'Oynanış Ayarları','Ses':'Ses Ayarları','Kontroller':'Kontrol Ayarları','Çok Oyunculu':'Çok Oyunculu Ayarları','Dil':'Dil Ayarları'};
  const tabs={'Görüntü':'display','Oynanış':'controller','Ses':'speaker','Kontroller':'keyboard','Çok Oyunculu':'users','Dil':'language'};
  const status=node('div','settings-status');status.setAttribute('role','status');
  const footer=node('div','settings-actions panel-actions');
  const supported = ctx.supportedSettings;
  const isSupported = k => {
    if (typeof supported==='function') return supported(k);
    if (supported) {
      const items=new Set(supported);
      return items.has(k) || (k.includes('.') && items.has(k.split('.')[0]));
    }
    return ['fullscreen','autosave','multiplayer.maxPlayers','multiplayer.publicRooms','volume.ui'].includes(k);
  };
  function draw() {
    cancelKeys();
    nav.replaceChildren();body.replaceChildren(node('h3','settings-heading',headings[category]));
    content.dataset.tab=tabs[category];
    art.hidden=category!=='Görüntü';
    for(const key of Object.keys(categories)) {
      const tab=button(key,()=>{category=key;draw();body.animate?.([{opacity:.3,transform:'translateY(4px)'},{opacity:1,transform:'translateY(0)'}],{duration:145,easing:'ease-out'});},'button settings-tab'+(key===category?' active':''));
      const svg=document.createElementNS('http://www.w3.org/2000/svg','svg');
      svg.setAttribute('class','icon');svg.setAttribute('aria-hidden','true');
      const use=document.createElementNS('http://www.w3.org/2000/svg','use');
      use.setAttribute('href','#i-'+tabs[key]);svg.append(use);tab.prepend(svg);
      tab.setAttribute('aria-current',key===category?'true':'false');nav.append(tab);
    }
    for(const [key,label,type,note,kind] of categories[category]) {
      const enabled=isSupported(key);
      const row=node('div','settings-row'+(!enabled?' unavailable':''));
      const title=node('label','settings-label',label);const id='garaj-option-'+key.replace('.','-');title.htmlFor=id;
      const desc=node('div','settings-description');desc.append(title);
      if (!enabled || (key==='fullscreen' && !document.fullscreenEnabled)) {
        desc.append(node('small','muted',!enabled?(note||'Bu özellik henüz oyuna bağlı değil.'):'Tam ekran bu tarayıcıda kullanılamıyor.'));
      } else if (note) {
        desc.append(node('small','muted',note));
      }
      const value=read(draft,key);
      let control;
      if (type==='bool') {
        control=node('input','settings-toggle');control.type='checkbox';control.checked=value;
        control.onchange=()=>write(draft,key,control.checked);
      } else if (type==='key') {
        control=button(friendly(value),()=>{
          cancelKeys();
          control.textContent='Bir tuşa bas';
          function capture(e) {
            if (!panel.isConnected) { window.removeEventListener('keydown',capture,true); return; }
            if(e.repeat || !e.code || e.metaKey || e.ctrlKey || e.altKey) return;
            e.preventDefault();e.stopImmediatePropagation();
            const action=key.split('.')[1];
            const conflict=Object.keys(draft.controls).find(item=>item!==action&&draft.controls[item]===e.code);
            cancelKeys();
            if(conflict) {status.textContent='Bu tuş başka bir harekete atanmış.';return;}
            write(draft,key,e.code);control.textContent=friendly(e.code);status.textContent='';
          }
          window.addEventListener('keydown',capture,true);
          cancelKeys=()=>{window.removeEventListener('keydown',capture,true);control.textContent=friendly(read(draft,key));cancelKeys=()=>{};};
          control.onblur=()=>cancelKeys();
        },'button settings-key');
      } else if (kind==='range') {
        control=node('input','settings-range');control.type='range';
        [control.min,control.max,control.step]=type;control.value=value;
        const output=node('output','settings-number',value+type[3]);
        const meter=()=>control.style.setProperty('--meter',100*(Number(control.value)-type[0])/(type[1]-type[0])+'%');
        meter();control.oninput=()=>{meter();write(draft,key,+control.value);output.textContent=control.value+type[3];if(key.startsWith('volume.'))ctx.previewAudio?.(draft.volume);};
        row.append(desc,output);
      } else {
        control=node('select','settings-select');
        for(const [option,caption] of type) {
          const opt=node('option','',caption); opt.value=option; opt.selected=option===value;control.append(opt);
        }
        control.onchange=()=>write(draft,key,typeof value==='number'?+control.value:control.value);
      }
      control.id=id;control.disabled=!enabled||(key==='fullscreen'&&!document.fullscreenEnabled);
      if(!desc.parentNode)row.append(desc);
      row.append(control);body.append(row);
    }
  }
  const apply=button('Uygula',async()=>{
    if(busy)return;
    cancelKeys();busy=true;apply.disabled=true;
    try {
      const chosen=clone(draft);
      if (isSupported('fullscreen') && Boolean(document.fullscreenElement)!==chosen.fullscreen) {
        try {
          if (chosen.fullscreen) await document.documentElement.requestFullscreen();
          else await document.exitFullscreen();
        } catch { chosen.fullscreen=Boolean(document.fullscreenElement); }
      }
      const warning = draft.fullscreen!==chosen.fullscreen;
      await ctx.applySettings?.(chosen);
      draft=chosen; const written=storeSettings(chosen); draw();
      status.textContent=warning?'Uygulandı; tarayıcı tam ekran isteğini reddetti.':written?'Ayarlar kaydedildi.':'Ayarlar uygulandı; tarayıcıda kalıcı saklanamadı.';
    } catch { status.textContent='Ayarlar uygulanamadı. Tekrar dene.'; }
    finally { busy=false;apply.disabled=false; }
  },'button primary');
  footer.append(button('Varsayılan',()=>{
    draft=clone(defaults);draw();status.textContent='Varsayılanlar hazır. Kaydetmek için Uygula’ya bas.';
  }),apply);
  panel.append(content,status,footer);
  container.replaceChildren(panel);draw();
}
