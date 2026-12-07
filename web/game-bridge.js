(() => {
  const enabled = window.parent !== window && new URLSearchParams(location.search).get('menu') === '1';
  const commands = [];
  let pendingCapture=null;
  window.garajManaged = enabled;
  window.garajDrain = () => {
    const pending=commands.splice(0,32);
    if(pendingCapture){pending.unshift(pendingCapture);pendingCapture=null;}
    return JSON.stringify(pending);
  };
  window.garajSend = obj => {
    if (enabled) window.parent.postMessage({channel:'garaj-game',...obj},location.origin);
  };
  if (!enabled) return;
  // The actual browser lock may settle later than the click that requested it.
  let lock=null;
  const capture=()=>{
    const current=document.pointerLockElement?.tagName==='CANVAS' && !document.hidden;
    if(lock===current)return;
    lock=current;
    pendingCapture={type:'look-capture',locked:current};
  };
  const release=()=>{lock=false;pendingCapture={type:'look-capture',locked:false};};
  document.addEventListener('pointerlockchange',capture);
  document.addEventListener('pointerlockerror',release);
  document.addEventListener('visibilitychange',()=>{if(document.hidden)release();else capture();});
  addEventListener('blur',release);
  addEventListener('focus',capture);

  addEventListener('message',e=>{
    if(e.source!==window.parent || e.origin!==location.origin || e.data?.channel!=='garaj-shell')return;
    if (typeof e.data.type==='string' && commands.length<160) commands.push(e.data);
  });
})();
