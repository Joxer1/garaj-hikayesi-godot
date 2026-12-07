const KEY='garaj.saves.v1';
const clone=v=>JSON.parse(JSON.stringify(v));
let fallback=null;
export function getSaves() {
  if (fallback) return clone(fallback);
  try {
    const parsed=JSON.parse(globalThis.localStorage.getItem(KEY));
    return Array.isArray(parsed)?parsed.filter(s=>s&&typeof s.id==='string'&&typeof s.name==='string').sort((a,b)=>Date.parse(b.updatedAt)-Date.parse(a.updatedAt)): [];
  } catch { return []; }
}
function persist(slots) {
  const sorted=slots.sort((a,b)=>Date.parse(b.updatedAt)-Date.parse(a.updatedAt));
  try { globalThis.localStorage.setItem(KEY,JSON.stringify(sorted));fallback=null;return true; }
  catch {fallback=clone(sorted);return false;}
}
const number=v=>Number.isFinite(Number(v))?Math.max(0,Number(v)):0;
function meta(state,previous={}) {
  return {
    playSeconds:number(state.playSeconds??state.play_seconds??previous.playSeconds),
    vehicleCount:number(state.vehicleCount??state.vehicle_count??(Array.isArray(state.owned)?state.owned.length:undefined)??previous.vehicleCount),
    garageValue:number(state.garageValue??state.garage_value??previous.garageValue),
    money:number(state.money??previous.money)
  };
}
export function makeSave(name,state={}) {
  const clean=String(name??'').trim().slice(0,60);
  if(!clean) return null;
  const now=new Date().toISOString();
  const id=globalThis.crypto?.randomUUID?.()??(Date.now().toString(36)+'-'+Math.random().toString(36).slice(2));
  const slot={id,name:clean,createdAt:now,updatedAt:now,...meta(state),state:clone(state)};
  return {...slot,persisted:persist([slot,...getSaves()])};
}
export function updateSave(id,state={}) {
  const all=getSaves(), index=all.findIndex(slot=>slot.id===id);
  if(index<0)return null;
  const prev=all[index];
  const latest={...prev,updatedAt:new Date().toISOString(),...meta(state,prev),state:clone({...prev.state,...state})};
  all[index]=latest;
  return {...latest,persisted:persist(all)};
}
export function deleteSave(id) {
  const all=getSaves(), next=all.filter(slot=>slot.id!==id);
  if(next.length===all.length)return false;
  return persist(next);
}
export function getLatestSave(){ return getSaves()[0]||null; }
function node(tag,cls,value) {
  const el=document.createElement(tag);
  if(cls)el.className=cls;
  if(value!==undefined)el.textContent=value;
  return el;
}
function button(label,action,cls='button') {
  const el=node('button',cls,label);el.type='button';el.onclick=action;return el;
}
const amount = new Intl.NumberFormat('tr-TR',{style:'currency',currency:'TRY',maximumFractionDigits:0});
const date = new Intl.DateTimeFormat('tr-TR',{dateStyle:'medium',timeStyle:'short'});
function time(seconds) {
  const min=Math.floor(number(seconds)/60); return min>59?Math.floor(min/60)+' sa '+(min%60)+' dk':min+' dk';
}
function dateText(iso) { const timestamp=Date.parse(iso);return Number.isFinite(timestamp)?date.format(timestamp):'Bilinmiyor'; }
export function renderSaves(container,ctx={}) {
  const panel=node('section','saves-screen panel');
  const list=node('div','save-list');
  const status=node('div','save-status');status.setAttribute('role','status');
  const title=node('div','save-header');
  title.append(node('h2','screen-title','Kayıt Yükle'),button('Yeni Kayıt',openNew,'button primary'));
  const footer=node('div','save-actions panel-actions');footer.append(button('Geri',()=>ctx.back?.()));
  if(ctx.manualSave) footer.append(button('Şimdi Kaydet',async()=>{
    try { const result=await ctx.manualSave();status.textContent=result===false||result?.persisted===false?'Kayıt tarayıcıya yazılamadı.':'Oyun kaydedildi.';draw(); }
    catch { status.textContent='Oyun kaydedilemedi.'; }
  },'button primary'));
  function dialog(label,origin) {
    const d=node('dialog','save-dialog');
    d.setAttribute('aria-label',label); d.append(node('h3','dialog-title',label));
    panel.append(d);
    d.addEventListener('close',()=>{d.remove();origin?.focus();},{once:true});
    return d;
  }
  function openNew(event) {
    const d=dialog('Yeni Kayıt',event?.currentTarget);
    const form=node('form','save-form');
    const label=node('label','', 'Kayıt adı');
    const field=node('input','save-name');
    field.type='text';field.required=true;field.maxLength=60;field.autocomplete='off';
    label.append(field);
    const msg=node('p','save-status');msg.setAttribute('role','status');
    const actions=node('div','panel-actions');
    const submit=node('button','button primary','Oluştur');submit.type='submit';
    actions.append(button('Vazgeç',()=>d.close()),submit);
    form.append(label,msg,actions);d.append(form);d.showModal();field.focus();
    form.onsubmit=async e=>{
      e.preventDefault();
      const name=field.value.trim();if(!name){msg.textContent='Bir kayıt adı gir.';return;}
      submit.disabled=true;
      try{
        const result=ctx.newSave?await ctx.newSave(name):makeSave(name);
        if(result===false||result===null)throw new Error('Kaydedilemedi');
        if(result?.persisted===false)status.textContent='Kayıt yalnızca bu oturumda saklanabildi.';
        d.close();draw();
      }catch {msg.textContent='Kayıt oluşturulamadı. Tekrar dene.';submit.disabled=false;}
    };
  }
  function remove(slot,origin) {
    const d=dialog('Kayıt Sil',origin);
    d.append(node('p','','“'+slot.name+'” kalıcı olarak silinsin mi?'));
    const actions=node('div','panel-actions');
    const abort=button('Vazgeç',()=>d.close());
    actions.append(abort,button('Kaydı Sil',async()=>{
      try {
        if(ctx.deleteSave && await ctx.deleteSave(slot)===false)throw new Error('Silinemedi');
        const deleted=deleteSave(slot.id);
        status.textContent=deleted?'Kayıt silindi.':'Kayıt bu oturumdan silindi; kalıcı saklama değiştirilemedi.';
        d.close();draw();
      } catch { status.textContent='Kayıt silinemedi.';d.close(); }
    },'button danger'));
    d.append(actions);d.showModal();abort.focus();
  }
  function draw(){
    const slots=getSaves();list.replaceChildren();
    if(!slots.length)list.append(node('p','save-empty muted','Henüz kayıt yok. Yeni bir kayıt oluşturabilirsin.'));
    for(const slot of slots){
      const card=node('article','save-card');
      const details=node('dl','save-details');
      for(const [key,value] of [
        ['Son oynanma',dateText(slot.updatedAt)],['Oyun süresi',time(slot.playSeconds)],
        ['Araç sayısı',String(number(slot.vehicleCount))],['Galeri değeri',amount.format(number(slot.garageValue))],
        ['Oyuncu parası',amount.format(number(slot.money))]
      ]){
        const stat=node('div','save-stat');stat.append(node('dt','muted',key),node('dd','',value));details.append(stat);
      }
      const actions=node('div','panel-actions');
      actions.append(button('Yükle',async()=>{
        try { const loaded=await ctx.resumeSave?.(slot); if(loaded===false)throw new Error('Yüklenemedi'); }
        catch {status.textContent='Kayıt yüklenemedi.';}
      },'button primary'),button('Sil',e=>remove(slot,e.currentTarget),'button danger'));
      card.append(node('h3','save-name',slot.name),details,actions);list.append(card);
    }
  }
  panel.append(title,node('p','muted','Kayıtlar ve ayarlar bu tarayıcıda saklanır.'),list,status,footer);
  container.replaceChildren(panel);draw();
}
