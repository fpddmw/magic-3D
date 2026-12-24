"use strict"
const $ = id => document.getElementById(id)
const area = $("display"), bar = $("transport"), aside = $("controls"), caption = $("caption")
const pad = n => String(n).padStart(3,"0")
const wrap = (n, len) => (n+len)%len
const pick = (values, key, fallback) => values.includes(key) ? key : fallback
const section = (name, body) => `<section><h2>${name}</h2>${body}</section>`
const labels = list => `<div class="labels">${list.map(x=>"<span>"+x+"</span>").join("")}</div>`
const anchors = items => `<div class="links">${items.map(([url,name])=>`<a href="${url}">${name} ↗</a>`).join("")}</div>`
const put = (id,title) => { $("title").textContent=id; $("detail").textContent=title }
const options = (id,label,items,active) =>
  `<select id="${id}" aria-label="${label}">${items.map(([key,name])=>
    `<option value="${key}" ${String(key)===String(active)?"selected":""}>${name}</option>`).join("")}</select>`
const choices = (items, cls="grid") => `<div class="choice ${cls}">${items.map(([tag,label,on])=>
  `<a href="#${tag}" ${on?'class="on" aria-current="true"':""}>${label}</a>`).join("")}</div>`
const controls = (items, key, cls="grid") => `<div class="choice ${cls}">${items.map(([v,name,on])=>
  `<button data-${key}="${v}" class="${on?'on':''}">${name}</button>`).join("")}</div>`
let move, play, rate=1
const route = s => { if(location.hash!=="#"+s)location.hash=s }
const names={0:"静息",96:"步行",103:"换重",144:"慢跑",219:"蹬地",222:"腾空",225:"后跟高点",237:"换脚",296:"左转",432:"靠杖",433:"贴近",434:"收步",435:"松开",441:"卸力",445:"回落"}
const chain = [[0,"静息"],[36,"提杖"],[54,"起脚"],[96,"步行"],[144,"慢跑"],[219,"快跑"],[222,"腾空"],[225,"后跟高点"],[237,"换脚"],[296,"进弯"],[434,"收步"],[445,"回落"]]
const films = {
 walk:["侧面与斜后","走、跑、转向与停步",["持杖侧　260°","斜后　155°"],"快跑时看后靴能否从内裙下退出。到收步时，把注意力移到肩、背披尖和内裙下缘，观察它们何时停住。"],
 across:["正面与左侧","前襟与空手袖",["正面　0°","空手侧　95°"],"迎面看两襟如何让开近膝。右图在手臂后摆时能看到肘后留下的长角。"],
 layers:["分片识别","沿长边辨认每一片",["持杖侧　260°","斜后　155°"],"颜色仅标出裁片。赭色斜披从左肩经过腰侧到右腿，紫色为左袖，灰蓝为内裙。"],
 oldside:["旧衣对照 · 侧","同一步里的新旧裙摆",["旧 G10　共环","S3　分片"],"两人使用同一串动作和机位。旧衣保留练习杖，S3 保留月桂杖。注意腹前的外撑和后腰开始离开身体的位置。"],
 oldback:["旧衣对照 · 后","后脚退出时的宽度",["旧 G10　共环","S3　分片"],"同一斜后机位。先看整圈衣摆是否一起抬，再看踏回地面时两侧如何分开回落。"],
 refit:["原解与主褶","收形前后重新试穿",["S1　落布原解","S3　整理主褶"],"同一版驱动，各从自己的布面确定受力点。两侧均为持杖侧。重点是肘后横折、后腰和外襟的开口。"],
 inertia:["撤去惯性","动作中拿走布片惯性",["S3　完整","K　无惯性"],"两侧保留相同姿态和即时接触，右侧只关掉衣片惯性。人物快速换向、手臂停下时更容易看出差异。"],
 early:["首次试穿","原解上的第一次全套试穿",["早期 S1　持杖侧","早期 S1　斜后"],"保留最初的承托与灯位。肘弯、背披和短搭都还没收形。这条用于查来路，同驱动对照请看「原解与主褶」。"],
 fixed:["固定机位","在地面坐标中看起停",["三段固定镜头　/　每段均从原动作连续走入"],"从整段截出 030–142、209–237、368–501 三段，段间切机，其余时间无追随。下方显示拼接后的片内帧序。",276,[[0,"提杖前"],[24,"起脚"],[66,"步行"],[113,"冲刺"],[129,"后踢"],[142,"入走"],[208,"停步"],[250,"落杖"]]],
 changes:["急停重起","换起脚，快跑中临时叫停",["侧面　258°","斜后　155°"],"另给动作台输入。从左脚起，快跑中停下，未静止就再出发。随后向两侧切弯，回身。",456,[[6,"左起"],[43,"加速"],[98,"冲刺"],[119,"急停"],[125,"回落"],[148,"重起"],[175,"右转"],[199,"左转"],[253,"回身"],[385,"收住"]]],
 outside:["反向折返","更换走法和镜头方向",["固定朝向　218°","固定朝向　21°"],"另一串临时输入。相机只跟随位置，观察反转时背披落向哪边。221 帧在右图看杆与反襟。",474,[[8,"提杖"],[47,"收步"],[124,"左转"],[148,"右转"],[183,"快跑"],[216,"急停"],[221,"贴杖"],[230,"重启"],[336,"折返"],[428,"落杖"]]],
 orbit:["05 转台","05 待机的整圈轮廓",["Blender　/　781 定姿　·　S3　·　360°"],"这一圈只转观察方向，服装和身体都在 05。与 Godot 动作的 A01 存在右腕和法杖落点差别。",240,Array.from({length:8},(_,i)=>[i*30,i*45+"°"])]
}
function film(arg,requested) {
  const id=pick(Object.keys(films),arg,"walk")
  const [,title,labs,info,count=502,marks=chain]=films[id]
  const src=(id==="orbit"?"form/":"motion/")+id+".mp4"
  const hasStart=requested!=null&&Number.isFinite(+requested)
  const poster=id==="walk"&&!hasStart
  put(title,id==="orbit"?"定姿 05　/　30 fps":"Godot 4.5.1　/　30 fps　·　"+(count/30).toFixed(2)+" 秒")
  area.innerHTML=labels(labs)+`<video id="movie" preload="auto" muted playsinline
    aria-label="${title}" ${poster?'poster="motion/poster.jpg"':''} src="${src}"></video>
    <button id="bigplay" aria-label="从头播放">▶</button>`
  const video=$("movie")
  bar.innerHTML=`<input id="seek" aria-label="片内帧" type="range" min="0" max="${count-1}" step="1" value="0">
   <div class="row"><button id="play">播放</button><button id="prev" aria-label="前一帧">−1</button><button id="next" aria-label="后一帧">＋1</button>
   ${options("speed","播放速度",[.25,.5,.75,1,1.5].map(v=>[v,v+"×"]),rate)}
   <button id="full">全屏</button><div class="counter"><span id="frames">000</span> / ${count-1}</div></div>`
  aside.innerHTML=section("选择影片",choices(Object.entries(films).map(([key,f])=>["film/"+key,f[0],id===key])))+
    section("停在这一帧",controls(marks.map(([n,v])=>[n,"<em>"+pad(n)+"</em>"+v]),"go"))+
    section("继续核对",anchors([[src,"原片"],["#ring/225/225","后跟"],["#plate/sleeves","两袖"],["#plate/brake","收步"],["#ring/433/270/435","贴杖"]]))
  caption.innerHTML=`<p>${info}</p><p>空格播放或暂停，左右键逐帧。切换同一段动作的机位时保留进度。</p>`
  const cursor=$("seek"), big=$("bigplay")
  const clamp=v=>Math.min(count-1, Math.max(0,Math.round(v)))
  let raf, frame=0
  function show(n) {
    frame=clamp(n)
    cursor.value=frame
    $("frames").textContent=pad(frame)
    aside.querySelectorAll("[data-go]").forEach(x=>x.classList.toggle("on",Number(x.dataset.go)===frame))
  }
  function seek(n){
    video.pause()
    big.hidden=true
    show(n)
    if(video.readyState>0) video.currentTime=(frame+.2)/30
  }
  function refresh() {
    if(!area.contains(video)||video.paused)return
    const now=Math.floor(video.currentTime*30+.001)
    if(now!==frame)show(now)
    raf=requestAnimationFrame(refresh)
  }
  function speed() {video.playbackRate=rate}
  play=()=>video.paused?video.play().catch(()=>video.controls=true):video.pause()
  move=k=>seek(frame+k)
  video.onloadedmetadata=()=>{speed();if(frame||hasStart)seek(frame)}
  video.onplay=()=>{big.hidden=true;$("play").textContent="暂停";cancelAnimationFrame(raf);refresh()}
  video.onpause=()=>{cancelAnimationFrame(raf);$("play").textContent=video.ended?"重播":"播放"}
  video.onended=()=>{show(count-1);$("play").textContent="重播"}
  video.onerror=()=>{caption.innerHTML=`浏览器没有加载影片。<a href="${src}">请用本机播放器打开原片</a>`}
  $("play").onclick=big.onclick=play
  video.onclick=()=>{if(!video.controls)play()}
  $("prev").onclick=()=>move(-1)
  $("next").onclick=()=>move(1)
  cursor.oninput=()=>seek(+cursor.value)
  $("speed").onchange=e=>{rate=+e.target.value;speed()}
  $("full").onclick=async()=>{
    video.controls=true
    try {if(video.requestFullscreen)await video.requestFullscreen();else video.webkitEnterFullscreen()}
    catch{video.controls=false;window.open(src,"_blank","noopener")}
  }
  video.onfullscreenchange=()=>{video.controls=Boolean(document.fullscreenElement)}
  video.addEventListener("webkitendfullscreen",()=>{video.controls=false})
  if(hasStart){big.hidden=true;show(+requested)}
  aside.querySelectorAll("[data-go]").forEach(b=>b.onclick=()=>seek(+b.dataset.go))
  if(count===502)aside.querySelectorAll("a[href^='#film/']").forEach(a=>{
    const name=a.hash.split("/")[1]
    if(films[name][4])return
    a.onclick=e=>{e.preventDefault();if(name!==id)route("film/"+name+"/"+frame)}
  })
}

const azimuths = Array.from({length:24},(_,i)=>String(15*i))
const directions = [...azimuths,"0_32","90_32","180_32","270_32","45_-20","135_-20","225_-20","315_-20"]
const eight=azimuths.filter((_,i)=>i%3===0)
function describe(name){
  const [yaw,b]=String(name).split("_")
  return yaw+"°"+(b? (+b>0?" 俯":" 仰")+Math.abs(+b)+"°":"")
}
function turners(group,v,link) {
  const quick = group===directions ? [...eight,...directions.slice(24)] : eight
  move=k=>route(link(group[wrap(group.indexOf(v)+k,group.length)]))
  return section("转到另一个方向",choices(quick.map(a=>[link(a),describe(a),a===v])))
}
function arrows(label,before,after){
  bar.innerHTML=`<div class="row"><button id="prev">‹  ${before}</button><button id="next">${after}  ›</button><div class="counter">${label}</div></div>`
  $("prev").onclick=()=>move(-1)
  $("next").onclick=()=>move(1)
}
function swipe() {
  const strip=area.querySelector(".duo")
  strip.classList.add("drag")
  strip.ondragstart=e=>e.preventDefault()
  let x
  strip.onpointerdown=e=>{x=e.clientX;strip.setPointerCapture(e.pointerId)}
  strip.onpointerup=e=>{if(x!=null&&Math.abs(x-e.clientX)>24)move(x>e.clientX?1:-1);x=null}
  strip.onpointercancel=()=>x=null
}
const variants={L12:"L12　穿法",S0:"S0　摆片",S1:"S1　原解",S2:"S2　轮廓",S3:"S3　主褶",
  S1parts:"S1　分片",S2parts:"S2　分片",S3parts:"S3　分片",S3seams:"S3　去发与袖"}
function form(one,two,a) {
  const keys=Object.keys(variants)
  const l=pick(keys,one,"S1"),r=pick(keys,two,"S3")
  const values=[l,r].every(v=>["S1","S2","S3"].includes(v)) ? directions : eight
  const nearest=eight[wrap(Math.round((+String(a).split("_")[0]||0)/45),8)]
  const angle=pick(values,a,nearest)
  const pattern=key=>"form/"+key+"/"+angle+".webp"
  const link=(v)=>"form/"+l+"/"+r+"/"+v
  put("05 待机　·　"+describe(angle),"Blender　/　781 定姿　·　正交")
  area.innerHTML=labels([variants[l],variants[r]])+`<div class="duo standing">${[l,r].map(id=>
    `<div><img src="${pattern(id)}" alt="${variants[id]}　${describe(angle)}"></div>`).join("")}</div>`
  aside.innerHTML=section("并排看两版",options("left","左图",Object.entries(variants),l)+options("right","右图",Object.entries(variants),r))+
      section("常用对照",choices([["L12","S3","穿法与主褶"],["S0","S1","摆片与落布"],["S1","S3","原解与主褶"],["S3parts","S3seams","撤发与双袖"]].map(([x,y,t])=>["form/"+x+"/"+y+"/"+angle,t,x===l&&y===r])))+
      turners(values,angle,link)+section("大图",anchors([[pattern(l),"左原图"],[pattern(r),"右原图"],["#film/orbit","整圈转台"]]))
  $("left").onchange=$("right").onchange=()=>route("form/"+$("left").value+"/"+$("right").value+"/"+angle)
  arrows(values.length+" 个方向　·　可横拖","上个方向","下个方向")
  swipe()
  caption.textContent="0° 正面，90° 为人物左侧。两件都选 S1、S2 或 S3 白模时可切到 32 向。L12、S0 与分片照按共同八向对齐。定姿右手和杖位与动作开头略有不同。"
}
const ringFrames=[0,96,103,144,219,222,225,237,296,432,433,434,435,445]
const cell=(path,cols,rows,x,y,label)=>`<div role="img" aria-label="${label}" style="background-image:url('motion/${path}.webp');background-size:${cols*100}% ${rows*100}%;background-position:${100*x/(cols-1)}% ${100*y/(rows-1)}%"></div>`
const phaseButtons=(list,active,href)=>choices(list.map(f=>[href(f),pad(f)+" "+names[f],f===active]))
function ring(when,where,other) {
  const f=pick(ringFrames,+when,225),v=pick(directions,where,"225"),idx=directions.indexOf(v)
  const f2=pick(ringFrames,+other,null)
  const link=(angle,frame=f)=>"ring/"+frame+"/"+angle+(f2==null?"":"/"+f2)
  const pair=f2===null?[[f,idx],[f,idx<24?(idx+6)%24:24+Math.floor((idx-24)/4)*4+(idx+1)%4]]:[[f2,idx],[f,idx]]
  const labs=pair.map(([n,i])=>pad(n)+"  "+names[n]+"　/　"+describe(directions[i]))
  put("动作环看　·　"+names[f],"Godot　/　32 向　·　正交")
  area.innerHTML=labels(labs)+'<div class="duo moving">'+pair.map(([n,i],j)=>cell("ring/"+n,8,4,i%8,Math.floor(i/8),labs[j])).join("")+'</div>'
  aside.innerHTML=section("选择动作相位",phaseButtons(ringFrames,f,n=>link(v,n)))+
    section("对照方式",options("pin","参照相位",[["","同一帧，右图多转 90°"],...ringFrames.map(n=>[n,"左图固定在 "+pad(n)+" "+names[n]])],f2===null?"":f2))+
    turners(directions,v,link)
  $("pin").onchange=()=>route("ring/"+f+"/"+v+($("pin").value===""?"":"/"+$("pin").value))
  arrows("32 个方向　·　可横拖","上个方向","下个方向")
  swipe()
  caption.innerHTML="<p>每个方向都从动作开头顺放到所选姿态。选择左图固定相位，可同方向查看两个时刻。俯视查肩腰，低角查后踢时的开口。</p>"+anchors([["#film/walk/"+f,"从这里播放"],["#plate/weak","困难角度"],["#plate/heel","后跟连续八帧"],["#plate/gap","杖侧内层"]])
}
const layers={F1:"长背披",G1:"左开袖",G2:"右开袖",C1:"左内襟",C2:"右反襟",C3:"左侧短披",C4:"右上襟",C5:"腰下斜搭",C6:"背后回片",E1:"前斜披",F2:"短肩披"}
const switches={K:"惯性",N:"接触",B:"布摆"}
function remove(layer,frame,view) {
  const key=pick([...Object.keys(layers),...Object.keys(switches)],layer,"F1")
  const off=Object.hasOwn(switches,key)
  const list=off?[96,144,222,225,237,296,434,441]:[0,96,144,222,225,237,296,434]
  const angles=off?["持杖侧","斜后"]:["持杖侧","斜后","空手侧","正面"]
  const f=pick(list,+frame,225)
  const c=pick(angles.map((_,i)=>i),+view,1)
  const tag=(k=key,n=f,camera=c)=>"remove/"+k+"/"+n+"/"+camera
  const label=key+"　"+(off?switches:layers)[key]
  const keys=(group)=>Object.entries(group).map(([k,t])=>{
    const switchMode=Object.hasOwn(switches,k)
    const n=switchMode&&f===0?96:!switchMode&&f===441?434:f
    return [tag(k,n,Math.min(c,switchMode?1:3)),k+" "+t,k===key]
  })
  const labs=["完整　/　"+angles[c],(off?"关掉 ":"撤去 ")+label]
  put((off?"关掉 ":"撤去 ")+label,pad(f)+"　"+names[f]+"　/　分片识别色")
  area.innerHTML=labels(labs)+'<div class="duo moving">'+[off?"full":"base",key].map((k,i)=>cell((off?"withdraw/":"parts/")+k,angles.length,8,c,list.indexOf(f),labs[i])).join("")+'</div>'
  const dirs=choices(angles.map((v,i)=>[tag(key,f,i),v,i===c]))
  aside.innerHTML=section("撤单片与承托",choices(keys(layers)))+section("撤动力",choices(keys(switches),"grid three"))+section("动作相位",phaseButtons(list,f,n=>tag(key,n)))
  bar.innerHTML=dirs
  move=k=>route(tag(key,list[wrap(list.indexOf(f)+k,list.length)]))
  caption.innerHTML="<p>"+(off?"K 保留即时接触，N 保留挂点和惯性。关掉布摆 B 时只剩随骨骼和挂点移动。这几项会刻意暴露穿插。":"右图从一开始就移去这片布及其提供的承托。相邻片回到各自仍在的下层，重新计算动作。深蓝内裙为基础层，保留在两侧。")+" 左右键切换动作相位。</p>"+anchors([["#film/layers/"+f,"原段分片"],["#film/inertia/"+f,"连续撤惯性"],["#plate/first","穿入顺序"]])
}

const boards={
 "制版和落布":[["cut","S0 纸样"],["first","第一轮退回"],["release","重裁内裙"],["material","布性与叠穿"],["fit","腰封和指尖"],["sections","肩腰髋剖面"],["notes","原解批注"]],
 "站定看形":[["source","C0 与 L12"],["face","正面与背面"],["profile","左右侧"],["hold","肘后布量"],["return","主褶修订"],["angles","八向"],["check","32 向"],["part","撤袖与发"]],
 "走跑与撤回":[["intent","08A 与步幅"],["before","与 G10 对照"],["walking","从走到停"],["same","原解和主褶"],["firstFit","逐片穿回"],["seat","后腰受力"],["sleeves","双袖"],["heel","后踢八帧"],["brake","收步"],["staff","杖侧修订"],["gap","贴杖拆层"],["apart","撤单片"],["contact","撤惯性与接触"],["liner","撤里衫修形"],["unplanned","临时输入"],["weak","困难角度"]],
 "试衣场":[["player","单人"],["unlocked","分片"],["lower","低看"],["pair","同相位试穿"],["pair-id","同相位分片"]]
}
const plates=Object.values(boards).flat()
function plate(name){
  const id=pick(plates.map(x=>x[0]),name,"before")
  const i=plates.findIndex(x=>x[0]===id)
  const group=Object.keys(boards).find(k=>boards[k].some(row=>row[0]===id))
  const dir=group==="制版和落布"?"paper":group==="站定看形"?"form":"motion"
  const path=dir+"/"+(id==="firstFit"?"first":id)+".jpg"
  put(plates[i][1],"图版　/　"+(i+1)+" · "+plates.length)
  area.innerHTML=`<a href="${path}" target="_blank" rel="noopener"><img class="board" src="${path}" alt="${plates[i][1]}"></a>`
  aside.innerHTML=section("按工序查看",options("group","工序",Object.keys(boards).map(k=>[k,k]),group))+
    section(group,choices(boards[group].map(([n,v])=>["plate/"+n,v,n===id])))+
    section("原件",anchors([[path,"本图原尺寸"],["paper/schedule.csv","配边表"],["#film/walk","动作原片"]]))
  $("group").onchange=()=>route("plate/"+boards[$("group").value][0][0])
  move=k=>route("plate/"+plates[wrap(i+k,plates.length)][0])
  arrows("点按图版打开大图","上一张","下一张")
  caption.textContent="正反两面以人物自身为准。橙色指示线只在批注图上，分片色用于辨认层次。"
}
function historyPage(which){
  const i=Math.max(0,steps.findIndex(x=>x.id===which))
  const item=steps[i],src="trail/"+item.id+".webp"
  const titles={"1":"原解初穿","2":"主褶重穿","3":"起停复查"}
  put(item.label,"2.4 – 2.5　/　"+titles[item.stage]+"　·　"+(i+1)+" / "+steps.length)
  const tags=item.shots.map(([v,c,f,y,p])=>v+"　"+pad(f)+"　"+y+"°"+(p?" "+(p>0?"+":"")+p+"°":""))
  area.innerHTML=labels(tags)+`<a href="${src}" target="_blank" rel="noopener"><img class="lineage" src="${src}" alt="${item.label}"></a>`
  const entries=steps.filter(x=>x.stage===item.stage)
  aside.innerHTML=section("试穿次序",choices(Object.entries(titles).map(([k,v])=>["history/"+steps.find(x=>x.stage===k).id,v,item.stage===k]),"grid three")+
    options("step","试穿记录",entries.map(e=>[e.id,e.id+"　"+e.label]),item.id))+
    section("回看转折点",choices([["swing1","腿与内裙"],["slide1","开前襟"],["early","原解全套"],["rewear10","放开袖角"],["rewear21","背披与靴"],["seat1","后腰"],["arc","杖与反襟"],["pace","急停重起"]].map(([x,v])=>["history/"+x,v,item.id===x])))+
    section("制版和造型",anchors([["#plate/release","内裙重裁"],["#plate/return","主褶"],["history.md","全部记录"]]))
  $("step").onchange=e=>route("history/"+e.target.value)
  move=k=>route("history/"+steps[wrap(i+k,steps.length)].id)
  arrows(item.state+"　·　"+item.note,"上一版","下一版")
  caption.innerHTML=`<div class="notes">左为${item.base==="-"?"本版静息":"参照 "+item.base}，中、右为 <b>${item.id}</b> 的${item.id==="P03"?"前后两帧":"两个方向"}。图签依次为版本、帧号、方位和仰俯。<br>试件 <b>${item.model}</b>　·　${item.clip}</div><p id="historyText">${item.desc}</p>`
}
function display() {
  const old=$("movie")
  if(old){old.onpause=null;old.onerror=null;old.onloadedmetadata=null;old.pause();old.removeAttribute("src");old.load()}
  ;[area,bar,aside,caption].forEach(node=>node.replaceChildren())
  play=move=null
  const [id,...args]=location.hash.slice(1).split("/")
  const views={film,form,ring,remove,plate,history:historyPage}
  const selected=Object.hasOwn(views,id)?id:"film"
  document.querySelectorAll("nav a").forEach(a=>{
    if(a.dataset.page===selected)a.setAttribute("aria-current","page")
    else a.removeAttribute("aria-current")
  })
  views[selected](...args)
  document.title=$("title").textContent+" · 旧海之下"
}
window.addEventListener("hashchange",display)
document.addEventListener("keydown",e=>{
  if(e.altKey||e.ctrlKey||e.metaKey||e.target.matches("select,input,video[controls]"))return
  if(e.key==="ArrowRight"||e.key==="ArrowLeft"){
    e.preventDefault()
    move?.(e.key==="ArrowRight"?1:-1)
  }
  if(e.code==="Space"&&play&&!e.target.matches("#full")){e.preventDefault();play()}
})
display()

