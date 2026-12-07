import {
 AmbientLight, Box3, Color, DirectionalLight, Group, HemisphereLight,
 PerspectiveCamera, Scene, SRGBColorSpace, Vector3, WebGLRenderer,
 ACESFilmicToneMapping,
} from 'three';
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js';

const turn=Math.PI*2;
function disposeModel(object){
 const geo=new Set(),mat=new Set(),tex=new Set();
 object.traverse(o=>{
   if(o.geometry)geo.add(o.geometry);
   for(const m of (Array.isArray(o.material)?o.material:[o.material])){
     if(!m||mat.has(m))continue;
     mat.add(m);
     for(const v of Object.values(m))if(v?.isTexture)tex.add(v);
   }
 });
 for(const t of tex)t.dispose();
 for(const m of mat)m.dispose();
 for(const g of geo)g.dispose();
}

export function mountAvatarSpinner(host,callbacks={}){
 let renderer;
 try {renderer=new WebGLRenderer({alpha:true,antialias:false,powerPreference:'default',precision:'mediump'});}
 catch{return null;}
 renderer.setClearColor(0,0);
 renderer.outputColorSpace=SRGBColorSpace;
 renderer.toneMapping=ACESFilmicToneMapping;
 renderer.toneMappingExposure=1.14;
 renderer.shadowMap.enabled=false;
 const scene=new Scene(), pedestal=new Group(), camera=new PerspectiveCamera(31,1,.04,25);
 scene.add(pedestal);
 scene.add(new HemisphereLight(0xf7dfdb,0x47546f,2.0));
 scene.add(new AmbientLight(0xffffff,0.64));
 for(const [color,intensity,x,y,z] of [[0xffe3d1,2.6,1.5,2.6,3],[0xb0d0ff,1.6,-2,1.3,0],[0xf2414b,1.30,1,1,-2]]){
   const light=new DirectionalLight(new Color(color),intensity);light.position.set(x,y,z);scene.add(light);
 }
 camera.position.set(0,1.05,3.72);camera.lookAt(0,.94,0);
 const loader=new GLTFLoader(), canvas=renderer.domElement;
 let model=null, modelUrl='', ready=false, serial=0, active=true, disposed=false;
 let angle=0, applied=-10, frame=0, previous=0, idleAfter=0, pointer=null, originX=0;
 let started=null, auto=true, fraction=1, averageFrame=16.7, perfCheck=0;
 canvas.setAttribute('aria-label','Karakteri çevirmek için sürükle veya ok tuşlarını kullan');
 canvas.setAttribute('role','img');canvas.tabIndex=0;
 host.append(canvas);
 function updateSize(){
  if(disposed)return;
  const area=host.getBoundingClientRect();
  if(!area.width||!area.height)return;
  const factor=Math.min(devicePixelRatio||1,1,560/Math.max(area.width,area.height))*fraction;
  renderer.setPixelRatio(factor);
  renderer.setSize(Math.round(area.width),Math.round(area.height),false);
  camera.aspect=area.width/area.height;
  camera.fov=camera.aspect<.8?37:31;
  camera.updateProjectionMatrix();applied=-10;
 }
 const observer=new ResizeObserver(updateSize);observer.observe(host);updateSize();
 function draw(now){
  if(disposed)return;
  frame=requestAnimationFrame(draw);
  if(!active||document.hidden||!ready){previous=0;return;}
  const frameMs=previous?Math.min(120,now-previous):16.7;previous=now;
  averageFrame=averageFrame*.92+frameMs*.08;
  if(now-perfCheck>900){
    perfCheck=now;
    const next=averageFrame>24?Math.max(.57,fraction-.16):averageFrame<14.2?Math.min(1,fraction+.08):fraction;
    if(next!==fraction){fraction=next;updateSize();}
  }
  if(pointer===null&&now>=idleAfter&&auto)angle=(angle+frameMs*.00064)%turn;
  if(applied===angle)return;
  pedestal.rotation.y=angle;applied=angle;
  renderer.render(scene,camera);
  canvas.dataset.yaw=Math.round(angle*180/Math.PI);
 }
 frame=requestAnimationFrame(draw);
 function start(e){
   if(pointer!==null||(e.pointerType==='mouse'&&e.button!==0))return;
   pointer=e.pointerId;originX=e.clientX;
   canvas.setPointerCapture(e.pointerId);canvas.classList.add('grabbing');
 }
 function move(e){
   if(pointer!==e.pointerId)return;
   if(e.pointerType==='mouse'&&e.buttons===0){stop(e);return;}
   angle=(angle+(e.clientX-originX)*.012)%turn;originX=e.clientX;
 }
 function stop(e){
   if(pointer!==e.pointerId)return;
   pointer=null;idleAfter=performance.now()+900;canvas.classList.remove('grabbing');
 }
 function key(e){
   const d=e.key==='ArrowLeft'?-1:e.key==='ArrowRight'?1:0;
   if(!d)return;
   e.preventDefault();angle=(angle+d*.27)%turn;idleAfter=performance.now()+1450;
 }
 canvas.addEventListener('pointerdown',start);canvas.addEventListener('pointermove',move);
 canvas.addEventListener('pointerup',stop);canvas.addEventListener('pointercancel',stop);canvas.addEventListener('lostpointercapture',stop);
 canvas.addEventListener('keydown',key);
 const blur=()=>{if(pointer!==null)stop({pointerId:pointer});};
 addEventListener('blur',blur);
 return {
  setAuto(value){auto=Boolean(value);idleAfter=performance.now()+200;},
  async select(url){
    if(disposed||url===modelUrl)return;
    modelUrl=url;const ticket=++serial;
    started?.abort();started=new AbortController();
    ready=false;callbacks.pending?.();
    angle=0;applied=-10;idleAfter=performance.now()+320;
    if(model){pedestal.remove(model);disposeModel(model);model=null;}
    renderer.clear();
    try{
     const resp=await fetch(url,{signal:started.signal});
     if(!resp.ok)throw Error('Model unavailable');
     const data=await resp.arrayBuffer();
     if(disposed||ticket!==serial)return;
     const loaded=await loader.parseAsync(data,new URL('.',url).href);
     if(disposed||ticket!==serial){disposeModel(loaded.scene);return;}
     model=loaded.scene;
     model.updateMatrixWorld(true);
     const bounds=new Box3().setFromObject(model),center=bounds.getCenter(new Vector3()), size=bounds.getSize(new Vector3());
     if(!Number.isFinite(size.y)||size.y<.02){disposeModel(model);model=null;throw Error('Empty model');}
     const scale=1.87/size.y;
     model.scale.multiplyScalar(scale);
     model.position.set(-center.x*scale,-bounds.min.y*scale,-center.z*scale);
     pedestal.add(model);ready=true;
     renderer.render(scene,camera);callbacks.ready?.();
    }catch(e){if(!disposed&&ticket===serial&&e.name!=='AbortError')callbacks.error?.();}
  },
  destroy(){
   if(disposed)return;
   disposed=true;active=false;serial++;
   started?.abort();observer.disconnect();cancelAnimationFrame(frame);removeEventListener('blur',blur);
   if(model)disposeModel(model);
   renderer.dispose();renderer.forceContextLoss();canvas.remove();
  }
 };
}
