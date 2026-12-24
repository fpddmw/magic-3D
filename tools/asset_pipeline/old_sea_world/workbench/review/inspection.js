// Interaction layer for the same rig, populated from its signed channels and landmark definition.

// All metrics are taken on material control points in the head frame. The preview
// mesh is subdivided separately and drives only silhouettes and plane sections.
const info=data.inspection;
const aColor='#81dddc', bColor='#ffd493';
let tab='controls',fitImage=false, geometryKey='', chartKey='', lines, displayPlates=false;
const initialA=()=>({...zero,comparison:data.alternate?1:0});
const px=(value,digits=2)=>Number.isFinite(value)?value.toFixed(digits):'—';
function movedPoints(state,{basis,offsets}){
  const w=weights(state);
  const p=basis.map(v=>v.slice());
  for(const [k,delta] of Object.entries(offsets)){
    if(!w[k])continue;
    for(let i=0;i<p.length;i++)for(let j=0;j<3;j++)p[i][j]+=delta[i][j]*w[k];
  }
  return p;
}
function markPositions(state){
  const p=movedPoints(state,info.drivers);
  return Object.fromEntries(Object.keys(info.marks).map((name,i)=>[name,p[i]]));
}
function calipers(p){
  const tilt=side=>{
    const a=p['medial_'+side],b=p['lateral_'+side],x=(b[0]-a[0])*(side==='l'?1:-1);
    return x>1e-6?Math.atan2(b[2]-a[2],x)*180/Math.PI:null;
  };
  const [u,v]=[p.root,p.base].map(x=>[x[1]-p.tip[1],x[2]-p.tip[2]]);
  const nasal=Math.min(Math.hypot(...u),Math.hypot(...v))>1e-7?
    Math.atan2(Math.abs(u[0]*v[1]-u[1]*v[0]),u[0]*v[0]+u[1]*v[1])*180/Math.PI:null;
  return {height:p.crown[2]-p.chin[2],width:p.lateral_l[0]-p.lateral_r[0],
    gap:p.medial_l[0]-p.medial_r[0],depth:p.tip[1]-p.root[1],
    mouth:(p.upper[1]+p.lower[1])/2,seam:Math.hypot(...p.upper.map((x,i)=>x-p.lower[i])),
    tilt_l:tilt('l'),tilt_r:tilt('r'),nasal};
}
function pairText(container,name,number){
  const row=document.createElement('div'),right=document.createElement('span');
  right.textContent=number;row.append(name,right);container.append(row);
}
function fillTable(pa,pb){
  const a=calipers(pa),b=calipers(pb);
  const table=el('readings').tBodies[0];table.replaceChildren();
  for(const [k,[label,suffix,definition]] of Object.entries(info.definitions)){
    const tr=table.insertRow(),goal=info.targets[k];
    tr.title=definition+(goal?' · 依据 '+goal.basis:' · 暂无设计值');
    tr.tabIndex=0;tr.onclick=()=>toast(tr.title);tr.onkeydown=e=>{if(e.key==='Enter')tr.click();};
    const fmt=x=>px(x)+(suffix==='°' && Number.isFinite(x)?'°':'');
    for(const text of [label,fmt(a[k]),fmt(b[k]),goal?fmt(goal.value):''])tr.insertCell().textContent=text;
  }
  el('positions').replaceChildren();
  for(const [k,pt] of Object.entries(pb)){
    pairText(el('positions'),info.marks[k].label+' · '+info.marks[k].id,pt.map(x=>px(x,1)).join(' / '));
  }
  function inputRows(summary,state){
    summary.replaceChildren();
    const stored=state.comparison?data.alternateInputs:null;
    const controls=stored?.controls||state, layers=stored?.layers||recipe.layers;
    for(const c of data.channels){
      if(controls[c.id])pairText(summary,c.label,px(controls[c.id],3));
    }
    layers.forEach((op,i)=>{
      const weight=stored?op.weight:state[edits[i].id];
      if(weight||op.tool==='rotate'){
        pairText(summary,op.name,op.tool==='rotate'?px(op.degrees)+'° × '+px(weight):px(weight,3));
      }
    });
    if(!summary.childElementCount)summary.textContent='控制与图层均为零';
  }
  inputRows(el('inputs'),settings.held?zero:active);
  inputRows(el('beforeInputs'),anchor);
}
function sectionLines(part,slot,axis,mm){
  const xyz=part.states[slot].xyz,tri=part.order, dim=[0,2,1][axis],out=[];
  const pair=[[2,1],[0,1],[0,2]][axis];
  for(let i=0;i<tri.length;i+=3){
    const a=3*tri[i],b=3*tri[i+1],c=3*tri[i+2];
    if((xyz[a+dim]>=mm)===(xyz[b+dim]>=mm) && (xyz[a+dim]>=mm)===(xyz[c+dim]>=mm))continue;
    for(const [j,k] of [[a,b],[b,c],[c,a]]){
      const u=xyz[j+dim]-mm,v=xyz[k+dim]-mm;
      if((u>=0)===(v>=0))continue;
      const t=u/(u-v);
      const p=[0,1,2].map(d=>xyz[j+d]+(xyz[k+d]-xyz[j+d])*t);
      out.push([p[0],p[2],p[1],p[pair[0]],p[pair[1]]]);
    }
  }
  return out;
}
function drawChart(){
  const target=el('section'),ctx=target.getContext('2d');
  const w=target.clientWidth,h=target.clientHeight;
  const ratio=Math.max(1.5,devicePixelRatio);
  target.width=w*ratio;target.height=h*ratio;ctx.scale(ratio,ratio);
  ctx.font='11px system-ui';ctx.fillStyle='#8fa6a9';
  const pts=lines.flat();
  if(!pts.length){ctx.fillText('此平面未穿过皮肤',12,20);return;}
  const x=pts.map(a=>a[3]),y=pts.map(a=>a[4]);
  const midX=(Math.min(...x)+Math.max(...x))/2,midY=(Math.min(...y)+Math.max(...y))/2;
  const zoom=Math.min((w-32)/Math.max(1,Math.max(...x)-Math.min(...x)),(h-38)/Math.max(1,Math.max(...y)-Math.min(...y)));
  ctx.beginPath();ctx.strokeStyle='#213032';ctx.lineWidth=.7;
  const dx=w/2-midX*zoom,dy=h/2+midY*zoom+2;
  for(let i=-20;i<=20;i++){
    const u=dx+i*10*zoom,v=dy+i*10*zoom;
    ctx.moveTo(u,0);ctx.lineTo(u,h);ctx.moveTo(0,v);ctx.lineTo(w,v);
  }
  ctx.stroke();
  lines.forEach((row,i)=>{
    ctx.beginPath();ctx.strokeStyle=i?bColor:aColor;ctx.lineWidth=i?1.3:2.35;
    row.forEach((v,k)=>ctx[k%2?'lineTo':'moveTo'](dx+v[3]*zoom,dy-v[4]*zoom));
    ctx.stroke();
  });
  ctx.fillStyle=aColor;ctx.fillText('A',10,15);ctx.fillStyle=bColor;ctx.fillText('B',26,15);
  ctx.fillStyle='#a6b9b8';
  ctx.fillText(['前 →   上 ↑','右 →   上 ↑','右 →   前 ↑'][settings.axis],w-90,15);
  ctx.fillText('10 mm / 格',10,h-9);
}
function drawGuide({rot,w,h,vw,viewSpan,quick}){
  const paper=el('guide');
  if(paper.width!==w || paper.height!==h){paper.width=w;paper.height=h;}
  const ctx=paper.getContext('2d'),ratio=w/canvas.clientWidth;
  ctx.clearRect(0,0,w,h);
  if(displayPlates || (!settings.marks&&!settings.cut&&!settings.lines&&!fitImage&&tab!=='readout'))return;
  const first=markPositions(anchor),second=markPositions(settings.held?zero:active);
  const key=JSON.stringify([anchor,active,settings.held,settings.axis,settings.mm,paper.width,tab,settings.cut]);
  if(tab==='readout' && key!==chartKey){
    chartKey=key;fillTable(first,second);
  }
  if(settings.cut && geometryKey!==key){
    geometryKey=key;
    const face=parts.find(x=>x.id===data.face);
    lines=[0,1].map(slot=>sectionLines(face,slot,settings.axis,settings.mm));
    drawChart();
  }
  const zoom=h/viewSpan,distance=span*91.66/24;
  const project=(pt,slot)=>{
    const x=pt[0],y=pt[2]-center,z=pt[1];
    const X=rot[0]*x+rot[3]*y+rot[6]*z,Y=rot[1]*x+rot[4]*y+rot[7]*z,Z=rot[2]*x+rot[5]*y+rot[8]*z;
    const m=zoom*(settings.ortho?1:distance/(distance-Z));
    return [(slot?w-vw:0)+vw*.5+(X-panX)*m,h*.5-(Y-panY)*m,Z];
  };
  if(fitImage)paintReference(ctx,project,zoom,ratio);
  const activeSlots=settings.split?[0,1]:[1];
  if((settings.marks||settings.lines)&&!quick)gl.readBuffer(gl.COLOR_ATTACHMENT1);
  for(const slot of activeSlots){
    const color=slot?bColor:aColor,origin=slot?w-vw:0;
    ctx.save();ctx.beginPath();ctx.rect(origin,0,vw,h);ctx.clip();
    if(settings.cut){
      ctx.beginPath();ctx.lineWidth=ratio*1.1;ctx.strokeStyle=color;
      lines[slot].forEach((p,i)=>{
        const [x,y]=project(p,slot);ctx[i%2?'lineTo':'moveTo'](x,y);
      });
      ctx.stroke();
    }
    if(settings.lines&&!quick){
      const railState=slot?(settings.held?zero:active):anchor;
      const strips=Object.entries(info.rails).map(([k,row])=>[k,movedPoints(railState,row).map(p=>project(p,slot))]);
      const points=strips.flatMap(([,path])=>path);
      if(points.length){
        const loX=clamp(Math.floor(Math.min(...points.map(a=>a[0]))),origin,origin+vw-1);
        const hiX=clamp(Math.ceil(Math.max(...points.map(a=>a[0]))),origin,origin+vw-1);
        const loY=clamp(Math.floor(Math.min(...points.map(a=>a[1]))),0,h-1);
        const hiY=clamp(Math.ceil(Math.max(...points.map(a=>a[1]))),0,h-1);
        const rw=hiX-loX+1,rh=hiY-loY+1,buffer=new Uint8Array(4*rw*rh);
        gl.readPixels(loX,h-1-hiY,rw,rh,gl.RGBA,gl.UNSIGNED_BYTE,buffer);
        for(const [k,path] of strips){
          ctx.beginPath();ctx.strokeStyle=k.includes('.upper.')?'#a74922':'#087678';
          ctx.lineWidth=1.7*ratio;ctx.lineCap='round';ctx.lineJoin='round';
          let open=false;
          for(const [x,y,z] of path){
            const index=(hiY-Math.floor(y))*rw+Math.floor(x)-loX;
            const depth=buffer[index*4+3];
            if(!depth||x<loX||x>hiX||y<loY||y>hiY||(.5-depth/255)*740-z>4.2){open=false;continue;}
            ctx[open?'lineTo':'moveTo'](x,y);open=true;
          }
          ctx.stroke();
        }
      }
    }
    if(settings.marks){
      const occupied=[];
      const pixels=new Uint8Array(4);
      const marks=Object.entries(slot?second:first).map(([k,p])=>[k,...project(p,slot)]);
      marks.sort((a,b)=>a[2]-b[2]);
      const visible={};
      const fs=11.5*ratio;
      ctx.font=fs+'px system-ui';
      for(const [k,x,y,z] of marks){
        if(x<origin||x>origin+vw-1||y<1||y>h-1)continue;
        if(!quick){
          gl.readPixels(Math.floor(x),h-1-Math.floor(y),1,1,gl.RGBA,gl.UNSIGNED_BYTE,pixels);
          if(pixels[3] && (.5-pixels[3]/255)*740-z>4.5)continue;
        }else if(Math.abs(((yaw%360)+540)%360-180)>75 && k!=='crown')continue;
        visible[k]=[x,y];
        ctx.beginPath();ctx.fillStyle=color;ctx.arc(x,y,2.65*ratio,0,Math.PI*2);
        ctx.fill();ctx.strokeStyle='#263330';ctx.lineWidth=ratio;ctx.stroke();
        if(quick)continue;
        const label=info.marks[k].label;
        const left=k.endsWith('_r') || (!k.endsWith('_l') && ['root','upper','chin','crown','base'].includes(k));
        const tx=left?origin+0.12*vw:origin+0.88*vw;
        let ty=clamp(y,80*ratio,h-96*ratio);
        while(occupied.some(o=>o.left===left && Math.abs(o.ty-ty)<17*ratio))ty+=17*ratio;
        if(ty>h-70*ratio)continue;
        occupied.push({left,ty});
        ctx.beginPath();ctx.strokeStyle=color+'9c';ctx.lineWidth=.85*ratio;ctx.moveTo(x,y);
        const to=tx+(left?1:-1)*6*ratio;
        ctx.lineTo((to+x)/2,ty);ctx.lineTo(to,ty);ctx.stroke();
        ctx.fillStyle='#fff3d9';ctx.textAlign=left?'right':'left';ctx.textBaseline='middle';
        ctx.shadowColor='#061016';ctx.shadowBlur=3*ratio;ctx.fillText(label,tx,ty);ctx.shadowBlur=0;
      }
      for(const side of ['l','r']){
        const a=visible['medial_'+side],b=visible['lateral_'+side];if(!a||!b)continue;
        ctx.beginPath();ctx.strokeStyle=color;ctx.lineWidth=ratio;ctx.moveTo(...a);ctx.lineTo(...b);ctx.stroke();
      }
    }
    ctx.restore();
  }
  if((settings.marks||settings.lines)&&!quick)gl.readBuffer(gl.COLOR_ATTACHMENT0);
}

function paintReference(ctx,project,zoom,ratio){
  const card=info.reference,img=el('original');
  if(!card || !img.complete||!img.naturalWidth)return;
  const target=data.cameras[card.view];
  if(Math.abs(yaw-target[1])>.001 || Math.abs(pitch-target[2])>.001 || roll!==target[5]){
    el('fit').textContent='当前角度与记录不符，原图已隐藏。回到 '+target[0]+' 可恢复。';return;
  }
  // Fit to the saved B once in head coordinates. Moving a slider can never
  // fit away its own deviation. No independently transformed eyes or lips.
  const baseline=markPositions(readState(recipe));
  const keys=Object.keys(card.points);
  if(keys.length<2)return;
  const A=keys.map(k=>card.points[k]),B=keys.map(k=>project(baseline[k],1));
  const mean=p=>[0,1].map(j=>p.reduce((n,v)=>n+v[j]/p.length,0));
  const u=mean(A),v=mean(B);
  let den=0,dot=0,cross=0;
  A.forEach((p,i)=>{
    const x=p[0]-u[0],y=p[1]-u[1],r=B[i][0]-v[0],s=B[i][1]-v[1];
    den+=x*x+y*y;dot+=x*r+y*s;cross+=x*s-y*r;
  });
  const a=dot/den,b=cross/den,dx=v[0]-a*u[0]+b*u[1],dy=v[1]-b*u[0]-a*u[1];
  if(!Number.isFinite(a+b)||Math.hypot(a,b)<1e-6){el('fit').textContent='标点重合，无法对齐。';return;}
  const err=Math.sqrt(A.reduce((sum,[x,y],i)=>sum+(a*x-b*y+dx-B[i][0])**2+(b*x+a*y+dy-B[i][1])**2,0)/A.length);
  el('fit').textContent='原图固定到导出时的 B · '+A.length+' 点 · 均方根偏差 '+px(err/ratio)+' 屏幕像素。';
  const [x,y,w,h]=card.crop;
  ctx.save();
  if(settings.split){ctx.beginPath();ctx.rect(ctx.canvas.width/2,0,ctx.canvas.width/2,ctx.canvas.height);ctx.clip();}
  ctx.setTransform(a,b,-b,a,dx,dy);ctx.globalAlpha=Number(el('opacity').value);
  ctx.drawImage(img,x,y,w,h,x,y,w,h);ctx.restore();
}
function clearOutline(){
  settings.silhouette=false;pressed(el('silhouette'),false);el('legend').hidden=true;
}
let playback=0;
function stopPlayer(){
  clearInterval(playback);playback=0;
  el('turnPlay').textContent='播放';
}
document.addEventListener('visibilitychange',()=>{if(document.hidden)stopPlayer();});
function showPlate(key,series){
  stopPlayer();
  displayPlates=!!series;
  el('exitProof').hidden=el('proof').hidden=!series;
  el('turnPlayer').hidden=!(series?.length>1);
  settings.spin=false;pressed(el('spin'),false);
  el('frames').replaceChildren();
  for(const b of el('proofList').children)pressed(b,b.textContent===key);
  if(!series){request();return;}
  const slider=el('turnStep');
  slider.max=series.length-1;
  const images=[];
  for(const p of series[0]){
    const figure=document.createElement('figure'),title=document.createElement('figcaption'),img=new Image();
    title.textContent=p.slot+'　'+(p.slot==='A'?data.alternate:recipe.name);
    img.alt=title.textContent+' '+key;
    images.push(img);figure.append(img,title);el('frames').append(figure);
  }
  function frame(index){
    index=(index+series.length)%series.length;
    slider.value=index;
    const poses=series[index],angle=Number(poses[0].angle.toFixed(2))+'°';
    // Replace the pair together after decoding. A slow decoder must not mix two poses.
    const next=poses.map((p,i)=>{
      const img=new Image();img.alt=images[i].alt;img.src='data:image/png;base64,'+p.image;return img;
    });
    const current=el('frames').firstChild;
    Promise.all(next.map(img=>img.decode())).then(()=>{
      if(Number(slider.value)!==index||current!==el('frames').firstChild)return;
      next.forEach((img,i)=>{images[i].replaceWith(img);images[i]=img;});
      el('turnLabel').textContent=angle+' · '+(index+1)+' / '+series.length;
      el('plateTitle').textContent='Cycles　 /　'+key+'　 ·　'+angle+'　 ·　保存时的固定图版';
    }).catch(()=>{stopPlayer();toast('无法解码本帧，请核查导出图版');});
  }
  slider.oninput=()=>{stopPlayer();frame(Number(slider.value));};
  el('turnBack').onclick=()=>{stopPlayer();frame(Number(slider.value)-1);};
  el('turnNext').onclick=()=>{stopPlayer();frame(Number(slider.value)+1);};
  el('turnPlay').onclick=()=>{
    if(playback){stopPlayer();return;}
    el('turnPlay').textContent='暂停';
    playback=setInterval(()=>frame(Number(slider.value)+1),Math.max(50,Math.min(500,6500/series.length)));
  };
  frame(0);
}
function selectTab(next){
  tab=next;el('frames').replaceChildren();showPlate();
  for(const b of el('deskModes').children){
    const on=b.dataset.tab===tab;pressed(b,on);el(b.dataset.tab).hidden=!on;
  }
  el('deskModes').parentElement.scrollTop=0;chartKey='';geometryKey='';request();
}
function setupInspection(){
  el('source').textContent=({gnm:'GNM Head 4.0',mpfb:'MPFB 2',c1:'C1 旧样本'})[data.base]+'　/　离线网格';
  if(data.base!=='c1')el('styles').lastElementChild.hidden=true;
  if(data.style==='full'&&data.base!=='c1')selectStyle('eyes');
  const original=data.alternate||'原始基准';
  el('a').textContent='A　'+original;
  el('basisLabel').textContent='A　'+original+'　/　B　'+recipe.name;
  el('baseA').onclick=()=>{
    anchor=initialA();anchored=true;el('a').textContent='A　'+original;el('basisLabel').textContent='A　'+original+'　/　B　'+recipe.name;request();
  };
  el('anchor').addEventListener('click',()=>{el('basisLabel').textContent='A　已记住的造型　/　B　'+recipe.name;});
  el('silhouette').onclick=()=>{
    if(settings.split)el('dual').click();
    settings.silhouette=!settings.silhouette;pressed(el('silhouette'),settings.silhouette);
    el('legend').hidden=!settings.silhouette;request();
  };
  for(const b of el('deskModes').children)b.onclick=()=>selectTab(b.dataset.tab);
  for(const key of ['ortho','marks','cut','lines']){
    const control=el(key);pressed(control,settings[key]);
    control.onclick=()=>{
      if(key==='lines'&&!settings.lines&&settings.heat)el('heat').click();
      settings[key]=!settings[key];pressed(control,settings[key]);
      if(settings[key] && key!=='ortho')selectTab('readout');
      el('cutControl').hidden=!settings.cut;
      el('railLegend').hidden=!settings.lines;request();
    };
  }
  el('cutControl').hidden=true;
  for(const b of el('planes').children)b.onclick=()=>{
    settings.axis=Number(b.dataset.axis);
    for(const x of el('planes').children)pressed(x,x===b);
    el('offset').value=settings.axis===1?75:0;el('offset').oninput();
  };
  el('offset').oninput=()=>{
    settings.mm=Number(el('offset').value);
    el('planeMM').textContent='XYZ'[settings.axis]+' = '+px(settings.mm,1)+' mm';request();
  };
  el('centerCut').onclick=()=>{el('offset').value=0;el('offset').oninput();};
  el('planes').firstElementChild.click();
  loadReference();
  setupLightControls();
  selectTab('controls');
}
function loadReference(){
  const card=info.reference;
  if(card){
    el('refPanel').hidden=false;
    const img=el('original');img.onload=request;
    img.src='data:image/'+(card.image.endsWith('png')?'png':'jpeg')+';base64,'+data.referenceImage;
    const confidence={low:'低',medium:'中',high:'高',unknown:'未知'}[card.confidence];
    const angle=card.estimate?.map((v,i)=>v+'°'+(card.uncertainty?' ± '+card.uncertainty[i]+'°':'')).join(' / ')||'未估计';
    el('credit').textContent=card.label+' · 裁框 '+card.crop.join(' / ')+' · 偏航、俯仰、滚转 '+angle+' · 置信 '+confidence;
    const enough=Object.keys(card.points).length>=2;
    el('align').disabled=!enough;
    if(!enough)el('fit').textContent='对应点不足，保留原图，不进行叠合。';
    el('align').onclick=()=>{
      if(!fitImage)selectView(data.cameras[card.view][0]);
      fitImage=!fitImage;pressed(el('align'),fitImage);if(!fitImage)el('fit').textContent='';request();
    };el('opacity').oninput=request;
  }
}
function setupLightControls(){
  for(const b of el('lamps').children)b.onclick=()=>{
    settings.lamp=Number(b.dataset.lamp);
    for(const x of el('lamps').children)pressed(x,x===b);
    showPlate();request();
  };
  el('lamps').firstElementChild.click();
  const groups=new Map();
  const lightNames={follow:'跟随光',reference:'参考光',rake:'侧掠光',top:'顶光'};
  for(const p of data.plates){
    const key=[data.cameras[p.view][0],lightNames[p.light]].join(' ');
    if(!groups.has(key))groups.set(key,new Map());
    const rows=groups.get(key);
    if(!rows.has(p.angle))rows.set(p.angle,[]);
    rows.get(p.angle).push(p);
  }
  for(const [key,rows] of groups)btn('proofList',key,()=>showPlate(key,[...rows.values()]));
  el('exitProof').onclick=()=>showPlate();
  el('proofInfo').textContent=groups.size?'每组锁定相机与灯位。原图来自导出时的工程，滑杆只改变实时网格。':'本页未附 Cycles 渲染。可在工作台导出带光照图版的对照。';
}

function setupCardEditor(){
  if(data.attribution){
    el('licenses').hidden=false;
    el('notice').textContent=JSON.stringify(data.attribution.info,null,2)+'\n\n'+data.attribution.license;
    el('licenses').onclick=()=>el('sourceDialog').showModal();
    el('closeLicense').onclick=()=>el('sourceDialog').close();
  }
  let card,image,down=null,base64='';
  const dialog=el('cardDialog'),target=el('cardCanvas'),ctx=target.getContext('2d');
  const point=el('editPoint');
  const markOptions=Object.entries(info.marks);
  for(const [k,p] of markOptions)point.add(new Option(p.label,k));
  for(const [k,p] of Object.entries(data.cameras))el('cardView').add(new Option(p[0],k));
  function message(t){el('cardStatus').textContent=t;}
  function paint(){
    const panel=el('plateWrap');
    const [w,h]=card?.size||[700,790];
    const fit=Math.min((panel.clientWidth-8)/w,(panel.clientHeight-8)/h);
    if(fit<=0)return;
    const zoom=Math.max(1.5,devicePixelRatio)*fit;
    target.width=w*zoom;target.height=h*zoom;
    target.style.width=w*fit+'px';target.style.height=h*fit+'px';
    ctx.scale(zoom,zoom);
    if(!card||!image?.complete||!image.naturalWidth){
      message('先选择原图。文件只在本机处理。');return;
    }
    ctx.drawImage(image,0,0);
    const [x,y,cw,ch]=card.crop;
    ctx.beginPath();ctx.rect(0,0,w,h);ctx.rect(x,y,cw,ch);
    ctx.fillStyle='#061116b8';ctx.fill('evenodd');
    ctx.strokeStyle='#f0d49c';ctx.lineWidth=1.25/fit;ctx.strokeRect(x,y,cw,ch);
    const floor=[0,0];
    for(const [k,[px,py]] of Object.entries(card.points).sort((a,b)=>a[1][1]-b[1][1])){
      ctx.fillStyle=k===point.value?bColor:aColor;
      ctx.beginPath();ctx.arc(px,py,(k===point.value?5:3.6)/fit,0,2*Math.PI);ctx.fill();
      ctx.lineWidth=1/fit;ctx.strokeStyle='#16282b';ctx.stroke();
      const side=px<w/2?0:1,tx=side?w-12/fit:12/fit,ty=Math.max(py,floor[side]+17/fit);
      floor[side]=ty;
      ctx.font=(12/fit)+'px system-ui';ctx.textBaseline='middle';ctx.textAlign=side?'right':'left';
      const label=info.marks[k].label;
      ctx.strokeStyle=ctx.fillStyle;
      ctx.beginPath();ctx.moveTo(px,py);ctx.lineTo(tx+(side?-1:1)*(ctx.measureText(label).width+4/fit),ty);
      ctx.stroke();ctx.strokeStyle='#16282b';ctx.lineWidth=2.6/fit;
      ctx.strokeText(label,tx,ty);ctx.fillText(label,tx,ty);
    }
    for(const option of point.options)option.textContent=(card.points[option.value]?'✓　':'')+info.marks[option.value].label;
    message(Object.keys(card.points).length+' 点 · 裁框 '+card.crop.join(' / '));
  }
  function populate(){
    el('cardName').value=card?.label||'';
    el('cardView').value=card?.view||info.view;
    el('confidence').value=card?.confidence||'unknown';
    for(const key of ['estimate','uncertainty'])el(key).value=card?.[key]?.join(', ')||'';
    image=new Image();
    image.onload=paint;
    if(card)image.src='data:image/'+(card.image.toLowerCase().endsWith('.png')?'png':'jpeg')+';base64,'+base64;
    point.value='crown';down=null;paint();
  }
  function position(e){
    const r=target.getBoundingClientRect();
    return [clamp(Math.round((e.clientX-r.left)/r.width*card.size[0]),0,card.size[0]-1),
            clamp(Math.round((e.clientY-r.top)/r.height*card.size[1]),0,card.size[1]-1)];
  }
  function inside(pt){
    const [x,y,w,h]=card.crop;
    return pt[0]>=x&&pt[1]>=y&&pt[0]<x+w&&pt[1]<y+h;
  }
  target.onpointerdown=e=>{
    if(!card||!image.naturalWidth)return;
    const pos=position(e);
    if(e.shiftKey){down=pos;target.setPointerCapture(e.pointerId);return;}
    if(!inside(pos)){message('该点在裁框外。');return;}
    card.points[point.value]=pos;
    const next=markOptions.find(([k])=>!card.points[k]);
    if(next)point.value=next[0];
    paint();
  };
  target.onpointermove=e=>{
    if(!down)return;
    const [x,y]=position(e);
    card.crop=[Math.min(x,down[0]),Math.min(y,down[1]),Math.abs(x-down[0])+1,Math.abs(y-down[1])+1];
    paint();
  };
  target.onpointerup=target.onpointercancel=()=>{down=null;};
  point.onchange=paint;
  el('uncrop').onclick=()=>{if(card){card.crop=[0,0,...card.size];paint();}};
  el('deletePoint').onclick=()=>{if(card){delete card.points[point.value];paint();}};
  el('cardEditor').onclick=()=>{
    card=info.reference?structuredClone(info.reference):null;
    base64=data.referenceImage||'';
    dialog.showModal();populate();
  };
  new ResizeObserver(()=>{if(dialog.open)paint();}).observe(el('plateWrap'));
  el('closeCard').onclick=()=>dialog.close();
  el('pickImage').onclick=()=>el('imageFile').click();
  el('imageFile').onchange=async e=>{
    const file=e.target.files[0];if(!file)return;
    try{
      if(!file.name.match(/\.(png|jpe?g)$/i))throw Error('只接受 PNG 或 JPEG');
      const digest=await crypto.subtle.digest('SHA-256',await file.arrayBuffer());
      const hash=Array.from(new Uint8Array(digest),x=>x.toString(16).padStart(2,'0')).join('');
      const uri=await new Promise((ok,fail)=>{
        const reader=new FileReader();reader.onload=()=>ok(reader.result);
        reader.onerror=()=>fail(Error('无法读取原图'));reader.readAsDataURL(file);
      });
      const img=new Image();img.src=uri;await img.decode();
      const size=[img.naturalWidth,img.naturalHeight];
      card={image:file.name,label:file.name,size,crop:[0,0,...size],source_sha256:hash,
            view:info.view,confidence:'unknown',estimate:null,uncertainty:null,points:{},targets:{}};
      base64=uri.split(',')[1];populate();
    }catch(error){message(error.message);}
    e.target.value='';
  };
  el('applyCard').onclick=()=>{
    try{
      if(!card||!image.naturalWidth)throw Error('请先载入原图');
      for(const key of ['estimate','uncertainty']){
        const input=el(key).value.trim(),arr=input.split(/[\s,，]+/).map(Number);
        if(input&&(arr.length!==3||arr.some(x=>!Number.isFinite(x)||x>360||x<(key==='estimate'?-360:0))))
          throw Error('角度需三项数值，误差范围须非负');
        card[key]=input?arr:null;
      }
      card.label=el('cardName').value.trim();
      if(!card.label)throw Error('请填写来源说明');
      card.confidence=el('confidence').value;
      card.view=el('cardView').value;
      if(Object.values(card.points).some(p=>!inside(p)))throw Error('有标点位于裁框外。请移点或调整裁框。');
      if(Object.keys(card.points).length>1 && new Set(Object.values(card.points).map(p=>p.join())).size<2)
        throw Error('标点重合，请重新标注。');
      const url=URL.createObjectURL(new Blob([JSON.stringify(card,null,2)+'\n'],{type:'application/json'}));
      const link=document.createElement('a');link.href=url;link.download='reference-card.json';link.click();
      setTimeout(()=>URL.revokeObjectURL(url),4000);
      info.reference=card;info.targets=card.targets;data.referenceImage=base64;
      dialog.close();fitImage=false;pressed(el('align'),false);loadReference();
      selectTab('readout');el('refPanel').open=true;selectView(data.cameras[card.view][0]);
      if(Object.keys(card.points).length>=2)el('align').click();
      toast('参照卡与原图同目录，在 Blender 中载入 JSON。');
    }catch(error){message(error.message);}
  };
}
