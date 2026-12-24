"use strict";
const $ = id => document.getElementById(id);
const data = JSON.parse($("data").textContent);
$("data").remove();
const entries = new Map(data.entries.map(r => [r.id, r]));
const modes = [...document.querySelectorAll("[data-mode]")];
const labels = {draft:"保存草稿", keep:"内部保留", submit:"送评", rework:"退修"};
const fmt = time => new Date(time).toLocaleString("zh-CN",{
  month:"2-digit",day:"2-digit",hour:"2-digit",minute:"2-digit",second:"2-digit",hour12:false
});
const add = (dst, tag, text="", cls="") => {
  const el=document.createElement(tag);
  el.textContent=text;
  if(cls) el.className=cls;
  dst.appendChild(el);
  return el;
};
const image = (dst, bytes, title) => {
  const el=add(dst,"img");
  el.src="data:image/png;base64,"+bytes;
  el.alt=title;
  return el;
};
const valid = r => r && !r.fault;
const state = (into,r) => add(into,"span",r.fault?"不可读":data.status[r.state],"state "+(r.fault?"bad":r.state));
let selected, against, view, mode="pair", blink=false;
const buttons = new Map();
function buildTree(){
  const visited=new Set(), children=new Map();
  for(const r of entries.values()){
    const key=entries.has(r.parent)?r.parent:null;
    if(!children.has(key)) children.set(key,[]);
    children.get(key).push(r);
  }
  function append(r, parent){
    if(visited.has(r.id)) return;
    visited.add(r.id);
    const branch=add(parent,"div","","branch");
    const button=add(branch,"button","","node");
    buttons.set(r.id,button);
    button.onclick=()=>{location.hash=encodeURIComponent(r.id)};
    const head=add(button,"span","","nodehead");
    add(head,"small",r.id);
    state(head,r);
    add(button,"strong",r.name||"记录损坏");
    if(!r.parent&&!r.fault) add(button,"span",r.origin?.revision?r.origin.file+" · 工程起点":"旧档无过程记录","dim");
    if(children.has(r.id)){
      const sub=add(branch,"div","","branches");
      for(const child of children.get(r.id)) append(child,sub);
    }
  }
  for(const r of children.get(null)||[]) append(r,$("tree"));
  for(const r of entries.values()) append(r,$("tree"));
}

function report(r){
  const gate=$("decision"), notes=$("notes"), log=$("timeline"), manual=$("manual");
  [gate,notes,log,manual].forEach(el=>el.replaceChildren());
  const row=add(gate,"div");
  add(row,"h2","送评检查");
  state(row,r);
  if(r.fault){add(gate,"p",r.fault,"bad"); return}
  if(data.local&&r.desk){
    const link=add(gate,"a","打开此版三维对照 ↗","desklink");
    link.href=r.desk.map(encodeURIComponent).join("/")+"#pair";
    link.target="_blank";link.rel="noopener";
  }
  if(r.issues.length){
    for(const issue of r.issues) add(gate,"p",issue,"issue");
  }else{
    const status={
      base:r.origin?.revision?"此页从原生底网导入时开始记录。":"旧档从这里开始记录，不追溯早期过程。",
      submit:"证据已齐，等待用户判断。",
      draft:"证据已齐，尚未送评。",keep:"证据已齐，仅作内部保留。",rework:"已记退修原因，从此版另存后继续。"
    };
    add(gate,"p",status[r.state],r.state==="submit"?"ok":"dim");
  }
  if(r.parent){
    add(notes,"h3","相对父版的修改");
    if(!r.changes.length) add(notes,"p","控制与图层设置相同","dim");
    for(const [label,before,after] of r.changes){
      const line=add(notes,"div","","change");
      add(line,"span",label);
      add(line,"b",before+" → "+after);
    }
  }
  for(const [field,title] of Object.entries({aim:"修改目标",reference:"依据",protect:"保护项",reason:"决定理由"})){
    if(!r.parent&&!r.notes[field]) continue;
    add(notes,"small",title);
    add(notes,"p",r.notes[field]||"未填写");
  }
  const events=r.events.filter(e=>labels[e.action]);
  if(events.length){
    add(log,"h3","处理记录");
    for(const e of events){
      const blocked=e.errors.length>0;
      const event=add(log,"div","","event "+(blocked?"bad":e.action==="submit"?"ok":""));
      const head=add(event,"div","","eventhead");
      const name=e.action==="submit"&&!blocked?"已送评 · 待用户判断":labels[e.action];
      add(head,"span",name+(blocked?"被拦截":""));
      add(head,"small",fmt(e.at));
      if(blocked) add(event,"p",e.errors.join(" / "));
    }
  }
  if(r.manual.length){
    add(manual,"h3","人工补图 · 待核");
    add(manual,"p","不计入送评依据","dim");
    for(const pic of r.manual){
      if(pic.src) image(manual,pic.src,pic.name);
      add(manual,"small",pic.name+(pic.src?"":" · 文件缺失或有变化"));
    }
  }
}
function renderPhoto(r,side,caption){
  const fig=add($("pair"),"figure","",side);
  const img=r.images[view];
  if(img) image(fig,img.src,r.name+" · "+data.views[view]);
  else{
    const box=add(fig,"div","","empty");
    add(box,"strong",data.views[view]+"不可用","bad");
    add(box,"span",r.bad[view]||"未生成","dim");
  }
  add(fig,"figcaption",caption+" · "+r.name);
  return fig;
}
function viewKeys(){
  return Object.keys(data.views).filter(k=>selected.required.includes(k)||selected.images[k]||selected.bad[k]);
}
function compare(){
  const r=selected,p=against;
  const left=p?.images[view], right=r.images[view];
  const compatible=left&&right&&left.conditions===right.conditions;
  const isParent=p?.id===r.parent;
  const other=isParent?"父版":"对照";
  $("views").replaceChildren();
  for (const k of viewKeys()){
    const btn=add($("views"),"button",data.views[k]);
    btn.setAttribute("aria-label",data.views[k]);
    btn.classList.toggle("weak",r.notes.weak===k);
    btn.title=(r.required.includes(k)?"必要机位":"附加机位")+(r.notes.weak===k?" · 最弱画面":"");
    btn.classList.toggle("missing",!r.images[k]||(p&&!p.images[k]));
    btn.setAttribute("aria-pressed",k===view);
    btn.onclick=()=>{view=k;blink=false;compare();$("views").querySelector('[aria-pressed="true"]').focus({preventScroll:true})};
  }
  if(!compatible) mode="pair";
  for(const btn of modes){
    btn.disabled=btn.dataset.mode!=="pair"&&!compatible;
    btn.setAttribute("aria-pressed",btn.dataset.mode===mode);
  }
  $("stage").className=p?mode:"single";
  $("pair").replaceChildren();
  if(p&&!(mode==="blink"&&!blink)) renderPhoto(p,"other",other);
  if(!(mode==="blink"&&blink)) renderPhoto(r,"current",r.parent?"本版":"起点");
  $("split").hidden=mode!=="wipe";
  $("switch").hidden=mode!=="blink";
  $("switch").textContent="切换到"+(blink?"本版":other);
  const status=$("conditions");
  status.className="";
  if(!p) status.textContent=r.parent?"对照源不可用":"起点 · 独立查看";
  else if(!left||!right){status.textContent="缺有效图 · 无法对照";status.className="bad"}
  else if(!compatible){status.textContent="拍摄条件不一致 · 仅供浏览";status.className="bad"}
  else{status.textContent="同机位 · 同光照 · "+(r.body?r.body.pose+" · 第 "+r.body.frame+" 帧 · ":"")+r.renderer.size+" px"+(isParent?"":" · 临时对照");status.className="ok"}
  $("observations").replaceChildren();
  const line=add($("observations"),"div","","observation");
  const label=add(line,"div",data.views[view],"label");
  if(r.notes.weak===view) add(label,"small","最弱画面");
  const text=r.notes.seen[view]||(r.parent?"此角度还没有观察记录。":"工程起点，没有更早的对照。");
  add(line,"p",(p&&!isParent?"相对父版的记录 · ":"")+text);
  $("technical").replaceChildren();
  const style={eyes:"带眼白模",full:"全部可见层",clay:"纯白模"};
  const setup=info=>(info.projection==="ORTHO"?"正交":"透视")+" · "+style[info.style]+" · "+
    (info.soft?"柔光":{follow:"跟随光",reference:"固定参考光",rake:"侧掠光",top:"顶光"}[info.light]);
  add($("technical"),"p",fmt(r.at)+" 保存 · Blender "+r.blender+" · 版本指纹 "+r.key);
  if(r.body)add($("technical"),"p",r.body.pose+" · 第 "+r.body.frame+" 帧 · "+r.body.fps+" fps · 右侧 −X · 米制");
  add($("technical"),"p","恢复机位 "+data.views[r.pose]+" · "+setup(r)+(r.projection==="ORTHO"?"":" · "+r.lens.toFixed(2)+" mm"));
  if(right) add($("technical"),"p","对照出图 "+data.views[view]+" · "+setup(right)+" · "+r.renderer.samples+" 采样");
  if(r.origin) add($("technical"),"p",(r.origin.revision?"来源 "+r.origin.file+" · "+r.origin.revision.slice(0,12)+" · 配置":"起点文件 "+r.origin.file)+(r.origin.sha256?" · "+r.origin.sha256.slice(0,12):""));
  if(left) add($("technical"),"p",other+"图 "+left.shot);
  if(right) add($("technical"),"p","本版图 "+right.shot);
}
function select(){
  let id, angle;
  try{[id,angle]=decodeURIComponent(location.hash.slice(1)).split("/")}catch{ id="" }
  const r=id?(entries.get(id)||{id,fault:"此快照中没有指定版本，请从版本关系中重新选择。"}):(entries.get(data.focus)||data.entries.at(-1));
  for(const [key,el] of buttons) el.setAttribute("aria-current",key===r.id);
  revealNode(r);
  selected=r;
  $("lineage").textContent=(r.parent?r.parent+"  →  ":"")+r.id;
  $("title").textContent=r.name||"版本记录不可用";
  report(r);
  for(const el of document.querySelectorAll(".toolbar,.modes,#stage,.comparebar,#observations,#more"))el.hidden=!!r.fault;
  $("help").disabled=!!r.fault;
  if(r.fault)return;
  const parent=entries.get(r.parent);
  against=valid(parent)?parent:null;
  const selector=$("against");
  selector.replaceChildren();
  if(!against) selector.add(new Option(r.parent?"缺少父版":"单独查看",""));
  for(const row of entries.values()){
    if(row===r||!valid(row))continue;
    const title=(row===parent?"父版 · ":"")+row.name+" ("+row.id+")";
    selector.add(new Option(title,row.id,false,row===parent));
  }
  $("choice").hidden=selector.options.length<2&&!against;
  const keys=viewKeys();
  view=[angle, r.required.find(k=>r.bad[k]), view, !id&&data.view, r.notes.weak, "front"].find(k=>keys.includes(k));
  mode="pair";blink=false;
  compare();
}
function revealNode(r){
  if(!r||!buttons.has(r.id))return;
  const viewport=$("tree"), button=buttons.get(r.id);
  const outer=viewport.getBoundingClientRect(),inner=button.getBoundingClientRect();
  if(inner.left<outer.left||inner.right>outer.right)
    viewport.scrollLeft+=(inner.left+inner.right-outer.left-outer.right)/2;
  if(inner.top<outer.top||inner.bottom>outer.bottom)
    viewport.scrollTop+=(inner.top+inner.bottom-outer.top-outer.bottom)/2;
}
new ResizeObserver(()=>revealNode(selected)).observe($("tree"));
$("against").onchange=e=>{against=entries.get(e.target.value);blink=false;compare()};
$("split").oninput=e=>$("stage").style.setProperty("--cut",e.target.value+"%");
function slide(e){
  const rect=$("pair").getBoundingClientRect();
  $("split").value=100*(e.clientX-rect.left)/rect.width;
  $("stage").style.setProperty("--cut",$("split").value+"%");
}
$("pair").onpointerdown=e=>{
  if(mode!=="wipe"||e.button!==0)return;
  $("pair").setPointerCapture(e.pointerId);
  slide(e);
};
$("pair").onpointermove=e=>{if($("pair").hasPointerCapture(e.pointerId))slide(e)};
$("switch").onclick=()=>{blink=!blink;compare()};
for(const b of modes) b.onclick=()=>{mode=b.dataset.mode;blink=false;compare()};
$("expand").onclick=()=>{
  const big=document.body.classList.toggle("enlarged");
  $("expand").textContent=big?"×":"⛶";
  $("expand").setAttribute("aria-label",big?"还原检视":"放大检视");
  window.scrollTo(0,0);
};
$("help").onclick=()=>{
  const path="versions/"+selected.id+"/edit.blend";
  const local=data.local&&location.protocol==="file:";
  $("path").textContent=local?decodeURIComponent(new URL(path,location.href).pathname):path;
  if(!local) $("open").querySelector("p").textContent="此处显示相对于原工程的路径。请先找到完整工程，再从造型工作台首页「打开指定工程」选择对应文件。";
  $("copy").textContent="复制版本路径";
  $("open").showModal();
};
$("copy").onclick=async()=>{
  try{await navigator.clipboard.writeText($("path").textContent);$("copy").textContent="已复制"}
  catch{
    const range=document.createRange();
    range.selectNodeContents($("path"));
    window.getSelection().removeAllRanges();
    window.getSelection().addRange(range);
    $("copy").textContent="已选中，按 ⌘C 或 Ctrl+C 复制";
  }
};
document.addEventListener("keydown",e=>{
  if($("open").open||!valid(selected)||e.altKey||e.metaKey||e.ctrlKey||e.target.matches("select,input"))return;
  if(e.key==="Escape"&&document.body.classList.contains("enlarged"))$("expand").click();
  if(e.key==="ArrowLeft"||e.key==="ArrowRight"){
    e.preventDefault();
    const keys=viewKeys();
    view=keys[(keys.indexOf(view)+(e.key==="ArrowRight"?1:-1)+keys.length)%keys.length];
    blink=false;
    compare();
  }
});
$("project").textContent=data.project;
$("snapshot").textContent="只读快照  ·  "+fmt(data.at);
$("count").textContent=data.entries.length+" 版";
buildTree();
window.addEventListener("hashchange",select);
select();
