'use strict';
const $=id=>document.getElementById(id), view=$('view'),ctx=view.getContext('2d');
const asset=path=>globalThis.bundledImages?.[path]||path;
const storeKey='boxer-rig-editor-1', undo=[],redo=[], imgs={};
let data=blank(),clip=clips[0],index=0,j=3,model=false,drag=null,clock=null,pan=[0,0],unit=1,ox=0,oy=0;
const key=(i=index)=>clip.id+':'+i;
const current=()=>model?data.ref.pose:data.frames[key()]||data.ref.pose;
function frame(){if(model){data.ref.clip='base';data.ref.index=0;return data.ref.pose}return data.frames[key()]??=clone(data.ref.pose)}
const visible=f=>($('raw').checked&&!model)?{...f,s:1,x:0,y:0}:f;
const say=s=>$('status').textContent=s;
try{const saved=localStorage.getItem(storeKey);if(saved)data=validate(JSON.parse(saved))}catch{say('無法讀取暫存，請匯入 JSON')}
function remember(){
  undo.push(JSON.stringify(data));if(undo.length>50)undo.shift();redo.length=0;
}
function commit(){
  try{localStorage.setItem(storeKey,JSON.stringify(data));say('已暫存於本機')}catch{say('暫存失敗，請匯出 JSON')}
  update();
}
function change(fn){stop();remember();fn();commit()}
function historyStep(from,to){
  stop();if(!from.length)return;
  to.push(JSON.stringify(data));data=JSON.parse(from.pop());commit();
}
$('undo').onclick=()=>historyStep(undo,redo);
$('redo').onclick=()=>historyStep(redo,undo);
function download(d,name){
  const a=document.createElement('a');a.href=URL.createObjectURL(new Blob([JSON.stringify(d,null,2)],{type:'application/json'}));
  a.download=d.character+'-'+name+'.json';a.click();setTimeout(()=>URL.revokeObjectURL(a.href),5000);
}
$('save').onclick=()=>download(data,'calibration');
$('template').onclick=()=>download({...data,character:'基礎拳手',ko:undefined,iris:undefined,kind:'template',frames:{},ref:{clip:'base',index:0,pose:{...data.ref.pose,expression:undefined,face:undefined,source:undefined}}},'template');
$('derive').onclick=()=>{
 const name=prompt('沿用目前母版並清空動作，請先匯出原角色。新拳手名稱：','新拳手')?.trim();
 if(name&&name.length<=40){change(()=>{data={...data,ko:undefined,iris:blank().iris,character:name,frames:{},ref:{clip:'base',index:0,pose:{...clone(data.ref.pose),expression:0,face:undefined,source:undefined}}};model=true})}
};
$('fighter').onchange=e=>{const v=e.target.value.trim();if(v)change(()=>data.character=v);else update()};
$('iris').onchange=e=>change(()=>data.iris=e.target.value);
$('load').onclick=()=>$('file').click();
$('file').onchange=async e=>{
 const f=e.target.files[0];if(!f)return;
 try{
  if(f.size>3000000)throw Error('JSON 過大');
  const d=validate(JSON.parse(await f.text()));
  if(confirm('載入 '+d.character+' 並取代當前工作區？可按復原返回。'))change(()=>{data=d;model=!Object.keys(d.frames).length});
 }catch{say('無法匯入，請檢查 JSON')}finally{e.target.value=''}
};
function options(el,items){items.forEach((s,i)=>el.add(new Option(s,i)))}
options($('joint'),names);options($('basis'),measures.map(m=>m[0]));
const faces={'自然':[1,0,.8],'驚訝':[1.25,-3,5],'專注':[.65,3,.7],'閉眼':[0,0,.8],'咬牙':[.2,3,2.6],'喘氣':[.55,-1,4]};
options($('emotion'),Object.keys(faces));
for(const b of $('tabs').children)b.onclick=()=>{
 const p=b.dataset.panel;
 document.body.dataset.panel=document.body.dataset.panel===p?'':p;
};
function library(){
 const word=$('filter').value.toLowerCase();let last='';$('list').replaceChildren();
 for(const c of clips){
  if(!(c.id+c.name+c.group).includes(word))continue;
  if(last!==c.group){const h=document.createElement('h3');h.textContent=last=c.group;$('list').append(h)}
  const b=document.createElement('button');b.title=c.id;b.dataset.id=c.id;
  b.innerHTML=c.name+'<small>'+c.n+' F</small>';b.onclick=()=>select(c);$('list').append(b);
 }
}
$('filter').oninput=()=>{library();update()};
function select(c){
 $('bones').checked=true;$('dummy').checked=false;
 document.body.dataset.panel='';stop();clip=c;model=false;index=0;pan=[0,0];$('zoom').value=1;
 $('strip').replaceChildren();
 for(let i=0;i<c.n;i++){
   const b=document.createElement('button');b.innerHTML='<canvas width="128" height="176"></canvas><span>'+String(i).padStart(2,'0')+'</span>';
   b.onclick=()=>{stop();go(i)};$('strip').append(b);
 }
 thumbnails();update();
}
$('model').onclick=()=>{document.body.dataset.panel='';stop();model=!model;pan=[0,0];$('zoom').value=1;update()};
function sprite(g,c,i,f){
 const im=imgs[c.id];if(!im?.naturalWidth)return;
 g.drawImage(im,i%4*256,Math.floor(i/4)*352,256,352,128-128*f.s+f.x,176-176*f.s+f.y,256*f.s,352*f.s);
}
function thumbnails(){
 [...$('strip').children].forEach((b,i)=>{
  const g=b.firstChild.getContext('2d');g.setTransform(.5,0,0,.5,0,0);g.clearRect(0,0,256,352);
  sprite(g,clip,i,data.frames[key(i)]||data.ref.pose);
 });
}
function go(i){
 model=false;index=(i+clip.n)%clip.n;update();
 const strip=$('strip'), b=strip.children[index],x=b.getBoundingClientRect().left-strip.getBoundingClientRect().left;
 if(x<0||x+b.offsetWidth>strip.clientWidth)strip.scrollLeft+=x-15;
}
function stop(){clearInterval(clock);clock=null;$('play').textContent='▶ 播放'}
function play(){
 if(clock){stop();return}
 model=false;update();$('play').textContent='Ⅱ 暫停';
 clock=setInterval(()=>go(index+1),1000/parseInt($('fps').value));
}
$('prev').onclick=()=>{stop();go(index-1)};$('next').onclick=()=>{stop();go(index+1)};
$('play').onclick=play;$('fps').onchange=()=>{if(clock){stop();play()}};
$('copy').onclick=()=>change(()=>data.frames[key()]=clone(data.frames[key(index-1)]||data.ref.pose));
$('tween').onclick=()=>{
 const keys=Array.from({length:clip.n},(_,i)=>i).filter(i=>data.frames[key(i)]);
 if(keys.length<2)return say('請先在至少兩格標記關節');
 change(()=>{for(let h=1;h<keys.length;h++){
   const a=keys[h-1],b=keys[h];
   for(let i=a+1;i<b;i++)data.frames[key(i)]=blend(data.frames[key(a)],data.frames[key(b)],(i-a)/(b-a));
 }});
};
$('setref').onclick=()=>{
 const pose=clone(current());delete pose.face;delete pose.source;delete pose.expression;
 if(confirm('將目前姿勢設為比例母版？未調整的格會沿用新母版。'))change(()=>data.ref={clip:clip.id,index,pose});
};
$('fit').onclick=()=>{
 try{const f=fitTo(current(),data.ref.pose,measures[+$('basis').value]);$('raw').checked=false;change(()=>data.frames[key()]=f)}
 catch(e){say(e.message)}
};
$('all').onclick=()=>{
 const {s,x,y}=current();
 if(confirm('覆蓋整段縮放與位移？各格的關節標記會保留。'))change(()=>{
  for(let i=0;i<clip.n;i++)Object.assign(data.frames[key(i)]??=clone(data.ref.pose),{s,x,y});
 });
};
$('clear').onclick=()=>change(()=>Object.assign(frame(),{s:1,x:0,y:0}));
$('reset').onclick=()=>change(()=>{if(model)data.ref=blank().ref;else delete data.frames[key()]});
$('joint').onchange=e=>{j=+e.target.value;update()};
const axes=['X','Y','Z'],round=v=>Math.round(v*100)/100,clamp=(x,m)=>Math.max(-m,Math.min(m,x));
axes.forEach((a,k)=>{
 const l=document.createElement('label');l.innerHTML=a+'<input type="number" min="-1024" max="1024" step="0.5">';
 l.lastChild.onchange=e=>change(()=>frame().points[j][k]=clamp(+e.target.value,1024));$('coords').append(l);
});
const params=[['s','比例 %',25,300,100],['x','移 X',-512,512,1],['y','移 Y',-512,512,1]];
for(const [k,label,min,max,m] of params){
 const l=document.createElement('label');l.append(label);
 for(const type of ['range','number']){
  const el=document.createElement('input');Object.assign(el,{type,min,max,step:0.1});el.setAttribute('aria-label',label);
  let editing=false;
  el.oninput=()=>{
   if(el.value==='')return;
   if(!editing){stop();remember();editing=true}
   $('raw').checked=false;frame()[k]=Math.min(max,Math.max(min,+el.value))/m;
   for(const other of l.children)if(other!==el)other.value=round(current()[k]*m);
   draw();stats();
  };
  el.onchange=()=>{editing=false;commit()};l.append(el);
 }
 $('adjust').append(l);
}
function stats(){
 const f=current(),r=data.ref.pose;
 $('metrics').innerHTML=measures.map(m=>{
  const a=lengthOf(f,m),b=lengthOf(r,m),d=b?100*(a/b-1):NaN;
  return '<div class="measure">'+m[0]+'<span>'+a.toFixed(1)+' / '+b.toFixed(1)+'</span><b class="'+(Math.abs(d)>5?'warn':'')+'">'+(b?(d>0?'+':'')+d.toFixed(1)+'%':'—')+'</b></div>';
 }).join('');
}
function update(){
  syncFace();
  $('bind').disabled=model;
 $('fighter').value=data.character;$('iris').value=data.iris;
 $('undo').disabled=!undo.length;$('redo').disabled=!redo.length;
 $('model').textContent=model?'返回動畫校準':'編輯基礎人偶';
 $('title').textContent=model?'基礎人偶':clip.name;
 $('num').textContent=model?'MASTER':'F'+String(index).padStart(2,'0')+' / '+clip.n;
 $('key').textContent=model?'編輯母版':data.frames[key()]?'◆ 已調整':'母版預設';
 $('ref').textContent=data.ref.clip==='base'?'基礎人偶':data.ref.clip+' · F'+data.ref.index;
 $('joint').value=j;
 [...$('coords').children].forEach((l,k)=>l.lastChild.value=round(current().points[j][k]));
 [...$('adjust').children].forEach((l,i)=>{for(const el of l.children){el.value=round(current()[params[i][0]]*params[i][4]);el.disabled=model}});
 for(const id of ['fit','all','setref','copy','tween','raw','ghost','onion','clear'])$(id).disabled=model;
 $('copy').disabled=model||!index;
 $('reset').textContent=model?'重設母版':'重設本格';
 for(const b of $('list').querySelectorAll('button'))b.classList.toggle('active',!model&&b.dataset.id===clip.id);
 [...$('strip').children].forEach((b,i)=>{b.classList.toggle('active',i===index&&!model);b.classList.toggle('marked',!!data.frames[key(i)])});
 if(!clock)thumbnails();stats();draw();
}



const references=['','ab_exhale_burst','ab_gag_heave','ab_gasp','ab_grit','ab_hollow_gasp','ab_nausea','ab_shock','ab_wheeze_lock','agony','dizzy','teary','winded','live2d/agony','live2d/retch','live2d/shock','live2d/teary'];
options($('source'),['無參考圖','急吐氣','乾嘔','倒吸氣','咬牙','張口吸氣','噁心','驚訝','喘鳴','痛苦','暈眩','含淚','氣喘','Live2D 痛苦','Live2D 乾嘔','Live2D 驚訝','Live2D 含淚']);
const sliders=[['睜眼',0,1.5],['眉斜',-6,6],['嘴形',0,8]].map(([title,min,max])=>{
 const l=document.createElement('label'),input=document.createElement('input');
 Object.assign(input,{type:'range',step:.05,min,max});input.setAttribute('aria-label',title);
 l.append(title,input,document.createElement('output'));$('channels').append(l);
 input.oninput=()=>{input.nextSibling.value=input.value;$('dummy').checked=true;draw()};
 return input;
});
function readFace(){return sliders.map(el=>+el.value)}
function setFace(values){sliders.forEach((el,i)=>{el.value=values[i];el.nextSibling.value=el.value})}
function showReference(){
 const num=+$('source').value,key=references[num],img=$('facepic');if(num>16){img.hidden=false;img.src=asset(libraryFaces[num-1].path);return}img.hidden=!key;
 if(key){const parts=key.split('/'),name=parts.pop();img.src=asset('../assets/sprites/'+(parts.length?'live2d/':'')+'sakura_face_'+name+'.png')}
}
function syncFace(){
 const f=current();$('emotion').value=f.expression||0;
 setFace(f.face||Object.values(faces)[f.expression||0]);
 $('source').value=f.source||0;showReference();
}
$('source').onchange=showReference;
$('emotion').onchange=()=>{setFace(Object.values(faces)[+$('emotion').value]);$('dummy').checked=true;draw()};
$('bind').onclick=()=>{
 const settings={expression:+$('emotion').value,source:+$('source').value,face:readFace()};
 change(()=>Object.assign(frame(),settings));say('已記錄本格表情');
};
