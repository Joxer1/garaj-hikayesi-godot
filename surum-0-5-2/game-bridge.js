(() => {
  const enabled = window.parent !== window && new URLSearchParams(location.search).get('menu') === '1';
  const commands = [];
  window.garajManaged = enabled;
  window.garajDrain = () => JSON.stringify(commands.splice(0,32));
  window.garajSend = obj => {
    if (enabled) window.parent.postMessage({channel:'garaj-game',...obj},location.origin);
  };
  if (!enabled) return;
  addEventListener('message',e=>{
    if(e.source!==window.parent || e.origin!==location.origin || e.data?.channel!=='garaj-shell')return;
    if (typeof e.data.type==='string' && commands.length<160) commands.push(e.data);
  });
})();
