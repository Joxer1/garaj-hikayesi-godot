const modes = {free:'Serbest', economy:'Ekonomi', competitive:'Rekabet'};
const maps = {showroom:'Otomobil Galerisi'};
const errors = {
  invalid_session:'Oyuncu oturumun sona erdi. Adını yeniden gir.',
  invalid_username:'Oyuncu adın 2–24 karakter olmalı.',
  invalid_room_password:'Oda şifresi yanlış.',
  not_member:'Bu odaya artık bağlı değilsin.',
  removed_from_room:'Oda sahibi seni bu odadan çıkardı.',
  host_only:'Bu işlemi yalnızca oda sahibi yapabilir.',
  below_room_count:'Oyuncu sınırı odadaki oyuncu sayısından küçük olamaz.',
  already_in_room:'Zaten başka bir odadasın. Önce o odadan ayrıl.',
  too_many_requests:'Çok sık denedin. Biraz bekle ve tekrar dene.',
  insufficient_balance:'Ortak kasada yeterli para yok.',
  vehicle_in_use:'Araç şu anda kullanımda.',
  not_driver:'Bu aracı sen sürmüyorsun.',
  not_owned:'Bu araç galeriye ait değil.',
  unauthorized:'Oyuncu oturumu geçersiz. Adını yeniden gir.',
  room_not_found:'Oda artık açık değil.',
  room_full:'Oda dolu.',
  wrong_password:'Oda şifresi yanlış.',
  invalid_password:'Oda şifresi yanlış.',
  invalid_name:'Geçerli bir oyuncu adı yaz.',
  forbidden:'Bu işlemi yalnızca oda sahibi yapabilir.',
  room_started:'Bu oda oyuna çoktan başladı.',
  kicked:'Oda sahibi seni odadan çıkardı.',
  room_closed:'Oda kapatıldı.',
  insufficient_funds:'Ortak kasada yeterli para yok.',
  office_in_use:'Bilgisayarı şu anda başka bir oyuncu kullanıyor.',
  office_not_near:'Bilgisayara yaklaşman gerekiyor.',
  not_office_user:'Bu işlem için önce bilgisayarı kullan.',
  invalid_listing:'İlan bilgilerini kontrol et.',
  already_listed:'Bu araç için zaten bir ilan var.',
  listing_not_found:'Bu ilan artık yayında değil.',
  network:'Oda sunucusuna bağlanılamadı.',
};
const sessionKey = 'garaj.guest/v1';
const pendingRoomKey = 'garaj.room/v1';
function readStore(key, fallback) {
  try { return JSON.parse(localStorage.getItem(key)) ?? fallback; } catch { return fallback; }
}
function writeStore(key, value) {
  try { if (value == null) localStorage.removeItem(key); else localStorage.setItem(key, JSON.stringify(value)); } catch {}
}
function endpoint(base, path) {
  const url = new URL(base || location.origin, location.origin);
  if (!['http:', 'https:'].includes(url.protocol) || url.username || url.password) throw new Error('Geçersiz sunucu adresi.');
  return new URL(url.pathname.replace(/\/$/, '') + path, url.origin);
}
export const formatRoomError = error => errors[error?.code] || errors[error?.message] || error?.message || 'İşlem tamamlanamadı.';
export function createGuestSession({apiBase = globalThis.GARAJ_API_BASE || ''} = {}) {
  const prefix = sessionKey + ':' + apiBase;
  let guest = readStore(prefix, null);
  async function request(path, {body, method, authenticated = false, signal} = {}) {
    const headers = {Accept:'application/json'};
    if (body !== undefined) headers['Content-Type'] = 'application/json';
    if (authenticated && guest?.token) headers.Authorization = 'Bearer ' + guest.token;
    let response;
    try {
      response = await fetch(endpoint(apiBase, path), {method:method || (body === undefined ? 'GET' : 'POST'), body:body === undefined ? undefined : JSON.stringify(body), headers, cache:'no-store', signal});
    } catch (error) {
      if (error?.name === 'AbortError') throw error;
      throw new Error(errors.network);
    }
    let value;
    try { value = await response.json(); } catch { throw new Error('Çok oyunculu sunucusu bu adreste etkin değil.'); }
    if (!response.ok) {
      if (authenticated && response.status === 401) { guest = null; writeStore(prefix, null); }
      const code = typeof value.error === 'string' ? value.error : value.error?.code || value.code || value.detail;
      const error = Object.assign(new Error(errors[code] || value.message || (typeof value.error === 'string' && /\s/.test(code) ? code : null) || `İşlem tamamlanamadı (HTTP ${response.status}).`), {status:response.status, code});
      throw error;
    }
    return value;
  }
  return {
    get value() { return guest; },
    clear() { guest = null; writeStore(prefix, null); },
    request,
    async enter(name) {
      const result = await request('/api/auth/guest', {body:{username:name.trim()}});
      const identity = result.guest || result.user || result.profile || result;
      const id = identity.id || identity.user_id;
      if (!id || !result.token) throw new Error('Sunucu oyuncu oturumu oluşturamadı.');
      guest = {id, name:identity.name || identity.username || name.trim(), user:identity, token:result.token};
      writeStore(prefix, guest);
      return guest;
    }
  };
}
const el = (tag, cls, txt) => {
  const node = document.createElement(tag);
  if (cls) node.className = cls;
  if (txt != null) node.textContent = txt;
  return node;
};
const append = (node, ...children) => { node.append(...children.filter(Boolean)); return node; };
const button = (text, action, secondary = false) => {
  const node = el('button', `rooms-button ${secondary ? 'rooms-alt' : ''}`, text);
  node.type = 'button';
  node.addEventListener('click', action);
  return node;
};
function input(type, placeholder, options = {}) {
  return Object.assign(el('input', 'rooms-input'), {type, placeholder, ...options});
}
function select(labels, empty) {
  const node = el('select', 'rooms-input');
  if (empty) node.append(new Option(empty, ''));
  for (const [key, label] of Object.entries(labels)) node.append(new Option(label, key));
  return node;
}
function field(label, node) { return append(el('label', 'rooms-field'), el('span', '', label), node); }
function submitButton(label) { return Object.assign(el('button','rooms-button',label), {type:'submit'}); }
const idOf = user => user?.id || user?.user_id;
const ownerOf = room => room?.owner_id || idOf(room?.owner) || idOf(room?.members?.find(member => member.owner || member.is_owner));
const ownerNameOf = room => room.owner_name || room.owner?.name || room.owner?.username || room.owner || '—';
const membersOf = room => room?.members || room?.players || [];
const countOf = room => room.count ?? membersOf(room).length;
const eur = value => new Intl.NumberFormat('tr-TR', {style:'currency', currency:'TRY', maximumFractionDigits:0}).format(value);
export function filterRooms(rooms, search = '', mode = '', map = '') {
  const query = search.trim().toLocaleLowerCase('tr');
  return rooms.filter(room => (!mode || room.mode === mode) && (!map || room.map === map) &&
    (!query || [room.name, ownerNameOf(room), modes[room.mode], maps[room.map]].some(value => String(value || '').toLocaleLowerCase('tr').includes(query))));
}
export function initRooms(root, options = {}) {
  const {onGameStart, onRoomUpdate, onPose, onError, onGuest, onLeave, onGameEvent} = options;
  const apiBase = options.apiBase || globalThis.GARAJ_API_BASE || '';
  const session = options.session || createGuestSession({apiBase});
  const lastRoomStorage = pendingRoomKey + ':' + apiBase;
  let active = true, visible = false, busy = false, socket = null, socketAttempt = 0, retry = null, timer = null;
  let room = null, lastGame = null, intentionalClose = false, channelReady = false, roomRows = [], latency = null, catalog = [];
  let leaveConfirmation = null;
  let version = -1;
  const request = (path, body, method) => session.request(path, {body, method, authenticated:true});
  const pushEvent = (name, detail) => root.dispatchEvent(new CustomEvent('garaj:' + name, {bubbles:true, detail}));
  const panel = el('section', 'rooms-panel');
  const notice = el('p', 'rooms-notice');
  notice.setAttribute('role','status');
  const browser = el('div', 'rooms-list');
  const lobby = el('div', 'rooms-lobby');
  const heading = el('h2', '', 'Çok Oyunculu');
  const connection = el('span', 'rooms-connection');
  const headingWrap = append(el('div','rooms-heading'), heading, connection);
  const search = input('search', 'Oda veya oyuncu ara');
  search.setAttribute('aria-label','Oda veya oyuncu ara');
  const filterMode = select(modes, 'Tüm modlar');
  const filterMap = select(maps, 'Tüm haritalar');
  filterMode.setAttribute('aria-label','Oyun modunu filtrele');
  filterMap.setAttribute('aria-label','Haritayı filtrele');
  const refreshButton = button('Yenile', () => void refresh(), true);
  const list = el('div','rooms-results');
  const empty = el('p','rooms-empty','Çevrim içi odalar yükleniyor…');
  const guestName = input('text','Oyuncu adın', {maxLength:24,minLength:2,required:true,autocomplete:'nickname'});
  const guestForm = append(el('form','rooms-form rooms-guest-form'), field('Oyuncu adı',guestName), submitButton('Devam Et'));
  const guestLine = el('p','rooms-guest-name');
  const createPanel = el('details','rooms-create');
  createPanel.append(el('summary','','Oda oluştur'));
  const roomName = input('text','Örn. Gece Galerisi', {maxLength:40,minLength:2,required:true});
  const roomMode = select(modes);
  const roomMap = select(maps);
  const roomLimit = input('number','8', {min:'2',max:'8',value:'8',required:true});
  const roomSecret = input('password','Boşsa herkese açık', {maxLength:64,autocomplete:'new-password'});
  const createForm = append(el('form','rooms-form'), field('Oda adı',roomName), field('Oyun modu',roomMode), field('Harita',roomMap),
    field('Oyuncu sınırı',roomLimit), field('Oda şifresi (isteğe bağlı)',roomSecret), submitButton('Odayı Oluştur'));
  createPanel.append(createForm);
  createPanel.addEventListener('toggle',()=>{
    if(!createPanel.open)return;
    const defaults=options.getDefaults?.()||{};
    roomLimit.value=String(Math.min(8,Math.max(2,Number(defaults.maxPlayers)||8)));
    roomSecret.required=defaults.publicRooms===false;
    roomSecret.placeholder=roomSecret.required?'Şifre gerekli':'Boşsa herkese açık';
  });
  const joinDialog = el('dialog','rooms-dialog');
  const joinTitle = el('h3','','Şifreli oda');
  const joinSecret = input('password','Oda şifresi',{required:true,maxLength:64,autocomplete:'off'});
  const joinBtn = submitButton('Katıl');
  const joinForm = append(el('form','rooms-form'), joinTitle, field('Oda şifresi',joinSecret), joinBtn);
  const joinError = el('p','rooms-notice');
  joinError.setAttribute('role','alert');
  joinForm.append(button('Vazgeç',()=>joinDialog.close(),true), joinError);
  joinDialog.append(joinForm);
  const confirmDialog = el('dialog','rooms-dialog');
  const confirmTitle = el('h3');
  const confirmYes = button('Onayla', () => {
    const action = leaveConfirmation;
    confirmDialog.close();
    if (action) void perform(action);
  });
  confirmDialog.append(confirmTitle, append(el('div','rooms-actions'), confirmYes, button('Vazgeç', () => confirmDialog.close(), true)));
  const setNotice = (text, error = false) => {
    notice.textContent = text;
    notice.dataset.error = String(error);
    if (error) onError?.(text);
  };
  function showConnection(text, failed = false) {
    connection.textContent = text;
    connection.dataset.error = String(failed);
  }
  function tellGuest() {
    const who = session.value;
    guestLine.textContent = who ? 'Oyuncu: ' + who.name : '';
    guestForm.hidden = Boolean(who);
    createPanel.hidden = !who;
    guestLine.hidden = !who;
  }
  const rowHead = append(el('div','rooms-columns rooms-cols-head'), ...['Oda', 'Kurucu', 'Mod', 'Harita', 'Oyuncular', 'Ping', ''].map(x=>el('span','',x)));
  append(browser, guestForm, guestLine, createPanel, append(el('div','rooms-tools'),search,filterMode,filterMap,refreshButton), rowHead, list, empty);
  append(panel, headingWrap, notice, browser, lobby, joinDialog, confirmDialog);
  root.append(panel);
  tellGuest();
  const confirm = (title, action) => {
    confirmTitle.textContent = title;
    leaveConfirmation = action;
    confirmDialog.showModal();
  };
  const renderRows = () => {
    const shown = filterRooms(roomRows, search.value, filterMode.value,filterMap.value);
    list.replaceChildren();
    empty.hidden = shown.length > 0;
    if (!shown.length) {
      if (latency !== null) empty.textContent = roomRows.length ? 'Aramana uygun oda yok.' : 'Şu an açık oda yok. İlk odayı sen oluştur.';
      return;
    }
    for (const entry of shown) {
      const full = countOf(entry) >= entry.limit;
      const action = button(entry.started ? 'Başladı' : full ? 'Dolu' : 'Katıl', () => void pickRoom(entry));
      action.disabled = entry.started || full;
      action.setAttribute('aria-label', `${entry.name}: ${action.textContent}`);
      const ping = el('span','',latency == null ? '—' : `${latency} ms`);
      ping.title = 'Oda listesi sunucusuna ölçülen gidiş-dönüş süresi; oda sahibine ölçüm değildir.';
      const row = append(el('div','rooms-columns rooms-row'),el('strong','', (entry.locked ? '🔒 ' : '') + entry.name),el('span','',ownerNameOf(entry)),el('span','',modes[entry.mode] || entry.mode),el('span','',maps[entry.map] || entry.map),el('span','',`${countOf(entry)}/${entry.limit}`),ping,action);
      list.append(row);
    }
  };
  let refreshAbort;
  async function refresh() {
    if (!active || (room && channelReady)) return;
    refreshAbort?.abort();
    const controller = new AbortController();
    refreshAbort = controller;
    try {
      const start = performance.now();
      const value = await session.request('/api/rooms',{signal:controller.signal});
      if (controller.signal.aborted || !active) return;
      if (!Array.isArray(value.rooms)) throw Error('Sunucu geçerli bir oda listesi göndermedi.');
      latency = Math.round(performance.now()-start);
      roomRows = value.rooms;
      showConnection('Oda sunucusu çevrim içi • ' + latency + ' ms');
    } catch (error) {
      if (controller.signal.aborted || !active) return;
      roomRows = [];
      latency = null;
      showConnection('Oda sunucusu bağlı değil',true);
      empty.textContent = !apiBase ? 'Bu adreste çok oyunculu sunucusu bulunamadı. Oyunu sunucu adresinden aç veya dağıtımda bir oda sunucusu tanımla.' : formatRoomError(error);
    }
    renderRows();
  }
  function refreshCatalog() {
    void session.request('/api/catalog').then(result => {
      if (!active || !room) return;
      catalog = result.cars || result.catalog || [];
      renderRoom();
    }).catch(()=>{});
  }
  async function perform(action, errorTarget) {
    if (busy || !active) return;
    busy = true;
    setNotice('');
    if (errorTarget) errorTarget.textContent = '';
    try { await action(); } catch (error) {
      if (error.status === 401) tellGuest();
      if (errorTarget) errorTarget.textContent = formatRoomError(error);
      else setNotice(formatRoomError(error),true);
    } finally { busy = false; }
  }
  guestForm.addEventListener('submit', event => {
    event.preventDefault();
    void perform(async () => {
      const who = await session.enter(guestName.value);
      tellGuest();
      onGuest?.(who);
      pushEvent('guest',{id:who.id,name:who.name});
      setNotice('Merhaba, ' + who.name + '!');
    });
  });
  for (const node of [search,filterMode,filterMap]) node.addEventListener('input',renderRows);
  createForm.addEventListener('submit',event=>{
    event.preventDefault();
    void perform(async()=>{
      const response = await request('/api/rooms', {name:roomName.value.trim(),mode:roomMode.value,map:roomMap.value,limit:Number(roomLimit.value),password:roomSecret.value});
      createForm.reset();
      createPanel.open = false;
      enterRoom(response.room);
    });
  });
  let selectedRoom = null;
  async function pickRoom(entry) {
    if (!session.value) {
      guestName.focus();
      setNotice('Bir odaya katılmak için önce oyuncu adını yaz.');
      return;
    }
    if (entry.locked) {
      selectedRoom = entry;
      joinTitle.textContent = entry.name + ' · Şifreli oda';
      joinError.textContent = '';
      joinSecret.value = '';
      joinDialog.showModal();
      return;
    }
    await perform(async () => { const response = await request(`/api/rooms/${entry.id}/join`,{password:''}); enterRoom(response.room); });
  }
  joinForm.addEventListener('submit',event=>{
    event.preventDefault();
    if (!selectedRoom) return;
    void perform(async()=>{
      const response = await request(`/api/rooms/${selectedRoom.id}/join`,{password:joinSecret.value});
      joinDialog.close();
      joinSecret.value = '';
      enterRoom(response.room);
    },joinError);
  });
  function enterRoom(next, reconnecting = false) {
    if (!next?.id) throw new Error('Sunucu geçerli bir oda göndermedi.');
    lastGame = null;
    version = -1;
    reconnectCount = 0;
    writeStore(lastRoomStorage,next.id);
    room = next;
    updateRoom(next, false);
    connect(reconnecting);
  }
  function resetRoom(message, error = false) {
    intentionalClose = true;
    socketAttempt++;
    channelReady = false;
    clearTimeout(retry);
    socket?.close();
    socket = null;
    const previous = room;
    room = null;
    lastGame = null;
    writeStore(lastRoomStorage,null);
    renderRoom();
    tellGuest();
    if (previous) {
      onLeave?.(previous,message);
      pushEvent('leave',{roomId:previous.id});
    }
    setNotice(message,error);
    if (visible) void refresh();
  }
  function updateRoom(next, launch = true) {
    if (!next || (room && room.id !== next.id)) return;
    if (next.version != null && next.version < version) return;
    if (next.version != null) version = next.version;
    room = next;
    renderRoom();
    onRoomUpdate?.(next);
    pushEvent('room',next);
    if (launch && next.started && lastGame !== next.id) {
      lastGame = next.id;
      onGameStart?.(next);
      pushEvent('game-start',next);
      refreshCatalog();
    }
  }
  async function roomCommand(action, body = {}) {
    if (!room) return;
    const id = room.id;
    const response = await request(`/api/rooms/${id}/${action}`,body);
    if (room?.id !== id) return;
    if (action === 'close' || action === 'leave') resetRoom(action === 'close' ? 'Oda kapatıldı.' : 'Odadan ayrıldın.');
    else if (response.room && !channelReady) updateRoom(response.room);
  }
  let reconnectCount = 0;
  async function connect(reconnecting = false) {
    if (!active || !room || !session.value) return;
    const roomId = room.id;
    const attempt = ++socketAttempt;
    intentionalClose = false;
    channelReady = false;
    socket?.close();
    showConnection(reconnecting ? 'Odaya yeniden bağlanılıyor…' : 'Odaya bağlanılıyor…');
    renderRoom();
    function reconnect() {
      if (!active || intentionalClose || attempt !== socketAttempt || room?.id !== roomId) return;
      channelReady = false;
      showConnection('Bağlantı koptu. Yeniden bağlanılıyor…',true);
      renderRoom();
      clearTimeout(retry);
      const delay = Math.min(12000, 600 * 2 ** Math.min(5,reconnectCount++));
      retry = setTimeout(()=>void connect(true), delay);
    }
    try {
      const {ticket} = await request(`/api/rooms/${roomId}/ticket`,{});
      if (!active || attempt !== socketAttempt || room?.id !== roomId) return;
      const url = endpoint(apiBase,`/ws/${roomId}`);
      url.protocol = url.protocol === 'https:' ? 'wss:' : 'ws:';
      url.searchParams.set('ticket',ticket);
      const ws = new WebSocket(url);
      socket = ws;
      ws.addEventListener('open',()=>{
        if (attempt !== socketAttempt || !active) return;
        channelReady = true;
        reconnectCount = 0;
        showConnection('Odaya bağlı');
        renderRoom();
      });
      ws.addEventListener('message',event=>{
        if (attempt !== socketAttempt || !active) return;
        let data;
        try { data = JSON.parse(event.data); } catch { return; }
        if (data.type === 'room') updateRoom(data.room);
        else if (data.type === 'pose') {
          if (data.user_id === session.value?.id) return;
          onPose?.(data); pushEvent('pose', data);
        } else if (data.type === 'closed') {
          const notes = {kicked:'Oda sahibi seni odadan çıkardı.', left:'Odadan ayrıldın.', replaced:'Oda başka bir sekmede açıldı.'};
          resetRoom(notes[data.reason] || 'Oda kapatıldı.', data.reason !== 'left');
        }
        else if (data.type === 'error') setNotice(formatRoomError(new Error(data.error)),true);
        else if (data.type !== 'pong') { onGameEvent?.(data); pushEvent('game-event',data); }
      });
      ws.addEventListener('close',event=>{
        if ([4001,4003,4004,4401,4403].includes(event.code) && attempt === socketAttempt) {
          resetRoom('Bu odaya artık bağlı değilsin.',true);
        } else reconnect();
      });
    } catch (error) {
      if (attempt !== socketAttempt) return;
      if ([401,403,404].includes(error.status)) resetRoom(formatRoomError(error),true);
      else reconnect();
    }
  }
  function renderRoom() {
    browser.hidden = Boolean(room);
    lobby.hidden = !room;
    lobby.replaceChildren();
    if (!room) return;
    const owner = ownerOf(room) === session.value?.id;
    const summary = el('p','rooms-summary',`${modes[room.mode] || room.mode} · ${maps[room.map] || room.map} · ${countOf(room)}/${room.limit} oyuncu`);
    lobby.append(el('h3','',room.name),summary);
    const players = el('ul','rooms-members');
    for (const member of membersOf(room)) {
      const who = idOf(member) === ownerOf(room) ? ' · Kurucu' : '';
      const status = member.connected === false ? ' · Bağlantısı kesildi' : '';
      const li = append(el('li'),el('span','',(member.username || member.name || 'Oyuncu') + who + status));
      if (owner && idOf(member) !== session.value?.id) li.append(button('At',()=>confirm('Bu oyuncuyu odadan at?',()=>roomCommand('kick',{user_id:idOf(member)})),true));
      players.append(li);
    }
    lobby.append(players);
    const actions = el('div','rooms-actions');
    actions.append(button('Odadan Ayrıl',()=>confirm('Odadan ayrılmak istiyor musun?',()=>roomCommand('leave')),true));
    if (owner) {
      const limit = input('number','8',{min:String(Math.max(2,countOf(room))),max:'8',value:String(room.limit),required:true});
      const form = append(el('form','rooms-form'),field('Oyuncu sınırı',limit),submitButton('Sınırı değiştir'));
      form.addEventListener('submit',ev=>{ ev.preventDefault(); void perform(()=>roomCommand('limit',{limit:Number(limit.value)})); });
      actions.append(button('Odayı Kapat',()=>confirm('Oda tüm oyuncular için kapatılsın mı?',()=>roomCommand('close')),true));
      if (!room.started) actions.append(button('Oyunu Başlat',()=>void perform(()=>roomCommand('start'))));
      lobby.append(form);
    }
    lobby.append(actions);
    if (room.started) {
      const state = room.state || {};
      const owned = new Set((state.cars || []).map(car => typeof car === 'object' ? car.id : car));
      lobby.append(el('p','rooms-summary','Oyun başladı · Ortak kasa: ' + eur(state.money || 0)));
      if (catalog.length) {
        const stock = el('ul','rooms-members');
        for (const car of catalog) {
          const has = owned.has(car.id);
          stock.append(append(el('li'),el('span','',car.name + ' · ' + eur(has ? car.resale : car.price)),
            append(el('div','rooms-actions'),button('İncele',()=>send({type:'inspect',car_id:car.id}),true),
              button(has ? 'Sat' : 'Al', () => confirm(`${car.name}: ${has ? 'Satılsın mı?' : 'Satın alınsın mı?'}`,()=>send({type:has ? 'sell':'buy',car_id:car.id}))))));
        }
        lobby.append(stock);
      }
    }
  }
  function send(data) {
    if (!socket || socket.readyState !== WebSocket.OPEN) {
      if (data.type !== 'pose' && data.type !== 'vehicle_pose') setNotice('Oda bağlantısı kuruluyor. Tekrar dene.',true);
      return false;
    }
    socket.send(JSON.stringify(data));
    return true;
  }
  function show() {
    if (!active) return;
    visible = true;
    root.hidden = false;
    tellGuest();
    if (!room) void refresh();
    if (!timer) timer = setInterval(()=>{ if (visible && !room) void refresh(); },6500);
  }
  async function restore() {
    const id = readStore(lastRoomStorage,null);
    if (!id || !session.value || room) return;
    try {
      const response = await request(`/api/rooms/${encodeURIComponent(id)}`);
      if (active && !room) enterRoom(response.room,true);
    } catch (error) {
      if ([401,403,404].includes(error.status)) writeStore(lastRoomStorage,null);
      if (error.status === 401) tellGuest();
    }
  }
  const styles = el('style');
  styles.textContent = `
    .rooms-panel [hidden]{display:none!important}.rooms-panel{color:#f7f4f3; max-width:100%; min-width:0}
    .rooms-heading,.rooms-tools,.rooms-actions{display:flex; align-items:center; gap:.65rem; flex-wrap:wrap}
    .rooms-heading h2{margin:.25rem auto .25rem 0}
    .rooms-connection,.rooms-summary,.rooms-guest-name,.rooms-empty{color:#c2b8b9;font-size:.94rem}
    .rooms-panel [data-error=true]{color:#ff9097}
    .rooms-notice{margin:.45rem 0;color:#e9d2d3}.rooms-notice:empty{display:none}
    .rooms-form{display:flex;align-items:end;gap:.55rem;flex-wrap:wrap;margin:.65rem 0}
    .rooms-field{display:grid;gap:.25rem;min-width:6rem}.rooms-field span{font-size:.83rem;color:#d5cacc}
    .rooms-input{background:#171416;color:#f7f4f3;border:1px solid #645055;border-radius:.35rem;padding:.55rem;max-width:100%;min-width:0}
    .rooms-button{cursor:pointer;background:#af2339;color:white;border:1px solid #d44858;border-radius:.35rem;padding:.55rem .8rem;font:inherit;line-height:1.1;transition:background .16s}
    .rooms-button:focus-visible,.rooms-input:focus-visible{outline:2px solid white;outline-offset:2px}
    .rooms-button:not(:disabled):hover{background:#c12b42}.rooms-button:disabled{opacity:.55;cursor:default}
    .rooms-alt{background:#272125;border-color:#645055}.rooms-alt:not(:disabled):hover{background:#4a3037}
    .rooms-tools{margin:.8rem 0}.rooms-tools>input{flex:1 1 13rem}
    .rooms-create{background:#1a1518;border:1px solid #493640;border-radius:.4rem;padding:.6rem .75rem}
    .rooms-create summary{cursor:pointer;letter-spacing:.035em}
    .rooms-columns{display:grid;grid-template-columns:minmax(9ch,1.35fr) minmax(8ch,.9fr) minmax(8ch,.8fr) minmax(9ch,1fr) minmax(5ch,.6fr) minmax(5ch,.65fr) auto;gap:.55rem;align-items:center;padding:.55rem}
    .rooms-columns span,.rooms-columns strong{overflow-wrap:anywhere}.rooms-cols-head{font-size:.8rem;color:#bcb2b4}
    .rooms-row{border-top:1px solid #493940;background:#1b1619}
    .rooms-members{list-style:none;padding:0}.rooms-members li{display:flex;gap:.75rem;align-items:center;justify-content:space-between;border-bottom:1px solid #513c46;padding:.5rem}
    .rooms-dialog{border:1px solid #68404d;border-radius:.5rem;background:#20191d;color:#fff;width:min(90vw,24rem);padding:1rem}
    .rooms-dialog::backdrop{background:#08070ccc}.rooms-dialog form{display:grid}
    @media(max-width:630px){.rooms-cols-head{display:none}.rooms-row{display:flex;flex-wrap:wrap}.rooms-row strong{width:100%}.rooms-row span{font-size:.86rem}.rooms-row button{margin-left:auto}.rooms-tools select{flex:1 1 7em}}
  `;
  panel.prepend(styles);
  renderRoom();
  void restore();
  return {
    refresh, show, hide() { visible = false; root.hidden = true; }, renderRoom, session,
    get room() { return room; },
    sendGame(event) { return send(event); },
    sendPose(pose) { return send({...pose,type:'pose'}); },
    sendVehicle(vehicle) { return send({...vehicle,type:vehicle.type || 'vehicle_pose'}); },
    enterVehicle(carId) { return send({type:'vehicle_enter',car_id:carId}); },
    exitVehicle(carId) { return send({type:'vehicle_exit',car_id:carId}); },
    buy(carId) { return send({type:'buy',car_id:carId}); },
    sell(carId) { return send({type:'sell',car_id:carId}); },
    inspect(carId) { return send({type:'inspect',car_id:carId}); },
    destroy() {
      active = false;
      intentionalClose = true;
      clearInterval(timer);
      clearTimeout(retry);
      refreshAbort?.abort();
      socket?.close();
      panel.remove();
    }
  };
}
