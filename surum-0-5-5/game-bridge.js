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
  // Read browser-native relative movement only while Godot's actual canvas owns pointer lock.
  // Do not combine it with emulated Godot mouse events or absolute screen coordinates.
  let lock=null, lockAt=0, packets=[];
  const capture=()=>{
    const current=document.pointerLockElement?.tagName==='CANVAS' && !document.hidden;
    if(lock===current)return;
    lock=current;lockAt=performance.now();packets=[];
    pendingCapture={type:'look-capture',locked:current};
  };
  const release=()=>{lock=false;packets=[];pendingCapture={type:'look-capture',locked:false};};
  document.addEventListener('pointerlockchange',capture);
  document.addEventListener('pointerlockerror',release);
  document.addEventListener('visibilitychange',()=>{if(document.hidden)release();else capture();});
  addEventListener('blur',release);
  addEventListener('focus',capture);
  window.garajClearLook=()=>{packets=[];lockAt=performance.now();};
  window.garajTakeMouse=()=>packets.length?JSON.stringify(packets.splice(0,packets.length)):null;
  document.addEventListener('mousemove',e=>{
    if(!lock||document.pointerLockElement?.tagName!=='CANVAS'||document.hidden||performance.now()-lockAt<80)return;
    const x=e.movementX,y=e.movementY;
    if(!Number.isFinite(x)||!Number.isFinite(y)||(!x&&!y))return;
    if(packets.length>=18)packets.shift();
    packets.push([x,y]);
  },{capture:true,passive:true});
  addEventListener('message',e=>{
    if(e.source!==window.parent || e.origin!==location.origin || e.data?.channel!=='garaj-shell')return;
    if (typeof e.data.type==='string' && commands.length<160) commands.push(e.data);
  });
})();
