'use strict';
// Coordinates are in source pixels. Viewing direction is -Z, with screen Y down.
const clips = Object.entries({
  '基本動作':{idle8_loop:'待機',guard4_block:'防禦',counter4_strike:'反擊'},
  '出拳':{atk_center_head:'正面・上段',atk_side_head:'側向・上段',atk_center_body:'正面・中段',atk_side_body:'側向・中段'},
  '頭部反應':{head16_hit:'頭部受擊',head_light_hit:'輕擊',head_heavy_turn:'重擊轉頭'},
  '軀幹反應':{ab32_solar:'心窩',ab32_stomach:'胃部',ab32_liver:'肝區',ab32_spleen:'脾區',ab32_navel:'肚臍',ab32_oblique:'側腹',ab32_lower:'下腹'},
  '倒地與起身':{kd16_clutch:'抱腹倒地',kd_ab_flank:'側腹倒地',kd_ab_solar:'心窩倒地',kd_head_dazed:'暈眩倒地',kd_head_side:'側倒',kd_head_back:'後倒',getup_ground:'起身'}
}).flatMap(([group,entries])=>Object.entries(entries).map(([id,name])=>{
  const folder=/^(idle|guard|counter|atk)/.test(id)?'ab16':'ab32';
  const n=id==='kd16_clutch'?16:/^(guard|counter|atk)/.test(id)?4:8;
  return {group,id,name,n,url:'../assets/sprites/'+folder+'_transparent/'+id+'_sheet.png'};
}));
const names=['頭頂','頭部中心','下巴','頸部','胸骨','肚臍','骨盆','畫面左肩','畫面左肘','畫面左拳','畫面右肩','畫面右肘','畫面右拳','畫面左腰','畫面右腰','左眼中心','右眼中心','嘴部中心'];
const edges=[[0,1],[1,2],[2,3],[3,4],[4,5],[5,6],[3,7],[7,8],[8,9],[3,10],[10,11],[11,12],[6,13],[6,14],[7,4],[10,4],[5,13],[5,14]];
const measures=[['肩寬',7,10],['頭高',0,2],['軀幹',3,6],['腰寬',13,14]];
function base(){
  return {points:[[126,90],[126,141],[126,183],[126,191],[126,222],[122,299],[125,319],[82,203],[46,260],[66,190],[171,203],[205,260],[185,190],[85,309],[167,309],[111,149],[142,149],[126,170]].map(([x,y])=>[x,y,0]),s:1,x:0,y:0};
}
const clone=o=>JSON.parse(JSON.stringify(o));
function project(f,i){
  const [x,y,z]=f.points[i];
  return [(x-128)*f.s+128+f.x,(y-176)*f.s+176+f.y,z*f.s];
}
function lengthOf(f,[,i,j]){
  const a=project(f,i), b=project(f,j);
  return Math.hypot(a[0]-b[0],a[1]-b[1]);
}
function fitTo(f,ref,metric){
  const target=project(ref,3), scale=f.s*lengthOf(ref,metric)/lengthOf(f,metric);
  if(!Number.isFinite(scale)||scale<0.25||scale>3) throw Error('請檢查定位點或更換基準，倍率超出 25–300%。');
  const out={...clone(f),s:scale,x:0,y:0},neck=project(out,3);
  out.x=target[0]-neck[0]; out.y=target[1]-neck[1];
  if(Math.max(Math.abs(out.x),Math.abs(out.y))>512)throw Error('對齊位移過大，請檢查頸部。');
  return out;
}
function blend(a,b,t){
  const lerp=(v,w)=>v+(w-v)*t;
  return {points:a.points.map((p,i)=>p.map((v,j)=>lerp(v,b.points[i][j]))),
    ...(a.face?{face:a.face.map((v,i)=>lerp(v,b.face?.[i]??v))}:{}),expression:a.expression||0,s:lerp(a.s,b.s),x:lerp(a.x,b.x),y:lerp(a.y,b.y)};
}
function blank(){
  return {version:1,iris:'#3871ad',character:'基礎拳手',size:[256,352],joints:names.slice(),ref:{clip:'base',index:0,pose:base()},frames:{}};
}
function validate(d){
  function check(ok){if(!ok)throw Error('校準檔格式或數值錯誤，未套用。')}
  const ok=(x,n)=>Number.isFinite(x)&&Math.abs(x)<=n;
  function pose(f){
    check(f&&(f.expression===undefined||(Number.isInteger(f.expression)&&f.expression>=0&&f.expression<6))&&ok(f.s,3)&&f.s>=.25&&ok(f.x,512)&&ok(f.y,512));
    if(f.face!==undefined)check(Array.isArray(f.face)&&f.face.length===3&&f.face.every((v,i)=>ok(v,[1.5,6,8][i])&&(i===1||v>=0)));
    if(f.source!==undefined)check(Number.isInteger(f.source)&&f.source>=0&&f.source<=192);
    check(Array.isArray(f.points)&&f.points.length===names.length&&f.points.every(p=>Array.isArray(p)&&p.length===3&&p.every(x=>ok(x,1024))));
  }
  function validKey(id,i){check(clips.some(c=>c.id===id&&Number.isInteger(i)&&i>=0&&i<c.n))}
  if(d?.kind==='template'){d.iris=blank().iris;delete d.kind}
  check(/^#[0-9a-f]{6}$/i.test(d?.iris)&&d?.version===1&&typeof d.character==='string'&&d.character.trim().length>0&&d.character.length<=40&&JSON.stringify(d.joints)===JSON.stringify(names)&&JSON.stringify(d.size)==='[256,352]');
  if(d.ko!==undefined){
    const k=d.ko,integer=(v,a,b)=>Number.isInteger(v)&&v>=a&&v<=b;
    check(k&&integer(k.style,0,2)&&[k.hair,k.iris].every(v=>typeof v==='string'&&/^#[0-9a-f]{6}$/i.test(v)));
    check(Array.isArray(k.poses)&&k.poses.length===16);
    for(const f of k.poses)check(f&&integer(f.eye,0,15)&&integer(f.mouth,0,15)&&integer(f.lip,0,5)&&integer(f.brow,-6,6)&&integer(f.asym,-4,4)&&integer(f.tilt,-5,5));
  }
  if(d.ref.clip!=='base') validKey(d.ref.clip,d.ref.index);else check(d.ref.index===0);pose(d.ref.pose);
  check(d.frames&&Object.getPrototypeOf(d.frames)===Object.prototype);
  for(const [k,v] of Object.entries(d.frames)){
    const [id,i]=k.split(':');check(k===id+':'+Number(i));validKey(id,Number(i));pose(v);
  }
  return d;
}
if(typeof module!=='undefined')module.exports={clips,base,blank,validate,blend,fitTo,project,lengthOf,measures};
