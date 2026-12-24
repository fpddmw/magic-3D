'use strict';
// All plates are real renders. A cell is a rectangular crop of one local WebP.
// Its last column in atlas.js always points to the unmarked original.
const $ = selector => document.querySelector(selector);
const view = $('#view'), reader = $('#reader'), guide = $('#help');
const shop = '../../../../../../../../tools/asset_pipeline/old_sea_world/c2/wardrobe/fibula/';
const local = '../../../../../../../../.local/old_sea_characters/dress/fibula/';
const own = (o, k, end = Object.keys(o)[0]) => Object.hasOwn(o, k) ? k : end;
const pick = (a, k) => a.includes(k) ? k : a[0];
const link = (href, label, active = false) => `<a class="option${active ? ' active' : ''}"${active ? ' aria-current="true"' : ''} href="#${href}">${label}</a>`;
const tabs = (map, to, selected) => Object.keys(map).map(k => link(to(k), map[k], k === selected)).join('');
const jump = (href, label, button = false) => `<a href="${href}"${button ? ' class="action"' : ''}>${label}</a>`;
const title = (part, heading, controls = '') => `<div class="title"><div><small>${part}</small><h1>${heading}</h1></div><div class="tools">${controls}</div></div>`;
const note = (text, ...links) => `<div class="footnote"><p>${text}</p><div>${links.join('')}</div></div>`;
const select = (pairs, current, label) => `<select aria-label="${label}">${pairs.map(([v,t])=>`<option value="${v}" ${v===current?'selected':''}>${t}</option>`).join('')}</select>`;
const degree = a => {
  const [yaw,pitch] = String(a).split('_');
  return yaw+'°'+(pitch ? (+pitch>0?' 俯看 ':' 仰看 ')+Math.abs(+pitch)+'°' : '');
};
const number = f => String(f).padStart(3,'0');
const pages = {comparison:'01　左肩与开袖', reference:'02　原画正背', work:'03　扣下与发梢', fibre:'04　撤饰对照',
  white:'05　白泥撤层', transfer:'06　高低模', rework:'07　单褶重雕', trial:'08　三次试穿',
  travel:'09　走跑起停', light:'10　换光', bake:'11　UV 与烘焙', traces:'12　演进节选', staff:'13　法杖与披角',eight:'14　全身八向',weak:'15　遮挡与转身'};
const finishMenu = {'light/light/3':'四种光','strip/fore/3':'逐项撤回','tone/ear/3':'正光演进','tone/day-pin/10':'暖光演进','aa/first':'试走与精看'};
const processMenu = {'trail/C07/45':'逐版看形','remove/pin/45':'白泥拆层','proof/jewel/4':'高低模','alter/45':'重雕一褶',
  'bake/Ground':'图集','fit/face/296':'扣下修正','rod/edge/211':'杖侧遮挡','touch/211':'提速前后'};
const rows8 = angles.slice(0,24).filter((a,i)=>!(i%3));
const trip = {'walk':'走跑起停','pair':'同机位对照','back':'背披与里口','clasp':'扣面与发束','plain':'运动中撤饰','dawn':'三种光同帧','other':'反向起跑','turn':'整圈转台','desk':'窗口实录'};
const study = {front:'正面',back:'背面',aegis:'斜前',tier:'斜后',buckle:'左肩',hand:'袖角',lining:'里口',west:'肩前发束',bend:'背发',length:'背披',small:'全身正面',return:'全身背面',overlap:'发与杖',locks:'遮挡',volume:'斜披',opening:'开袖'};
const chapter = name => ['home','ring','film','pages'].includes(name) ? name : (Object.keys(finishMenu).some(k=>k.split('/')[0]===name)?'light':'trail');
let row = [], onArrow = null, currentFrame = 0, speed = 1, current = '', scenes = null;

function plate(key) {
  if(key.startsWith('c0-'))return ['plates/'+key+'.webp',0,0,1,1,379,574,'../../../c0/approved/dress.png'];
  const [page,x,y,c,r,w,h,src]=atlas[key];
  return ['atlas/'+page,x,y,c,r,w,h,local+src];
}
function sheet(key,label) {
  const [url,x,y,c,r,w,h]=plate(key);
  return `<span class="sheet" style="--x:${-x*100}%;--y:${-y*100}%;--w:${c*100}%;--h:${r*100}%;--r:${w}/${h}"><img src="${url}" alt="${label}" draggable="false" decoding="async"></span>`;
}
function rack(...items) {
  row=items;
  const ratio = Math.min(...items.map(([k])=>plate(k)[5]/plate(k)[6]));
  return `<div class="rack ${items.length===3?'three':'two'}" style="--cols:${items.length};--ratio:${ratio}">`+items.map(([key,label,info=''],i)=>
   `<figure><button type="button" aria-label="放大${label}" class="plate" data-image="${i}">${sheet(key,label)}</button><figcaption><b>${label}</b><small>${info}</small></figcaption></figure>`
  ).join('')+'</div>';
}
function ruler(opts, key, to, label=degree, ticks=[], text='选择方向'){
  const i=Math.max(opts.indexOf(key),0);
  const next=d=>to(opts[(i+d+opts.length)%opts.length]);
  scenes={opts,to};
  onArrow=d=>go(next(d));
  const shortcuts=ticks.map(v=>link(to(v),label(v),key===v)).join('');
  return `<div class="ruler">${link(next(-1),'←')}<input type="range" min="0" max="${opts.length-1}" value="${i}" aria-label="${text}"><output>${label(opts[i])}</output>${link(next(1),'→')}${shortcuts?'<div class="tools">'+shortcuts+'</div>':''}</div>`;
}
function overview(k){
  k=own(study,k);
  const ref=k==='front'||k==='back', photo=ref?(k==='front'?'vision':'fall'):k;
  const aux=Object.keys(study).slice(4);
  const controls=tabs({front:'正面',back:'背面',aegis:'斜前',tier:'斜后'},a=>'home/'+a,k)+
   select([['','换到局部'],...aux.map(a=>['home/'+a,study[a]])],'home/'+k,'更多机位');
  const labels=ref?[['c0-'+k,'C0 原画','方向参考']]:[];
  labels.push(['gallery-s3/'+photo,'S3 运动白模','上一阶段'],['gallery/'+photo,'本次局部成品','Godot  ·  暖天光']);
  const list=Object.keys(study);
  onArrow=d=>go('home/'+list[(list.indexOf(k)+list.length+d)%list.length]);
  return '<section class="hero">'+title('旧海之下　  /　  女法师　  03',ref?'左肩与开袖':study[k],controls)+rack(...labels)+
   note(ref?(k==='front'?'先看肩扣下的短褶怎样接入长褶，再看织边向袖里翻回。原画抬颏，右两张使用同一 05 待机、机位和光。脸、里衫和腰以下保留白模。':'原画的下缘更松。实机仍沿 S3 的轮廓，从发尾下方找过肩长披的斜线。点图放大，可以在相同位置左右切换。'):'两张均为实机。点一张放大，按左右键在相同位置切换。角色左肩在正面画面右侧。',
   jump('#ring/warm/'+(k==='back'?'180':'45'),'从这里环看'),jump('#film/walk/0','看连续动作　→',true))+'</section>';
}
function ring(kind,arg) {
  const names={warm:'待机',base:'白模',f231:'快跑',f296:'跑弯',f434:'停步','warm-body':'全身','base-body':'全身白模'};
  const k=own(names,kind),whole=k.includes('body'),moving=k[0]==='f';
  const opts=whole?rows8:angles;
  const a=pick(opts,arg);
  const desc=moving?'正光　·　F '+k.slice(1):k.startsWith('base')?'正光　·　素面':'暖天光';
  let caption='左拖或按左右键转看，点图放大。前 24 格绕一周，最后 8 格从上方和低处看。';
  if(whole)caption='同角度看整身的明暗主次。头模、法杖、腰带和裙子保留运动白模的材质。';
  if(moving)caption+= k==='f231'?' 抬臂时能看到袖头经过扣前。': k==='f296'?' 看斜下方的袖口和左肩，铜圈这一处改过三次。':' 看停步时的背披与发梢。';
  const selectTabs=tabs(names,v=>'ring/'+v+'/'+(v.includes('body')&&!rows8.includes(a)?'0':a),k);
  return title('同机位　/　'+desc,'绕到肩后',selectTabs)+
    ruler(opts,a,v=>'ring/'+k+'/'+v,degree,whole?[]:['0','45','135','180','225','315','105_26','30_-22'])+
    rack([(whole?k.replace('-body','-s3-body'):k+'-s3')+'/'+a,'S3 运动白模',degree(a)],[k+'/'+a,k.startsWith('base')?'本次白模':'局部成品',degree(a)])+
    note(caption,jump('#strip/back/9','撤发看肩背'),jump('#film/pair/'+(moving?k.slice(1):'0'),'比较连续动作',true));
}
function light(key,id){
  const parts={light:'肩前',metal:'日轮',inner:'开袖',strand:'发梢',back:'背披'};
  const lamps={'3':'暖天光','0':'正光','1':'侧光','2':'逆光'};
  const k=own(parts,key),i=own(lamps,id,'3');
  const steps=['0','1','2','3'];
  onArrow=d=>go('light/'+k+'/'+steps[(+i+4+d)%4]);
  return title('3.3　/　同一待机与灯位','撤饰后看布面',tabs(parts,p=>'light/'+p+'/'+i,k))+
    '<div class="ruler"><div class="tools">'+tabs(lamps,p=>'light/'+k+'/'+p,i)+'</div></div>'+
    rack([`lights/${i}plain-${k}`,'撤金线与浮雕',lamps[i]],[`lights/${i}all-${k}`,'完整局部',lamps[i]])+
    note('两边保留相同的铜座、织带、止口和布面。先看主褶是否还在，再看散发、里侧折口和金线的光有没有分开。',jump('#strip/pin/4','取下整枚扣'),jump('#film/dawn/231','在三种光下看动作',true));
}
function strip(key,value){
  const parts={fore:'斜披',pin:'扣面',band:'袖口',back:'发与背披'};
  const modes=['原样','撤金线','只留扣座','撤饰','整扣取下','关法线','素面','分片','收散发','撤发','还原'];
  const a=own(parts,key),b=Object.keys(modes).includes(value)?value:'3';
  const chosen=Object.fromEntries(modes.slice(1).map((s,i)=>[String(i+1),s]));
  return title('3.3　/　正光','逐项撤回',tabs(parts,k=>'strip/'+k+'/'+b,a))+
    '<div class="ruler"><div class="tools">'+tabs(chosen,v=>'strip/'+a+'/'+v,b)+'</div></div>'+
    rack([`strip/k0-${a}`,'原样','A01'],[`strip/k${b}-${a}`,modes[b],'A01'])+
    note(['相同版本。','金线关闭，织带还在。','卸下日轮，保留卷边浅座和布上的双线。','去掉金线和浮雕，仍留浅座。','整扣和金线都撤去，检查下面的布片。','撤去烘焙的法线。里口与扣瓣仍由几何成形。','同一游戏面只看白模。','逐片区分肩端、袖口和背披。','收起两组新做的细发，原有发型保留。','拿开发束看背披与短肩披。','经过全部开关回到最初样式。'][b]+' 这里只改显示，布的支点与承托不变。',jump('#remove/pin/0','回到高模检查'));
}
function tone(key,val){
  const warm=(key||'').startsWith('day-');
  const parts=warm?{'day-front':'正面','day-back':'背面','day-curl':'头发','day-band':'织带','day-pin':'日轮'}:
    {front:'正面',back:'背面',fore:'斜披',arm:'开袖',ear:'头发'};
  const opts=warm?['7','8','9','10','11']:['1','2','3','4','5','6','8','9','10','11'];
  const b=pick(opts,val),a=own(parts,key);
  const text=['','第一版的刻线大多同样亮，布读起来像绒面。','单调发丝和灯光的亮度。','减弱绒感，金线却近似平贴。','让两道线沿弧长穿插，补长短笔。','重新分开肩前的卷束。','把薄披与布里的受光分开。','初次加暖色逆光，背披与扣面容易冲淡。','压暗铜底，补短笔。横向细线在阴面太亮。','拾光修正后意外导致金线失色。','纠正材料系数的处理顺序。','最后的暖天光不加辉光。'];
  const tag=x=>'Light '+String(x).padStart(2,'0');
  return title('3.3　/　'+(warm?'暖天光':'正光'),'试色的经过',tabs(parts,p=>'tone/'+p+'/'+b,a))+
    ruler(opts,b,v=>'tone/'+a+'/'+v,tag,[],'试色版本')+
    rack(['tint/'+b+'-'+a,tag(b),'当时的试穿'],['tint/11-'+a,'送评版','Light 11'])+
    note(text[b]+' 两张机位相同。这里的试穿、织物、发束与灯光随版本演进。',jump('history.md#finish','看版本说明'));
}
function aa(n){
  const tags={first:'待机',t296:'转身',v3:'扣边',v5:'耳侧'};
  const k=own(tags,n);
  return title('窗口　/　原始 1920 × 1080','检视采样',tabs(tags,x=>'aa/'+x,k))+
    rack(['aa/Y2-'+k,'试走','2× MSAA'],['aa/Y4-'+k,'精看','4× MSAA'])+
    note('切换到相同时刻和机位，点开放大后看发丝与金属圈的斜边。两边均使用同一套贴图与动作。影片中仅窗口实录为 2×。',jump('README.md#cost','帧时与显存'),jump('#film/desk/0','窗口实录',true));
}
const trialNotes={
  S3:'沿用 20-sweep 的 781 定姿。', A01:'从扣下排开五道褶，腋下出现长暗缝。',A02:'调整领边和袖头，侧面还有交错。',A03:'先排穿着次序，再给压合面留位置。',A04:'加入扣座、卷口和浅浮雕。',
  B01:'前披、背披和双袖各自排褶。肘前有硬棱。',B02:'让肘褶提前展开。',B03:'收持杖侧肩头，留出短披。',B04:'加折边和织带，内折尾端反穿。',B05:'收窄尖角的内折。',B06:'加密面，复查袖山与里衫。',B07:'沿折率收口，搭接处仍有冒尖。',B08:'让短披的上缘收在肩下。',
  C01:'用原始引导圈恢复局部发束的高截面。',C02:'按披布实际表面把卷发理到肩外。',C03:'补散发，几处起点悬空。',C04:'发根回到大卷内部并共用权重。',C05:'去掉扣心重合采样。',C05R:'只挑起前披的一道褶，另存副本。',C06:'回高模摊开两处尖峰，保留扣下短褶。',C06R:'从 C06 再试一次局部挑褶。',C07:'保留肩上段，肩前第五束提前收梢，分成三绺。',D03:'首份能试穿的游戏面。扣心退回。',D04:'重取扣面的侧壁和圆盘。',D04R:'首轮单独重雕的游戏面。',D05:'加密扣边，保持翻口的第一圈。',D05R:'沿更新后的对应取出同一道褶。',D06:'重烘五片布，接回 S3 运动。',D06R:'沿 D06 的对应只改 E1 一岛。',D07:'用 C07 重取发束，其余游戏面不改。'
};
const lineage={S3:'A01',C05:'C04',C06:'C05',C07:'C06',D03:'C04',D04:'D03',D04R:'D04',D05:'D04',D05R:'D05',D06:'D05',D06R:'D06',D07:'D06'};
function trail(key,id) {
  const k=own(trialNotes,key,'C07'), i=editions.indexOf(k),a=pick(angles,id);
  const prior=lineage[k]||editions[i-1];
  const list=editions.map(t=>['trail/'+t+'/'+a,t]);
  const at=n=>'trail/'+editions[(i+n+editions.length)%editions.length]+'/'+a;
  const ctrl=link(at(-1),'← 前一版')+select(list,'trail/'+k+'/'+a,'阶段版本')+link(at(1),'后一版 →');
  return title('3.1 至 3.2　/　Blender 工作台　·　781','逐版看形',ctrl)+
    ruler(angles,a,v=>'trail/'+k+'/'+v,degree,['0','45','90','135','180','225','270','315'])+
    rack(['trail/'+prior+'-'+a,prior,degree(a)],['trail/'+k+'-'+a,k,degree(a)])+
    note(trialNotes[k]+(k==='S3'?' 左图为第一次收拢，右图为白模来源。':' 左图选相邻可比版本，实际来源见逐版记录。D01、D02 未成面，R 为另存的挑褶。'),jump('history.md','逐版记录'),jump(k==='S3'?local+'../stride/edits/20-sweep/edit.blend':local+'bench/'+k+'/edit.blend','781 原件 ↗'));
}
const craft={upper:'半身',bust:'肩背',edge:'袖角',jewel:'日轮',pin:'扣下',roll:'翻口',over:'后发',curl:'前发',fore_rake:'侧光前披',bust_rake:'侧光肩背'};
function proof(key,id){
  const k=own(craft,key),opts=proofs[k],a=pick(opts,id);
  const modes=Object.keys(craft).map(p=>['proof/'+p+'/'+proofs[p][0],craft[p]]);
  return title('3.2　/　Blender　·　781','高模与游戏面',select(modes,'proof/'+k+'/'+opts[0],'部位'))+
    ruler(opts,a,v=>'proof/'+k+'/'+v,degree,opts.length<9?opts:[])+
    rack(['high/'+k+'-'+a,'高模','C07'],['low/'+k+'-'+a,'游戏面','D07'],['normal/'+k+'-'+a,'烘回雕刻法线','D07'])+
    note('同光比较。开口、翻折与扣座由几何保留。法线只加在布面和日轮上，发束依靠实际截面。点开后可以在同位置切换。',jump('#alter/45','单褶重雕'),jump('#bake/Woven','看烘焙'));
}
const off={bare:['扣下受力','fore_bald_nakedpin','撤发与整扣'],pin:['日轮','pin_simple','撤浮雕','pin_nakedpin','整扣取下'],edge:['袖角','edge_nocord','撤折边'],upper:['肩背','upper_bald','撤发','upper_isolate','只留披、袖与扣'],
  base:['主褶','bust_base','撤布面增量'],root:['原发','bust_root','原发束'],bound:['散发','bust_bound','收起新散发'],sleeve:['开袖','bust_nosleeve','撤开袖']};
function removeLayer(key,id){
  const k=own(off,key),o=off[k];
  const p=k==='bare'?'fore':k==='upper'||k==='pin'||k==='edge'?k:'bust';
  const opts=proofs[o[1]].filter(a=>(p==='fore'?proofs.fore_rake:proofs[p]).includes(a)),a=pick(opts,id);
  const buttons=tabs(Object.fromEntries(Object.entries(off).map(([k,v])=>[k,v[0]])),v=>'remove/'+v+'/'+a,k);
  const targets=[['subtract/'+o[1]+'-'+a,o[2],degree(a)]];
  if(o[3])targets.unshift(['subtract/'+o[3]+'-'+a,o[4],degree(a)]);
  return title('3.1　/　白泥　·　781','单独看这一层',buttons)+ruler(opts,a,b=>'remove/'+k+'/'+b,degree,opts)+
    rack(...targets,['high/'+p+'-'+a,'完整高模',degree(a)])+
    note(k==='base'?'这里只撤布面的形态键，独立折边还停在完成面上。复做时一并取下，改完重新折回。':'沿用同一份 781 工程。这里检查遮挡和贴合，撤下部件不会令布重新落下。',jump('#proof/'+(p==='fore'?'fore_rake':p)+'/'+a,'看游戏面'));
}
function alter(id,key){
  const opts=['0','45','330'],a=pick(opts,id);
  const versions={both:'重雕前后',high:'高模',low:'游戏面',normal:'烘回法线'};
  const k=own(versions,key),prefix=k==='high'?'C06':'D06',lay=k==='normal'?'fore_normal_rake':'fore_rake';
  const images=k==='both'?
    rack(['alter/C06-'+a+'-fore_rake','原高模','C06'],['alter/C06R-'+a+'-fore_rake','单褶重雕','C06R'],['alter/D06R-'+a+'-fore_normal_rake','重取游戏面与法线','D06R']):
    rack(['alter/'+prefix+'-'+a+'-'+lay,'原稿',prefix],['alter/'+prefix+'R-'+a+'-'+lay,'单褶重雕',prefix+'R']);
  return title('3.2　/　另存一份 781','挑高一道褶',tabs(versions,t=>'alter/'+a+'/'+t,k))+ruler(opts,a,v=>'alter/'+v+'/'+k,degree,opts)+images+
    note('看扣下朝右腰去的窄褶。只在 781 的 E1 挑高约一厘米，沿原逐片关系再取面。其余衣片和扣面烘焙岛不变。这个改动没有穿进正稿。',jump('#pages/rework','看原游戏面'));
}
function bake(key) {
  const kinds={Ground:'底色',Mask:'工艺遮罩',Sculpt:'雕刻法线',Woven:'织纹法线',Brushwork:'笔路',Emphasis:'褶面'};
  const k=own(kinds,key);
  return title('3.2 至 3.3　/　六个独立区域','前披、后披、双袖与日轮',tabs(kinds,v=>'bake/'+v,k))+
    rack(['baking/'+k,kinds[k],'4096 × 4096 原图的缩览'],['gallery/buckle','肩前实机','暖天光'])+
    note('上方是两只开袖，右边长条是背披。下方依次为前披、短肩披和日轮。里口、扣座和发束按各自截面处理。',jump('#pages/bake','完整图版与 UV'),jump(local+'palettes/Tint06/'+k+'.png','本机 4K 原图 ↗'));
}
function fit(key,n){
  const parts={face:'正扣',under:'仰看',oblique:'斜前',crown:'斜上'},k=own(parts,key);
  const opts = '74 153 207 231 294 295 296 297 298 300 305'.split(' '),a=pick(opts,n||'296');
  return title('3.2 回修　/　同帧同灯','扣下的三次试穿',tabs(parts,t=>'fit/'+t+'/'+a,k))+
    ruler(opts,a,b=>'fit/'+k+'/'+b,v=>'F '+number(v),['74','231','295','296','297','300'],'动作帧')+
    rack(...['08','09','10'].map((id,j)=>['relief/'+id+'-'+k+'-'+a,['原支撑','加固定缝','沿纸样重分'][j],'Fit0'+(j+3)]))+
    note('先看 231 的抬臂遮挡，再看转弯 296 帧的铜圈右下方。中间一版闭合缺口，却在附近留下尖折。右侧沿用原支点，只改扣下左袖的权重。',jump('#ring/f296/30_-22','低看跑弯'),jump('#film/clasp/'+a,'看前后动作',true));
}
function rod(key,n){
  const tags={axis:'侧后',edge:'长披下缘',tongue:'沿杆看',staff:'持杖侧','split-edge':'分片'},k=own(tags,key);
  const opts=['140','165','211','296','341'],a=pick(opts,n||'211');
  return title('3.3　/　杖侧遮挡','看杖杆经过哪里',tabs(tags,v=>'rod/'+v+'/'+a,k))+
    ruler(opts,a,v=>'rod/'+k+'/'+v,v=>'F '+number(v),opts,'动作帧')+
    rack(['rod/ContactS3-'+k+'-'+a,'S3 运动白模','F '+number(a)],['rod/Contact-'+k+'-'+a,'本次看样','F '+number(a)])+
    note('看第 211 帧。持杖侧开袖会挡住杖杆，背披下缘与杖杆更贴近。看似相交时，可以换到沿杆方向和分片看。',jump('#pages/staff','四向图版'),jump('#film/back/'+a,'看连续动作',true));
}
function touch(n){
  const opts=['209','210','211','212','213','215','313'],a=pick(opts,n||'211');
  return title('3.3　/　杖侧遮挡','提速前后')+
    ruler(opts,a,v=>'touch/'+v,v=>'F '+number(v),opts,'动作帧')+
    rack(['rod/Contact-edge-'+a,'看背披下缘','F '+number(a)],['rod/Contact-tongue-'+a,'沿杖杆回望','F '+number(a)])+
    note('两台相机拍同一时刻。提速时 209 至 213 帧连续，215 已经进入快跑。第 313 帧是转弯后的对照。',jump('#rod/edge/211','对照 S3'),jump('#film/back/'+a,'看连续动作',true));
}
const dials={dawn:'肩前',pearl:'肩前撤饰',dusk:'披背',linen:'披背撤饰'};
const films={
  dawn:['Walk','从左到右 · 正光、侧光、逆光','三列用同一个机位。灯固定在场地中，人物在弯中转过光源。'],
  dusk:['Walk','从左到右 · 正光、侧光、逆光','背后的同一时刻。看后颈发梢、长披侧边和袖子的交叠。'],
  pearl:['Walk','从左到右 · 正光、侧光、逆光','三列均撤去金线和日轮，保留扣座。看转弯时的主褶。'],
  linen:['Walk','从左到右 · 正光、侧光、逆光','背披撤金线和日轮。领口、布面、织边和折返仍在。'],
  walk:['Walk','侧面全身与斜前肩袖','左边从侧面看脚、杆与裙，右边跟着胸廓看袖头、肩扣和发梢。'],
  pair:['Walk','S3 与本次局部成品','左为上一阶段，右为这次看样。相机、光位、逐帧输入及身体动作相同。'],
  back:['Walk','斜后与低角度','左边看发束松开时的背披，右边从低处追双线，看松开的袖口有没有厚度。'],
  clasp:['Walk','肩扣与持杖侧发梢','左边跟左肩，右边看发束离开肩前。杖杆经过时保留实际遮挡。'],
  plain:['Walk','撤金线与浮雕','左边只留扣座和织边，右边为局部成品。撤饰时不重算动作。'],
  other:['Waltz','另一组输入与侧光','提落杖、左脚起跑、先右转后左转、收步后回身再走。左边固定朝向，右边随身转。'],
  turn:['Round','全身与半身','相机每帧绕 1.5°，角色停在 A01 首帧。灯没有跟着相机转。'],
  desk:['Visit','Godot 窗口实时读回','试走入口，2× 抗锯齿。脚本在实际播放中换机位、撤饰再还原，记录窗口时间。保留停顿，读回本身也占用时间。']
};
const cues={
  Walk:[[0,'待机'],[42,'提杖'],[74,'迈步'],[153,'慢跑'],[211,'杖侧'],[231,'举臂'],[296,'转弯'],[434,'收步'],[468,'落杖']],
  Waltz:[[0,'待机'],[53,'左脚起跑'],[112,'快跑'],[141,'右转'],[183,'左转'],[212,'收跑'],[264,'回身'],[345,'停步']],
  Round:rows8.map(k=>[+k/1.5,k+'°']),
  Visit:[[0,'待机'],[84,'扣面'],[119,'撤饰'],[153,'还原'],[178,'里口'],[269,'提速'],[344,'后发'],[420,'前发'],[480,'落杖']]
};
function cinema(key,id){
  const k=own(films,key),[seq,angle,word]=films[k],data=takes[seq],last=data.keys.length-1;
  currentFrame=Math.min(last,Math.max(0,parseInt(id)||0));
  const lightFilm=Object.hasOwn(dials,k);
  return title('3.3　/　Godot 4.5.1　·　Metal',lightFilm?'三种光同帧':trip[k],'<span class="subtitle">'+angle+'　/　30 帧每秒</span>')+
    `<div class="screens">
     <div class="player ${lightFilm?'three-light':''}">
      ${lightFilm?'<div class="tools">'+Object.entries(dials).map(([code,t])=>`<a data-film="${code}" class="option ${code===k?'active':''}" href="#film/${code}/${currentFrame}">${t}</a>`).join('')+'</div>':''}
      <video playsinline muted aria-label="点按画面播放或暂停" preload="auto" poster="film/${k}.jpg" src="film/${k}.mp4"></video>
      <input aria-label="拖动选择动作帧" id="scrub" type="range" min="0" max="${last}" value="${currentFrame}">
      <div class="transport"><div class="tools">
        <button data-step="-1" aria-label="上一帧">←</button>
        <button class="action" id="play">播放</button>
        <button data-step="1" aria-label="下一帧">→</button>
        <button id="speed" aria-label="倍速">${speed}×</button><button id="expand">全屏</button>
      </div><output id="stamp"></output></div>
      <div class="cues">${cues[seq].map(([f,t])=>`<button data-cue="${f}">${t}</button>`).join('')}</div>
     </div>
     <div class="reels">${Object.entries(trip).map(([code,text])=>`<a href="#film/${code}/0" data-film="${code}" class="${code===(lightFilm?'dawn':k)?'active':''}"><img src="film/${code}.jpg" alt=""><span><b>${text}</b><small>${(takes[films[code][0]].keys.length/30).toFixed(2)} 秒</small></span></a>`).join('')}</div>
    </div>`+
    note(word+(seq==='Walk'?' 前六组可同帧切换，空格播停，左右键逐帧。':seq!=='Visit'?' 本段使用独立时间线。':''),
      jump('film/'+k+'.mp4','单开影片 ↗'),seq==='Walk'?jump('#fit/face/296','看扣下修正'):jump('#film/walk/0','回到原步序'));
}
function projector(code,play){
  const k=own(films,code),[seq]=films[k],data=takes[seq],v=$('video'),last=data.keys.length-1;
  const mark=()=>{
    const [i,n]=data.keys[currentFrame];
    $('#scrub').value=currentFrame;
    $('#scrub').setAttribute('aria-valuetext','第 '+currentFrame+' 帧 '+data.names[i]);
    $('#stamp').textContent=`F ${number(currentFrame)} / ${last}　${seq==='Round'?degree(currentFrame*1.5):data.names[i]+' · '+n}`;
    document.querySelectorAll('[data-film]').forEach(a=>{
      a.href=`#film/${a.dataset.film}/${films[a.dataset.film][0]===seq?currentFrame:0}`;
    });
  };
  const live=()=>{
    if(!v.isConnected)return;
    if(!v.paused&&!v.seeking){currentFrame=Math.min(last,Math.floor(30*v.currentTime+.0001));mark();}
    if(!v.paused)requestAnimationFrame(live);
  };
  const sync=()=>{if(v.isConnected)history.replaceState(null,'','#film/'+k+'/'+currentFrame)};
  function seek(frame){
    v.pause();
    currentFrame=Math.min(last,Math.max(0,frame));
    v.currentTime=(currentFrame+.25)/30;
    mark();sync();
  }
  onArrow=d=>seek(currentFrame+d);
  $('#play').onclick=()=>v.paused?v.play():v.pause();
  $('#scrub').oninput=e=>seek(+e.target.value);
  v.onclick=()=>{if(!v.controls)$('#play').click()};
  $('#expand').onclick=async()=>{
    if(v.requestFullscreen){
      try{await v.requestFullscreen();v.controls=true;return}catch{}
    }
    if(v.webkitEnterFullscreen){v.webkitEnterFullscreen();return}
    window.open(v.src,'_blank','noopener');
  };
  v.onfullscreenchange=()=>{v.controls=document.fullscreenElement===v};
  v.onplay=()=>{$('#play').textContent='暂停';live()};
  v.onpause=()=>{
    if(!v.isConnected)return;
    $('#play').textContent='播放';
    if(!v.seeking){currentFrame=Math.min(last,Math.floor(v.currentTime*30+.0001));mark();sync();}
  };
  v.onseeked=()=>{
    if(!v.isConnected)return;
    currentFrame=Math.min(last,Math.floor(v.currentTime*30+.0001));mark();sync();
  };
  v.onended=()=>{currentFrame=last;mark();sync()};
  $('#speed').onclick=()=>{speed=speed===1?.5:speed===.5?.25:1;v.playbackRate=speed;$('#speed').textContent=speed+'×'};
  document.querySelectorAll('[data-step]').forEach(b=>b.onclick=()=>onArrow(+b.dataset.step));
  document.querySelectorAll('[data-cue]').forEach(b=>b.onclick=()=>seek(+b.dataset.cue));
  document.querySelectorAll('[data-film]').forEach(a=>a.onclick=event=>{
    if(event.metaKey||event.ctrlKey)return;
    event.preventDefault();
    const next=a.dataset.film;
    if(next===k)return;
    change('film/'+next+'/'+(films[next][0]===seq?currentFrame:0),!v.paused);
  });
  v.playbackRate=speed;
  mark();
  const loaded=()=>{
    if(!v.isConnected)return;
    if(currentFrame)v.currentTime=(currentFrame+.25)/30;
    if(play)v.play().catch(()=>{});
  };
  if(v.readyState>=1)loaded();else v.onloadedmetadata=loaded;
}
function printRoom(key) {
  const k=own(pages,key),opts=Object.keys(pages);
  onArrow=d=>go('pages/'+opts[(opts.indexOf(k)+d+opts.length)%opts.length]);
  return title('图版　/　15 张','同机位对照',jump('plates/'+k+'.jpg','单开高清图 ↗'))+
    `<div class="pages"><div class="tools">${tabs(pages,p=>'pages/'+p,k)}</div><a target="_blank" href="plates/${k}.jpg"><img class="board" src="plates/${k}.jpg" alt="${pages[k]}"></a></div>`;
}
const sections={home:overview,ring,film:cinema,light,strip,tone,aa,proof,trail,remove:removeLayer,alter,bake,fit,rod,touch,pages:printRoom};
let zoomAt=0, scale=1, point=[.5,.5],press=null;
function enlarge(index,reset=false){
  if(reset){scale=1;point=[.5,.5];}
  zoomAt=(index+row.length)%row.length;
  const [key,caption,meta]=row[zoomAt], [, , , , ,w,h,raw]=plate(key);
  if(!reader.open)reader.showModal();
  reader.querySelector('strong').textContent=caption+(meta?'　·　'+meta:'');
  reader.querySelector('a').href=raw;
  const box=$('.pan');
  box.innerHTML=sheet(key,caption);
  const ratio=Math.min(box.clientWidth/w,box.clientHeight/h)*scale;
  const art=box.firstChild;
  art.style.width=Math.floor(w*ratio)+'px';
  art.style.top=Math.max(0,Math.floor((box.clientHeight-h*ratio)/2))+'px';
  box.classList.toggle('full',scale>1);
  $('[data-zoom]').textContent=scale===1?'放大':'还原';
  box.scrollLeft=box.scrollWidth*point[0]-box.clientWidth/2;
  box.scrollTop=box.scrollHeight*point[1]-box.clientHeight/2;
}
function switchZoom(e){
  if(scale===1&&e){
    const r=$('.pan .sheet').getBoundingClientRect();
    point=[(e.clientX-r.x)/r.width,(e.clientY-r.y)/r.height];
  } else point=[.5,.5];
  scale=scale===1?2:1;
  enlarge(zoomAt);
}
const pan=$('.pan');
pan.addEventListener('scroll',()=>{if(scale>1)point=[(pan.scrollLeft+pan.clientWidth/2)/pan.scrollWidth,(pan.scrollTop+pan.clientHeight/2)/pan.scrollHeight]});
pan.addEventListener('click',switchZoom);
$('[data-zoom]').onclick=()=>switchZoom();
document.querySelectorAll('[data-go]').forEach(b=>b.onclick=()=>enlarge(zoomAt+Number(b.dataset.go)));
document.querySelectorAll('[data-close]').forEach(b=>b.onclick=()=>b.closest('dialog').close());
window.addEventListener('resize',()=>{if(reader.open)enlarge(zoomAt)});
$('#guide').onclick=()=>{if($('video'))$('video').pause();guide.showModal()};
$('.launch').href=shop+'View.command';
$('.manual').href=shop+'README.md';
document.querySelectorAll('[data-run]').forEach(b=>b.onclick=()=>{
  const loc=location.protocol==='file:'?decodeURIComponent(new URL($('.launch').href).pathname):shop.slice(24)+'View.command';
  $('#copy code').textContent="'"+loc.replaceAll("'","'\\''")+"'"+b.dataset.run;
  document.querySelectorAll('[data-run]').forEach(other=>other.classList.toggle('active',b===other));
  $('#copy button').textContent='复制';
});
$('[data-run]').click();
$('#copy button').onclick=async()=>{
  const box=$('#copy code');
  try{await navigator.clipboard.writeText(box.textContent);$('#copy button').textContent='已复制'}
  catch{const r=document.createRange();r.selectNodeContents(box);getSelection().removeAllRanges();getSelection().addRange(r);$('#copy button').textContent='⌘ C'}
};
function go(page){location.hash=page}
function change(hash, play=false){
  history.replaceState(null,'','#'+hash);
  render(play);
}
function render(play=false){
  const [route,k,n]=location.hash.slice(1).split('/');
  const id=own(sections,route),path=chapter(id);
  const reset=path!==current;
  current=path;
  if(reader.open)reader.close();
  onArrow=null;scenes=null;row=[];
  const sub=path==='light'?finishMenu:path==='trail'?processMenu:null;
  let menu='';
  if(sub){
    const active=Object.keys(sub).find(ref=>ref.split('/')[0]===id&&(id!=='tone'||(k||'').startsWith('day-')===ref.includes('day-')));
    menu='<div class="subnav">'+tabs(sub,key=>key,active)+'</div>';
  }
  if($('video'))$('video').pause();
  view.innerHTML=menu+sections[id](k,n);
  document.querySelectorAll('nav a').forEach(a=>a.classList.toggle('active',a.hash==='#'+path||a.hash.startsWith('#'+path+'/')));
  if(id==='film')projector(k,play);
  document.querySelectorAll('select').forEach(p=>p.onchange=()=>{if(p.value)go(p.value)});
  const slider=$('.ruler input');
  if(slider){
    const s=scenes;
    slider.oninput=()=>{
      // Retain the native slider while the images change under a finger.
      const a=s.opts[slider.value];
      const temp=document.createElement('div');
      const h=s.to(a),[next,...params]=h.split('/');
      temp.innerHTML=sections[next](...params);
      history.replaceState(null,'','#'+h);
      for(const sel of ['.title','.rack','.footnote','.ruler output','.ruler .tools']){
        if($(sel)&&temp.querySelector(sel))$(sel).replaceWith(temp.querySelector(sel));
      }
      const buttons=document.querySelectorAll('.ruler > a');
      temp.querySelectorAll('.ruler > a').forEach((e,i)=>buttons[i].href=e.href);
      document.querySelectorAll('select').forEach(p=>p.onchange=()=>{if(p.value)go(p.value)});
    };
  }
  if(reset)window.scrollTo(0,0);
}
view.addEventListener('pointerdown',e=>{press=e.target.closest('.plate')?[e.clientX,e.clientY]:null});
view.addEventListener('pointerup',e=>{
  if(!press)return;
  const [x,y]=press;
  if(Math.abs(e.clientX-x)>38&&Math.abs(e.clientY-y)<50&&onArrow){
    press=false;onArrow(e.clientX<x?1:-1);
  }
});
view.addEventListener('click',e=>{
  const target=e.target.closest('[data-image]');
  if(target&&press!==false)enlarge(+target.dataset.image,true);
  press=null;
});
document.addEventListener('keydown',e=>{
  if(e.ctrlKey||e.altKey||e.metaKey||guide.open||document.fullscreenElement)return;
  if(e.key==='ArrowLeft'||e.key==='ArrowRight'){
    const d=e.key==='ArrowRight'?1:-1;
    if(reader.open)enlarge(zoomAt+d);
    else if(!['INPUT','SELECT'].includes(e.target.tagName)&&onArrow)onArrow(d);
    else return;
    e.preventDefault();
  }
  if(e.key===' '&&$('video')&&!reader.open){e.preventDefault();$('#play').click()}
});
window.addEventListener('hashchange',()=>render());
render();



