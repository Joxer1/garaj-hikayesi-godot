/** Small shared Web Audio mixer: events use same-origin samples; no external playback services. */
const CUES = {
  click: ['UI/button', .62],
  hover: ['UI/detent', .16, 180, 0],
  tab: ['Settings/dial', .52],
  dropdown: ['Settings/dial', .42],
  select: ['UI/button', .49],
  'toggle-on': ['Settings/dial', .53, 95, 1, 1.025],
  'toggle-off': ['Settings/dial', .53, 95, 1, .97],
  slider: ['UI/detent', .28, 120, 0],
  back: ['Menu/latch', .52],
  open: ['Menu/handle', .55],
  close: ['Menu/latch', .54],
  save: ['UI/confirm', .70, 160, 2],
  confirm: ['UI/confirm', .70, 160, 2],
  apply: ['UI/confirm', .70, 160, 2],
  error: ['UI/blocked', .73, 240, 3],
  warning: ['UI/blocked', .56, 240, 2],
  'room-create': ['Multiplayer/check-in', .68, 250, 3],
  'room-join': ['Multiplayer/check-in', .72, 250, 3],
  'player-in': ['Multiplayer/check-in', .46, 280, 2],
  'player-out': ['Menu/latch', .45, 280, 2, .91],
};
const settings = { master: 100, menu: 78, ui: 70, game: 100, engine: 80, mechanics: 78, ambience: 75, music: 70, npc: 78 };
const channels = Object.keys(settings);
const buffers = new Map();
const history = new Map();
const roots = new WeakMap();
let audio, gains = {}, mode = 'menu', voice, queueId = 0, warmed = false, resumePending;

function build() {
  if (audio) return true;
  const AudioContext = window.AudioContext || window.webkitAudioContext;
  if (!AudioContext) return false;
  try { audio = new AudioContext(); } catch { return false; }
  for (const channel of channels) gains[channel] = audio.createGain();
  gains.master.connect(audio.destination);
  for (const channel of channels.slice(1)) {
    const bus = ['engine', 'mechanics', 'ambience', 'music', 'npc'].includes(channel) ? gains.game : gains.master;
    gains[channel].connect(bus);
  }
  updateGains(true);
  return true;
}

function load(path) {
  if (!buffers.has(path)) {
    const url = new URL('./audio/' + path + '.wav', import.meta.url);
    buffers.set(path, fetch(url).then(response => {
      if (!response.ok) throw new Error('Audio file unavailable');
      return response.arrayBuffer();
    }).then(data => audio.decodeAudioData(data)).catch(() => null));
  }
  return buffers.get(path);
}

function unlocked() {
  if (!build()) return false;
  if (audio.state === 'suspended' || audio.state === 'interrupted') {
    if (!resumePending) resumePending = audio.resume().catch(() => {}).finally(() => { resumePending = null; });
  }
  if (!warmed) {
    warmed = true;
    // Short cue bank only; no vehicle, ambient or music audio is eagerly decoded.
    for (const [path] of Object.values(CUES)) void load(path);
  }
  return true;
}

export function initAudio() {
  wireMenuAudio(document);
}
function updateGains(initial = false) {
  if (!audio) return;
  for (const channel of channels) {
    const value = (settings[channel] / 100) ** 1.65;
    const g = gains[channel].gain;
    if (initial || !value) {
      g.cancelScheduledValues(audio.currentTime);
      g.setValueAtTime(value, audio.currentTime);
    } else g.setTargetAtTime(value, audio.currentTime, .022);
  }
}

export function setAudioVolumes(volume = {}) {
  for (const key of channels) {
    if (volume[key] == null || volume[key] === '') continue;
    const value = Number(volume[key]);
    if (Number.isFinite(value)) settings[key] = Math.max(0, Math.min(100, value));
  }
  updateGains();
}

function stopVoice() {
  if (!voice) return;
  const {source, envelope} = voice;
  voice = null;
  const now = audio.currentTime;
  envelope.gain.cancelScheduledValues(now);
  envelope.gain.setTargetAtTime(0, now, .006);
  try { source.stop(now + .018); } catch {}
}

export function setAudioMode(next) {
  if (!['menu', 'game', 'silent'].includes(next) || next === mode) return;
  mode = next;
  queueId++;
  stopVoice();
}

export async function playCue(name, options = {}) {
  const cue = CUES[name];
  const channel = options.channel || 'menu';
  if (!cue || mode === 'silent' || (channel === 'menu' && mode !== 'menu') ||
      !settings.master || !settings[channel] || !unlocked()) return false;
  const now = performance.now();
  const [path, level, cooldown = 95, priority = 1, baseRate = 1] = cue;
  if (now - (history.get(name) ?? -Infinity) < cooldown) return false;
  if (voice && priority < voice.priority && now < voice.retainUntil) return false;
  const serial = ++queueId;
  const buffer = await load(path);
  if (!buffer || serial !== queueId || !settings.master || !settings[channel]) return false;
  if (audio.state !== 'running') {
    // Don't await an autoplay-blocked resume indefinitely; do allow briefly for gesture resume.
    if (resumePending) await Promise.race([resumePending, new Promise(resolve => setTimeout(resolve, 125))]);
    if (audio.state !== 'running' || serial !== queueId || !settings.master || !settings[channel]) return false;
  }
  history.set(name, now);
  stopVoice();
  const source = audio.createBufferSource(), envelope = audio.createGain();
  source.buffer = buffer;
  source.playbackRate.value = baseRate * (0.979 + Math.random() * .042);
  source.connect(envelope);
  envelope.connect(gains[channel]);
  const t = audio.currentTime + .020;
  const volume = level * (.966 + Math.random() * .068);
  const end = t + buffer.duration / source.playbackRate.value;
  envelope.gain.setValueAtTime(0, t);
  envelope.gain.linearRampToValueAtTime(volume, t + .004);
  envelope.gain.setValueAtTime(volume, Math.max(t + .004, end - .016));
  envelope.gain.linearRampToValueAtTime(0, end);
  voice = {source, envelope, priority, retainUntil: now + Math.max(70, Math.min(190, (end - t) * 1000))};
  source.onended = () => {
    source.disconnect(); envelope.disconnect();
    if (voice?.source === source) voice = null;
  };
  source.start(t);
  return true;
}

const selector = 'button, a[href], input[type="button"], input[type="submit"], input[type="checkbox"], input[type="radio"], select, summary, [role="button"], [role="tab"], [role="switch"], [data-sfx]';
const control = node => node?.closest?.(selector);
const available = node => node && !node.closest('[data-sfx="off"], [disabled], [aria-disabled="true"], [inert]');
function clickCue(button) {
  if (button.dataset.sfx) return button.dataset.sfx;
  if (button.matches('select,[type=checkbox],[type=radio],[role=switch]')) return null;
  if (button.matches('.settings-tab,[role=tab],[data-tab]')) return 'tab';
  if (button.matches('.back-button,[data-route=home],[data-back]')) return 'back';
  if (/^(Uygula|Kaydet)(\s|$)/i.test(button.textContent.trim())) return 'apply';
  if (button.matches('#profile-button,[data-route=new],[data-route=exit]')) return 'open';
  return 'click';
}

export function wireMenuAudio(root = document) {
  if (roots.has(root)) return roots.get(root);
  const abort = new AbortController();
  const options = {capture: true, signal: abort.signal};
  let sliderAt = -Infinity;
  const unlock = event => {
    if (event.isTrusted !== false && mode === 'menu') unlocked();
  };
  root.addEventListener('pointerdown', event => {
    const target = control(event.target);
    if (mode === 'menu') unlock(event);
    if (available(target) && target.matches('select')) void playCue('dropdown');
  }, options);
  root.addEventListener('keydown', event => {
    if (mode === 'menu') unlock(event);
    const target = control(event.target);
    if (available(target) && target.matches('select') &&
        (event.key === ' ' || event.key === 'Enter' || event.key === 'F4' || (event.altKey && event.key === 'ArrowDown'))) {
      void playCue('dropdown');
    }
    if (mode === 'menu' && event.key === 'Escape' && !event.repeat) void playCue('close');
  }, options);
  root.addEventListener('pointerover', event => {
    if (mode !== 'menu' || audio?.state !== 'running' || event.pointerType === 'touch') return;
    const target = control(event.target);
    if (available(target) && !target.contains(event.relatedTarget)) void playCue('hover');
  }, options);
  root.addEventListener('click', event => {
    const target = control(event.target);
    if (!available(target)) return;
    const cue = clickCue(target);
    if (cue) void playCue(cue);
  }, options);
  root.addEventListener('change', event => {
    const target = control(event.target);
    if (!available(target)) return;
    if (target.matches('[type=checkbox],[type=radio],[role=switch]')) void playCue(target.checked ? 'toggle-on' : 'toggle-off');
    else if (target.matches('select')) void playCue('select');
  }, options);
  root.addEventListener('input', event => {
    if (!event.target?.matches?.('input[type=range]') || event.target.closest('[data-sfx="off"]')) return;
    const now = performance.now();
    if (now - sliderAt < 115) return;
    sliderAt = now;
    // Wait until the live slider handler updates gains, especially when sliding the menu bus to 0.
    queueMicrotask(() => { void playCue('slider'); });
  }, options);
  root.addEventListener('close', event => {
    if (event.target?.matches?.('dialog:not([data-sfx="off"])')) void playCue('close');
  }, options);
  const cleanup = () => { abort.abort(); roots.delete(root); };
  roots.set(root, cleanup);
  return cleanup;
}
