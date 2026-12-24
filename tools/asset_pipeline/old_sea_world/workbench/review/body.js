"use strict";
const el=id=>document.getElementById(id),data=JSON.parse(el('meta').textContent);
const sceneData=data.current,rows=sceneData.frames,canvas=el('clay');
const native=!!data.native;
const gl=canvas.getContext('webgl2',{alpha:true,antialias:false});
const clamp=(v,a,b)=>Math.max(a,Math.min(b,v)),at=i=>rows[clamp(i-1,0,rows.length-1)];
const press=(id,v)=>el(id).setAttribute("aria-pressed",String(!!v));
const layers=study=>new Set(["skin","eye","ref",...study.shown]);
const visible=layers(sceneData),previous=data.other?layers(data.other):null;
const settings={split:!!data.other,style:data.style,lines:false,lamp:0,ortho:data.projection==="ORTHO",visible};
const aligned=!native||!data.other||JSON.stringify(sceneData.sampled)===JSON.stringify(data.other.sampled);
const companions=aligned&&!!data.other && ["pose","fps","frame","unit","axis","shown","level"].every(k=>
  JSON.stringify(data.other[k])===JSON.stringify(sceneData[k])) &&
  sceneData.study.reference===sceneData.comparison.reference;
const comparable=data.other && aligned && ["pose","frame","fps","unit","axis"].every(k=>data.other[k]===sceneData[k])
  && rows.length===data.other.frames.length;
let parts=[],sets,index=sceneData.frame,yaw,pitch,roll,center,span,panX,panY,key;
let marked=false,spin=false,running=false,drag=null,ready=false,requestId,last=0,clock=0,proof=false;
const fingerKeys=['Thumb','Index','Middle','Ring','Pinky'],joints=['Left','Right'];
const fmt=n=>Math.abs(n)<.05?'0.0':n.toFixed(1);
const vec=a=>[a[0],a[2],a[1]],css={Left:"#8ed8cf",Right:"#edc68b",rod:"#c1c9d5",bad:"#ff8d73"};
/*@mesh*/
function button(parent,caption,action){
  const b=document.createElement('button');b.textContent=caption;b.onclick=action;parent.append(b);return b;
}
function select(k){
  const [,a,b,,size,r]=data.cameras[k];key=k;
  yaw=a;pitch=b;center=data.centers[k];roll=r;panX=panY=0;span=size*1000;
  for(const b of el('views').children)b.setAttribute("aria-pressed",String(b.dataset.view===k));
  spin=false;press('spin',false);request();
}
function request(){if(ready&&!requestId&&!proof)requestId=requestAnimationFrame(draw);}
function draw(t){
  requestId=0;if(proof)return;
  const dt=Math.max(0,Math.min(140,t-(last||t)));last=t;
  if(running){
    clock+=dt*sceneData.fps/1000;
    if(clock>=1){phase(1+(index-1+Math.floor(clock))%rows.length,false);clock%=1;}
  }
  if(spin)yaw+=dt*.022;
  const quick=!!(drag||spin||running),dpr=quick?1:clamp(devicePixelRatio,1.45,2);
  const w=2*Math.max(1,Math.round(canvas.clientWidth*dpr*.5)),h=Math.max(1,Math.round(canvas.clientHeight*dpr));
  for(const p of parts)p.apply(0,1);
  renderViews(w,h,quick);
  if(spin||running)request();
}
function emitTable(target,pairs){
  const root=el(target);root.replaceChildren();
  for(const [title,value] of pairs){
    const name=document.createElement('dt'),v=document.createElement('dd');
    name.textContent=title;v.textContent=value;
    if(typeof value==="string"&&value.startsWith("-"))v.setAttribute('data-negative',"");
    root.append(name,v);
  }
}
function phase(n,redraw=true){
  index=clamp(n,1,rows.length);
  el('phase').value=index;
  const f=at(index);
  el('current').textContent=native?'第 '+f.frame+' 帧':String(index).padStart(2,'0')+' / '+rows.length;
  const clearance=[['左足',fmt(f.feet.Left.low[2])],['右足',fmt(f.feet.Right.low[2])]];
  if(native){
    for(const [k,v] of Object.entries(f.low))if(k!=='skin')clearance.push([data.labels[k],fmt(v)]);
  }else clearance.push(['杆尾中心',fmt(f.rod.base[2])],
    ['掌心',fmt(f.fingers.palm.gap)],['拇指至小指',fingerKeys.map(k=>fmt(f.fingers[k].gap)).join(' · ')]);
  emitTable('clearance',clearance);
  const marks=Object.entries(f.marks);
  if(marks.length){
    el('marks').hidden=false;
    emitTable("points",marks.map(([k,p])=>[k+' #'+sceneData.study.marks[k],p.map(fmt).join(' / ')]));
  }
  const flags=el("cross");flags.replaceChildren();
  for(const hit of f.crossings){
    const text=hit.parts.map(k=>data.labels[k]).join(" × ");
    const target=button(flags,text+'　'+hit.pairs+' 对'+(hit.visible?'':' · 含原隐藏层'),()=>{
      pause();center=vec(hit.at);span=hit.parts.includes("hand")?194:376;
      panX=panY=0;marked=true;press('markers',true);
      for(const k of hit.parts)visible.add(k==="hand"?"skin":k);
      updateLayers();request();
    });
    target.className=hit.visible?"warn":"hint";
    target.title="定位交面附近　"+hit.at.map(fmt).join(' / ')+' mm';
  }
  const down=Object.entries(f.low).filter(([,x])=>x<-.2).map(([k,v])=>
    data.labels[k]+' '+fmt(v)+(k==="skin"||sceneData.shown.includes(k)?"":"（原隐藏层）"));
  if(down.length){
    const p=document.createElement('p');p.className="warn";p.textContent='低于地面　'+down.join(' · ');flags.append(p);
  }
  if(!flags.children.length){
    const p=document.createElement('p');p.className="good";
    p.textContent=native?"本帧在列出的检查对象中未检出交面":"本帧未检出层间、裁片或右手交面";flags.append(p);
  }
  const occ=Object.entries(f.occlusion).map(([k,hits])=>k+"前有"+hits.map(k=>data.labels[k]).join('、'));
  const removed=Object.keys(sceneData.unmounted??{}).map(k=>data.labels[k]);
  el("occlusion").textContent=native?'检查层　'+sceneData.colliders.map(k=>data.labels[k]).join('、')+(removed.length?'　撤下　'+removed.join('、'):''):'原机位'+data.cameras[sceneData.view][0]+'　'+(occ.length?occ.join("，"):"标点前未见裁片遮挡");
  drawSeries();notes();if(redraw)request();
}
function issue(f){return f.crossings.length || Math.min(...Object.values(f.low))<-.2;}
function canvas2(id){
  const dst=el(id),c=dst.getContext("2d"),r=clamp(devicePixelRatio,1,2);
  dst.width=dst.clientWidth*r;dst.height=dst.clientHeight*r;c.scale(r,r);
  return [c,dst.clientWidth,dst.clientHeight];
}
function drawSeries(){
  const [g,w,h]=canvas2("series");
  const showRod=sceneData.shown.includes("rod");
  el("barLabel").hidden=!showRod;
  const series=joints.map(k=>[css[k],rows.map(f=>f.feet[k].low[2])]);
  if(showRod)series.push([css.rod,rows.map(f=>f.rod.base[2])]);
  const vals=series.flatMap(s=>s[1]),low=Math.min(-12,...vals),hi=Math.max(16,...vals);
  const x=i=>rows.length===1?w/2:i*(w-2)/(rows.length-1)+1,y=v=>h-9-(v-low)*(h-14)/(hi-low);
  g.strokeStyle='#3d5154';g.beginPath();g.moveTo(0,y(0));g.lineTo(w,y(0));g.stroke();
  rows.forEach((f,i)=>{
    if(!issue(f))return;
    const shown=f.crossings.some(hit=>hit.visible) ||
      Object.entries(f.low).some(([k,v])=>v<-.2&&(k==="skin"||sceneData.shown.includes(k)));
    g.fillStyle=shown?css.bad:"#788689";g.fillRect(x(i)-1,h-4,2,3);
  });
  for(const [color,values] of series){
    g.strokeStyle=color;g.lineWidth=1.4;g.beginPath();
    values.forEach((v,i)=>i?g.lineTo(x(i),y(v)):g.moveTo(x(i),y(v)));g.stroke();
    g.fillStyle=color;g.beginPath();g.arc(x(index-1),y(values[index-1]),3,0,Math.PI*2);g.fill();
  }
  g.strokeStyle="#ecf0e7";g.beginPath();g.moveTo(x(index-1),0);g.lineTo(x(index-1),h);g.stroke();
}
function notes(){
  if(proof)return;
  const ab=el("notes");ab.replaceChildren();
  if(settings.split){
    const p=document.createElement('span');
    p.textContent='A　'+data.other.subject+' · '+data.other.frames[(comparable?index:data.other.frame)-1].frame;
    ab.append(p);
  }
  const p=document.createElement('span');p.textContent=(settings.split?'B　':'')+sceneData.subject+' · '+at(index).frame;
  ab.append(p);
}
function drawGuide({rot,w,h,vw,viewSpan}){
  const [g,cw]=canvas2("guide"),ratio=cw/w;
  const cam=span*55/24;
  if(settings.split)overlay(data.other.frames[(comparable?index:data.other.frame)-1],previous,0);
  overlay(at(index),visible,w-vw);
  function overlay(f,shown,left){
  function project(v){
    const [x,y,z]=vec(v).map((v,i)=>v-center[i]);
    const depth=rot[2]*x+rot[5]*y+rot[8]*z;
    const k=(settings.ortho?1:cam/Math.max(cam-depth,1))*h/viewSpan;
    return [(left+vw/2+(rot[0]*x+rot[3]*y+rot[6]*z-panX)*k)*ratio,
            (h/2-(rot[1]*x+rot[4]*y+rot[7]*z-panY)*k)*ratio];
  }
  function dot(p,color,r=3){
    const [x,y]=project(p);
    g.fillStyle=color;g.beginPath();g.arc(x,y,r,0,Math.PI*2);g.fill();
  }
  g.save();g.beginPath();g.rect(left*ratio,0,vw*ratio,h*ratio);g.clip();
  if(shown.has('guide')){
    g.lineWidth=1;g.strokeStyle='rgba(142,216,207,.28)';g.beginPath();
    for(let i=-4;i<=4;i++){
      const t=i*150;
      for(const [a,b] of [[[-600,t,0],[600,t,0]],[[t,-600,0],[t,600,0]]]){
        g.moveTo(...project(a));g.lineTo(...project(b));
      }
    }
    g.stroke();
  }
  if(marked){
    for(const s of joints)dot(f.feet[s].low,css[s],4);
    if(shown.has("rod"))for(const v of Object.values(f.fingers))if(Math.abs(v.gap)<2)dot(v.point,css.Right,3);
    for(const hit of f.crossings)if(hit.parts.every(k=>k==="hand"||shown.has(k))){
      dot(hit.at,css.bad,5);dot(hit.at,"#331c1e",2);
    }
    for(const [k,where] of Object.entries(f.marks)){
      dot(where,'#9affed',3);const [x,y]=project(where);g.font="12px sans-serif";g.fillText(k,x+7,y-4);
    }
  }
  g.restore();
  }
}


function drawSlice(){
  if(!sceneData.sections.length)return;
  const s=sceneData.sections[el('plane').selectedIndex],lines=s.segments;
  const [ctx,w,h]=canvas2("section");
  if(!lines.length){ctx.fillStyle="#dcdede";ctx.fillText("剖面没有相交",12,35);return}
  const axes=[0,1,2].filter(i=>"XYZ"[i]!==s.axis);
  const pts=lines.flat(),coords=axes.map(i=>pts.map(v=>v[i]));
  const mid=coords.map(t=>(Math.min(...t)+Math.max(...t))/2);
  const ratio=Math.min(...coords.map((t,i)=>((i?h:w)-12)/Math.max(.01,Math.max(...t)-Math.min(...t))));
  const xy=p=>[w/2+(p[axes[0]]-mid[0])*ratio,h/2-(p[axes[1]]-mid[1])*ratio];
  ctx.strokeStyle=css.Left;ctx.lineWidth=1.3;ctx.beginPath();
  for(const [a,b] of lines){ctx.moveTo(...xy(a));ctx.lineTo(...xy(b))}
  ctx.stroke();
}
function updateLayers(){
  for(const b of el("parts").children)b.setAttribute("aria-pressed",String(visible.has(b.dataset.group)));
}
function pause(){running=false;clock=0;el("play").textContent="播放";request();}
function step(d){pause();phase((index-1+d+rows.length)%rows.length+1);}
function setupPlates(){
  const groups=new Map();
  for(const p of data.plates){
    const title=data.cameras[p.view][0]+' · '+data.lights[p.light]+' · '+p.angle+'°';
    if(!groups.has(title))groups.set(title,[]);
    groups.get(title).push(p);
  }
  if(!groups.size)return;
  el("proof").hidden=false;
  const menu=el('plate');
  for(const title of groups.keys())menu.add(new Option(title,title));
  menu.onchange=()=>{
    el('stills').replaceChildren();el('notes').replaceChildren();
    for(const p of groups.get(menu.value)){
      const img=document.createElement("img");img.src="data:image/png;base64,"+p.image;
      const entry=p.slot==="A"?data.other:sceneData;
      img.alt=p.slot+'　'+entry.subject+' · 第 '+(entry.source_frame??entry.frame)+' 帧';
      el('stills').append(img);
      const name=document.createElement("span");name.textContent=img.alt;el('notes').append(name);
    }
  };
  const shift=n=>{menu.selectedIndex=(menu.selectedIndex+groups.size+n)%groups.size;menu.onchange()};
  el('previous').onclick=()=>shift(-1);el('next').onclick=()=>shift(1);
  el("proof").onclick=()=>switchMode(true);el("model").onclick=()=>switchMode(false);
}
function switchMode(value){
  pause();proof=value;press("model",!value);press("proof",value);
  for(const k of ["clay","guide","views","transport"])el(k).hidden=value;
  for(const k of ["stills","platebar"])el(k).hidden=!value;
  for(const k of ["split","spin","reset","ink","clayMode","markers","jump","lowest"])el(k).disabled=value;
  for(const b of el("parts").children)b.disabled=value;
  if(value){
    phase(sceneData.frame,false);el("plate").onchange();
    for(const b of el("cross").children)b.disabled=true;
  }else{el("jump").disabled=!rows.some(issue);phase(index);request()}
}
function setup(){
  el('paper').hidden=!data.hasPaper;
  el("name").textContent=sceneData.subject;
  el("pose").textContent=({grasp:"右臂握杆",probe:"抬臂与跨步",rest:"原始姿态"})[sceneData.pose]||sceneData.pose;
  el("fps").textContent=sceneData.fps+" fps";
  const changes=data.other?[
    ["level","细分级别"],["shown","可见部件"],["pose","动作"],["fps","时基"],
    ["unit","单位"],["axis","坐标轴"]
  ].filter(([key])=>JSON.stringify(data.other[key])!==JSON.stringify(sceneData[key])).map(([,label])=>label):[];
  if(data.other && sceneData.study.reference!==sceneData.comparison.reference)changes.push("参照");
  if(data.other && !comparable)changes.push("帧条件");
  el("status").textContent=!data.other?"来自 Blender 逐帧网格 · 预览光":
    (comparable?"同机位 · 同帧":"仅供浏览 · A 停在原帧")+
    (changes.length?" · "+changes.join("、")+"不同":"")+" · 读数来自 B";
  if(!companions&&data.other)el("status").className="warn";
  el("origin").textContent="X 指向试件左侧，Y 向前，Z 向上。指距在 ±2 mm 内标金点，交面标红点。隐藏层仍计入，低于地面 0.2 mm 以上着色。标记只定位，不作合格判定。页面取样用于浏览。"+data.notice;
  if(sceneData.sections.length){
    el('slices').hidden=false;
    for(const s of sceneData.sections)el('plane').add(new Option(s.axis+' = '+s.mm+' mm'));
    el('plane').onchange=drawSlice;
  }
  if(native){
    document.querySelector("header small").textContent="全身检视　/　分层编辑";
    el("status").previousElementSibling.textContent=sceneData.skin+'　/　'+(sceneData.level==='plain'?'同级细分':'M'+sceneData.level);
    el("clearance").previousElementSibling.querySelector("h2").textContent="最低位置";
    el("clearance").nextElementSibling.textContent="足点按静止网格下部两侧选取。读数为当前实际工作面。";
    el("origin").textContent="视口层网格。点击交面可定位。自交排除共享顶点的三角形，附件不参与检出。红点仅供定位。"+data.notice;
    if(!rows.every((r,i)=>!i||r.frame===rows[i-1].frame+1))el("fps").textContent="抽帧浏览";
  }
  const definitions=native?{height:"全高",width:"横向跨度",depth:"前后跨度"}:{height:"全高",shoulders:"肩关节间距",hips:"髋关节间距",upper_arm:"上臂",forearm:"前臂",thigh:"大腿",shin:"小腿"};
  emitTable('dims',Object.entries(definitions).map(([k,title])=>[title,(data.other?fmt(data.other.static.mm[k])+' → ':'')+fmt(sceneData.static.mm[k])]));
  const ref=sceneData.static.reference;
  if(ref)el("reference").textContent=ref.source.asset+" · "+ref.bounds_mm.map(fmt).join(" × ");
  for(const [k,v] of Object.entries(data.cameras)){
    if((k==="detail"||k==="pair")&&!ref)continue;
    if(k==="plan")continue;
    button(el("views"),v[0],()=>select(k)).dataset.view=k;
  }
  const buttons=native?[...new Set([...sceneData.available,...(data.other?.available||[]),"guide"])]:["rod","cape","sleeve","skirt","guide",...(ref?["ref"]:[])];
  for(const k of buttons){
    button(el('parts'),data.labels[k]||'参照',()=>{
      const enable=!visible.has(k);
      for(const set of [visible,previous])if(set)enable?set.add(k):set.delete(k);
      updateLayers();request();
    }).dataset.group=k;
  }
  updateLayers();
  for(const [id,handler] of Object.entries({
    reset:()=>{
      const restore=(set,study)=>{set.clear();for(const k of layers(study))set.add(k)};
      restore(visible,sceneData);if(previous)restore(previous,data.other);updateLayers();
      select(sceneData.view);pause();phase(sceneData.frame)
    },
    split:()=>{settings.split=!settings.split;press("split",settings.split);notes()},
    ink:()=>{settings.lines=!settings.lines;press("ink",settings.lines)},
    spin:()=>{spin=!spin;last=0;press("spin",spin)},
    clayMode:()=>{settings.style=settings.style==="clay"?"full":"clay";press("clayMode",settings.style==="clay")},
    markers:()=>{marked=!marked;press('markers',marked)},
    play:()=>{if(running)pause();else{running=true;last=0;el('play').textContent="暂停"}},
    prev:()=>step(-1),forward:()=>step(1),
    jump:()=>{pause();for(let i=1;i<=rows.length;i++){const n=(index+i-1)%rows.length+1;if(issue(at(n))){phase(n);break}}}
  }))el(id).onclick=()=>{handler();request()};
  if(rows.length>1){
    let low=null;
    for(const row of rows)for(const side of joints){
      const point=row.feet[side].low;
      if(!low||point[2]<low.point[2])low={point,side,frame:row.frame};
    }
    const locate=el("lowest");
    locate.hidden=false;
    locate.title="第 "+low.frame+" 帧 · "+(low.side==="Left"?"左":"右")+"足 "+fmt(low.point[2])+" mm";
    locate.onclick=()=>{
      pause();select("sole");phase(rows.findIndex(r=>r.frame===low.frame)+1);
      center=vec(low.point);span=540;
      marked=true;press("markers",true);request();
    };
  }
  el('split').hidden=!data.other;
  press("split",settings.split);press("clayMode",settings.style==="clay");
  el('jump').disabled=!rows.some(issue);
  if(rows.length===1)for(const id of ['phase','play','prev','forward'])el(id).disabled=true;
  const slider=el("phase");slider.max=rows.length;
  slider.oninput=()=>{pause();phase(+slider.value)};
  el('series').onclick=e=>{pause();phase(1+Math.round((rows.length-1)*e.offsetX/e.target.clientWidth))};
  canvas.onpointerdown=e=>{canvas.setPointerCapture(e.pointerId);drag=[e.clientX,e.clientY];spin=false;press("spin",false)};
  canvas.onpointermove=e=>{
    if(!drag)return;
    const x=e.clientX-drag[0],y=e.clientY-drag[1];
    if(e.shiftKey||e.buttons===2){panX-=x*span/canvas.clientHeight;panY+=y*span/canvas.clientHeight}
    else{yaw+=x*.44;pitch=clamp(pitch+y*.36,-89,89)}
    drag=[e.clientX,e.clientY];request();
  };
  canvas.onlostpointercapture=canvas.onpointercancel=canvas.onpointerup=()=>{drag=null;request()};
  canvas.oncontextmenu=e=>e.preventDefault();
  canvas.addEventListener("wheel",e=>{e.preventDefault();span=clamp(span*Math.exp(e.deltaY*.0015),90,8200);request()},{passive:false});
  document.addEventListener("keydown",e=>{
    if(["BUTTON","SELECT","INPUT"].includes(e.target.tagName)||proof)return;
    if(e.code==="Space"){e.preventDefault();el("play").click()}
    if(e.key==="ArrowRight")step(1);if(e.key==="ArrowLeft")step(-1);
  });
  new ResizeObserver(()=>{request();drawSeries();drawSlice()}).observe(canvas);
  select(sceneData.view);phase(index);
}
async function start(){
  setup();setupPlates();
  const bytes=await setupGL();
  sets=data.parts.map(group=>group.map(p=>mesh(p,bytes)));
  parts=sets.flatMap((group,i)=>group.map(p=>({
    apply(){
      const n=i===sets.length-1||comparable?index:data.other.frame;
      p.apply(n-1,0);
    },
    draw(slot){if(i===sets.length-1?slot===1:slot===0)p.draw(0,slot===0?previous:visible)}
  })));
  ready=true;el('load').hidden=true;request();
}
start().catch(err=>{
  el("load").textContent=err.message;console.error(err);
  if(data.plates.length){el("load").hidden=true;switchMode(true)}
});
