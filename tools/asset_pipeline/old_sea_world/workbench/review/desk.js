'use strict';
const el = id => document.getElementById(id);
const data = JSON.parse(el('meta').textContent), recipe = data.recipe;
const canvas = el('clay'), gl = canvas.getContext('webgl2',{alpha:true, antialias:false});
const clamp = (x,a,b)=>Math.max(a,Math.min(b,x));
// Only the weights travel back to Blender. Geometry always comes from the exported rig.
const settings = {style:data.style, group:0, heat:false, split:false, spin:false, held:false,
  ortho:data.inspection.projection==='ORTHO',marks:false,cut:false,lines:false,silhouette:false,lamp:0,axis:0,mm:0};
const cameras=Object.fromEntries(Object.values(data.cameras).map(([label,yaw,pitch,z,span,roll])=>
    [label,[yaw,pitch,z*1000,span*1000,roll]]));
let yaw,pitch,center,span,roll=0,panX=0,panY=0;
let active, anchor, parts, changed=true, anchored=true, currentView='肖像', timeout, requested;
const edits = recipe.layers.map((layer,i)=>({
  id:'edit_'+String(i).padStart(3,'0'),label:layer.name,ends:['反向','正向'],limit:2
}));
const specs = data.channels.concat(edits);
const zero = Object.fromEntries(specs.map(c=>[c.id,0]));
const groups = [['常用',data.channels.slice(0,6)]];
for (const key of new Set(data.channels.map(c=>c.section))) {
  groups.push([key,data.channels.filter(c=>c.section===key)]);
}
if(edits.length)groups.push(['图层',edits]);
/*@mesh*/
// Use the same signed factors as the native shape key drivers, including local corrections.
function weights(state){
  const map={};
  for(const [name,terms] of Object.entries(data.factors)){
    map[name]=terms.reduce((a,[k,s])=>a*(s?Math.max(0,s*(state[k]||0)):(state[k]||0)),1);
  }
  return map;
}
let previous=0, moving=false,adjusting=false,settle;
function paint(t){
  requested=null;
  if(!parts)return;
  if(settings.spin){
    yaw+=Math.min(70,t-previous)*.018;
  }
  previous=t;
  const dirty=changed||anchored;
  if(changed){
    const values=weights(settings.held?zero:active);parts.forEach(p=>p.apply(values,1));changed=false;
  }
  if(anchored){
    const values=weights(anchor);parts.forEach(p=>p.apply(values,0));anchored=false;
  }
  if(dirty)parts.forEach(p=>p.compare());
  const quick=settings.spin||moving||adjusting;
  const ratio=quick?Math.min(1.1,devicePixelRatio):clamp(devicePixelRatio,1.45,2.);
  const w=2*Math.max(1,Math.round(canvas.clientWidth*ratio*.5)),h=Math.max(1,Math.round(canvas.clientHeight*ratio));
  renderViews(w,h,quick);
  el('angle').textContent=' · '+Math.round(((yaw%360)+540)%360-180)+'°  /  '+Math.round(pitch)+'°';
  if(settings.spin)request();
}
function request(){
  if(!requested)requested=requestAnimationFrame(paint);
}
function toast(msg){
  el('toast').textContent=msg;el('toast').hidden=false;
  clearTimeout(timeout);timeout=setTimeout(()=>{el('toast').hidden=true;},3400);
}
function btn(parent,label,click){
  const b=document.createElement('button');b.textContent=label;
  b.addEventListener('click',click);el(parent).append(b);return b;
}
function pressed(b,value){
  if(!b)return;
  b.classList.toggle('on',value);b.setAttribute('aria-pressed',String(value));
}
function selectView(label){
  currentView=label;[yaw,pitch,center,span,roll]=cameras[label];panX=panY=0;
  for(const b of el('views').children)pressed(b,b.textContent===label);
  settings.spin=false;pressed(el('spin'),false);request();
}
function selectStyle(style){
  settings.style=style;
  for(const b of el('styles').children)pressed(b,b.dataset.mode===style);
  request();
}
function drag(){
  const points=new Map();let pinch=0;
  const gap=()=>{const [a,b]=points.values();return Math.hypot(a.x-b.x,a.y-b.y);};
  canvas.addEventListener('contextmenu',e=>e.preventDefault());
  canvas.onpointerdown=e=>{
    canvas.setPointerCapture(e.pointerId);
    points.set(e.pointerId,{x:e.clientX,y:e.clientY});
    if(points.size===2)pinch=gap();
    settings.spin=false;pressed(el('spin'),false);
  };
  canvas.onpointermove=e=>{
    if(!points.has(e.pointerId))return;
    const {x,y}=points.get(e.pointerId),dx=e.clientX-x,dy=e.clientY-y;
    points.set(e.pointerId,{x:e.clientX,y:e.clientY});moving=true;
    if(points.size===2){
      const d=gap();if(d>3 && pinch>3)span=clamp(span*pinch/d,90,740);pinch=d;
    }else if(e.shiftKey||e.buttons===2){
      panX=clamp(panX-dx*span/canvas.clientHeight,-200,200);
      panY=clamp(panY+dy*span/canvas.clientHeight,-200,200);
    }else{
      yaw+=dx*.34;pitch=clamp(pitch-dy*.28,-89,89);
      for(const b of el('views').children)pressed(b,false);
    }
    request();
  };
  canvas.onpointerup=canvas.onpointercancel=canvas.onlostpointercapture=e=>{
    points.delete(e.pointerId);if(!points.size)moving=false;request();
  };
  canvas.addEventListener('wheel',e=>{
    e.preventDefault();span=clamp(span*Math.exp(e.deltaY*.0014),90,740);request();
  },{passive:false});
  canvas.ondblclick=()=>selectView(currentView);
  canvas.onkeydown=e=>{
    const k=e.key;if(!k.startsWith('Arrow'))return;
    e.preventDefault();yaw+=k==='ArrowLeft'?-4:k==='ArrowRight'?4:0;
    pitch=clamp(pitch+(k==='ArrowUp'?3:k==='ArrowDown'?-3:0),-89,89);request();
  };
}
function readState(study){
  const state={...zero,...study.controls};
  for(let i=0;i<edits.length;i++)state[edits[i].id]=study.layers?.[i]?.weight??0;
  for(const spec of specs){
    const v=state[spec.id];
    if(!Number.isFinite(v)||Math.abs(v)>(spec.limit||1))throw Error('控制值超出范围');
  }
  for(const key of Object.keys(state))if(!Object.hasOwn(zero,key))throw Error('未知控制 '+key);
  return state;
}
function writeState(){
  const study=structuredClone(recipe);
  for(const c of data.channels)study.controls[c.id]=active[c.id];
  edits.forEach((e,i)=>{study.layers[i].weight=active[e.id];});
  return study;
}
function activate(state){
  active={...state};
  refreshKnobs();
}
function refreshKnobs(){
  changed=true;
  for(const input of el('knobs').querySelectorAll('input')){
    const value=active[input.id],pos=50+50*value/Number(input.max);
    input.value=String(value);
    const start=Math.min(50,pos)+'%',end=Math.max(50,pos)+'%';
    input.style.setProperty('--fill','linear-gradient(to right,#455458 '+start+',#d8bd8c '+start+',#d8bd8c '+end+',#455458 '+end+')');
    const out=el('v-'+input.id);
    out.value=(value>0?'+':'')+value.toFixed(3);out.classList.toggle('idle',!value);
  }
  const count=Object.values(active).filter(v=>v!==0).length;
  el('count').textContent=count+' 项生效';
  request();
}
function category(index){
  settings.group=index;el('knobs').replaceChildren();
  [...el('groups').children].forEach((b,i)=>pressed(b,i===index));
  for(const c of groups[index][1]){
    const item=document.createElement('div');item.className='knob';
    item.innerHTML='<div class="row-head"><label></label><output></output></div><input type="range" step=".001"><div class="ends"><span></span><span></span></div>';
    const input=item.querySelector('input'),label=item.querySelector('label');
    input.id=c.id;input.max=c.limit||1;input.min=-input.max;label.htmlFor=input.id;label.textContent=c.label;
    item.querySelector('output').id='v-'+input.id;
    item.querySelectorAll('span').forEach((s,i)=>{s.textContent=c.ends[i];});
    input.oninput=()=>{
      adjusting=true;clearTimeout(settle);
      settle=setTimeout(()=>{adjusting=false;request();},110);
      active[c.id]=Number(input.value);refreshKnobs();
    };
    input.ondblclick=label.ondblclick=()=>{active[c.id]=0;refreshKnobs();};
    el('knobs').append(item);
  }
  el('note').textContent=groups[index][0]==='图层'?
    '图层来自当前 Blender 副本。改变权重可放大、反转或撤去局部修改。':
    '拖动微调，双击滑杆回零。保存的方案可在 Blender 工作台中继续编辑。';
  refreshKnobs();
}

function setup(){
  active=readState(recipe);anchor=initialA();
  el('name').textContent=recipe.name;
  for(const label of Object.keys(cameras))btn('views',label,()=>selectView(label));
  for(const b of el('styles').children)b.onclick=()=>selectStyle(b.dataset.mode);
  groups.forEach(([key],i)=>btn('groups',key,()=>category(i)));
  btn('samples','初始方案',()=>activate(readState(recipe)));
  for(const study of data.examples)btn('samples','组合试调',()=>{activate(readState(study));category(0);});
  if(edits.length)btn('samples','局部图层',()=>{
    activate({...active,...Object.fromEntries(edits.map(e=>[e.id,1]))});category(groups.length-1);
    if(data.focus){
      selectView('斜侧');yaw=data.focus[0];center=data.focus[1];selectStyle('eyes');
      for(const b of el('views').children)pressed(b,false);
    }
  });
  el('reset').onclick=()=>activate(zero);
  el('heatLimit').onchange=request;
  el('anchor').onclick=()=>{
    anchor={...active};anchored=true;el('a').textContent='A　已记住的造型';
    if(!settings.split)el('dual').click();toast('已记住 A，继续调整右侧的 B');request();
  };
  for(const [id,key] of [['spin','spin'],['dual','split'],['heat','heat']]){
    el(id).onclick=()=>{
      if(key==='split')clearOutline();
      if(key==='heat'&&!settings.heat&&settings.lines)el('lines').click();
      settings[key]=!settings[key];pressed(el(id),settings[key]);
      el('compare').classList.toggle('open',settings.split);
      el('heatkey').hidden=!settings.heat;request();
    };
  }
  function hold(value){settings.held=value;pressed(el('hold'),value);changed=true;request();}
  el('hold').onpointerdown=e=>{el('hold').setPointerCapture(e.pointerId);hold(true);};
  el('hold').onpointerup=el('hold').onlostpointercapture=el('hold').onpointercancel=()=>hold(false);
  el('hold').onkeydown=e=>{if(['Enter',' '].includes(e.key))hold(true);};
  el('hold').onkeyup=window.onblur=()=>{moving=false;hold(false);};
  el('download').onclick=()=>{
    const blob=new Blob([JSON.stringify(writeState(),null,2)+'\n'],{type:'application/json'});
    const file=document.createElement('a');file.href=URL.createObjectURL(blob);
    file.download='old-sea-'+new Date().toISOString().replace(/[:.]/g,'-')+'.json';
    file.click();setTimeout(()=>URL.revokeObjectURL(file.href),5000);
    toast('方案已生成，可用 Blender 工作台载入');
  };
  el('openFile').onclick=()=>el('file').click();
  el('file').onchange=async e=>{
    const file=e.target.files[0];if(!file)return;
    try{
      const d=JSON.parse(await file.text());
      for(const k of ['format','topology','basis','rules','profile']){
        if(recipe[k]!==d[k])throw Error('基准或控制定义不同，请在 Blender 中载入相应副本');
      }
      const signature=study=>JSON.stringify([study.locks,study.layers.map(({weight,...op})=>op)],
        (k,v)=>(v&&typeof v==='object'&&!Array.isArray(v))?
          Object.fromEntries(Object.entries(v).sort(([a],[b])=>a.localeCompare(b))):v);
      if(signature(d)!==signature(recipe) &&
         !(d.layers.length===0 && d.locks.length===0 && recipe.locks.length===0))throw Error('图层或保护区不同，请在 Blender 中重新导出交互页');
      activate(readState(d));toast('已载入 '+file.name);
    }catch(err){toast(err.message);}
    e.target.value='';
  };
  selectStyle(data.style);selectView(data.cameras[data.inspection.view][0]);category(0);drag();setupInspection();setupCardEditor();
  if(location.hash==='#measure'){
    if(innerWidth>=900)el('dual').click();
    el('marks').click();
  }else if(location.hash==='#sections'){
    selectView(data.cameras.side[0]);el('cut').click();el('silhouette').click();
  }else if(location.hash==='#lights'){
    selectTab('lighting');el('proofList').firstElementChild?.click();
  }else if(location.hash==='#pair'||location.hash==='#brush'){
    if(innerWidth>=900)el('dual').click();
    if(location.hash==='#brush'&&edits.length){category(groups.length-1);el('heat').click();}
  }
  new ResizeObserver(request).observe(canvas);
  canvas.addEventListener('webglcontextlost',()=>{
    el('load').hidden=false;el('load').textContent='图形设备已断开，请重新加载此页。';
  });
}
/*@inspection*/
async function start(){
  const bytes=await setupGL();
  parts=data.parts.map(p=>mesh(p,bytes));setup();el('load').hidden=true;
}
start().catch(error=>{el('load').textContent=error.message;console.error(error);});
