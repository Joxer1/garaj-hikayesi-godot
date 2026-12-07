(() => {
  const enabled = window.parent !== window && new URLSearchParams(location.search).get('menu') === '1';
  const commands = [];
  let pendingCapture=null, parkAfterDrain=false, parked=false;
  // This isolated game frame has no menu animations. Keep the WebGL context,
  // but defer the engine's next browser frame while offline play is parked.
  const requestFrame=window.requestAnimationFrame.bind(window);
  const cancelFrame=window.cancelAnimationFrame.bind(window);
  const heldFrames=new Map(), aliases=new Map();
  let nextHeld=-1;
  function park(){
    if(parked)return;
    parked=true;
    window.requestAnimationFrame=callback=>{
      const id=nextHeld--;
      heldFrames.set(id,callback);
      return id;
    };
    window.cancelAnimationFrame=cancel;
  }
  function cancel(id){
    if(id>=0)return cancelFrame(id);
    if(heldFrames.delete(id))return;
    if(aliases.has(id)){cancelFrame(aliases.get(id));aliases.delete(id);}
  }
  function wake(){
    parkAfterDrain=false;
    if(!parked)return;
    parked=false;
    window.requestAnimationFrame=requestFrame;
    window.cancelAnimationFrame=cancel;
    for(const [id,callback] of heldFrames){
      aliases.set(id,requestFrame(time=>{aliases.delete(id);callback(time);}));
    }
    heldFrames.clear();
  }
  window.garajManaged = enabled;
  window.garajDrain = () => {
    const pending=commands.splice(0,32);
    if(pendingCapture){pending.unshift(pendingCapture);pendingCapture=null;}
    if(parkAfterDrain&&commands.length===0){parkAfterDrain=false;park();}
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
    if(e.data.type==='shell-wake'){wake();return;}
    if(e.data.type==='shell-park'){parkAfterDrain=true;return;}
    if (typeof e.data.type==='string' && commands.length<160) commands.push(e.data);
  });
})();
