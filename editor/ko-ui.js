'use strict';
const koDialog=document.createElement('dialog');koDialog.id='koStudio';
koDialog.innerHTML=`
<div class="row koBar"><b class="koMark">C</b><strong>抱腹 KO</strong><span>表情分層</span><span class="grow"></span>
<button id="koExport">匯出 JSON</button><button id="koClose">返回骨架 ✕</button></div>
<div class="koWork">
<div class="koRef"><h2>原畫對照 <small id="koIndex"></small></h2><img id="koOriginal" alt="原始表情"><canvas width="256" height="352" id="koFull"></canvas></div>
<div class="koMain"><img id="koMini" alt="原畫"><canvas width="960" height="900" id="koPreview"></canvas>
<div class="koTop"><span id="koState"></span><button id="koView">切到半身</button></div>
<div class="koBottom"><button id="koBefore">◀</button><button class="primary" id="koPlay">▶ 播放</button><button id="koAfter">▶</button>
<select id="koSpeed" aria-label="播放速度"><option value="3">3 fps</option><option selected value="6">6 fps</option><option value="10">10 fps</option></select></div></div>
<div class="koTools"><h2>拳手外觀 <small>全 16 格</small></h2>
<div class="row"><select id="koHair" aria-label="髮型"><option>無髮人偶</option><option>短髮</option><option>雙馬尾</option></select><input type="color" id="koDye" aria-label="髮色"></div>
<div class="row"><label for="koEyeColor">虹膜</label><input type="color" id="koEyeColor"><small id="koVisible"></small></div>
<hr><h2>表情動作 <small id="koCurrent"></small></h2>
<label>眼瞼<select id="koEyes"></select></label>
<label>眉斜<input type="range" min="-6" max="6" id="koBrow"></label>
<label>左右差<input type="range" min="-4" max="4" id="koAsym"></label>
<label>嘴形<select id="koLip"></select></label>
<label>嘴角<input type="range" min="-5" max="5" id="koTilt"></label>
<div class="row"><button id="koRestore">原嘴形</button><button id="koReset">重設本格</button></div>
<hr><div class="row"><button class="primary" id="koSave">儲存 16 格設定</button></div>
<p id="koMsg">逐格調整會保留在試套區。儲存後可用編輯器 JSON 備份。</p>
</div></div>
<div id="koStrip"></div>
<div class="row koBar"><small>← → 切格 · 空白鍵播放</small><span class="grow"></span><select id="koLayer" aria-label="匯出圖層"><option value="all">合成頭像</option><option value="hair">髮型</option><option value="eyes">眼瞼與眼白</option><option value="iris">虹膜</option><option value="brow">眉毛</option><option value="mouth">嘴形</option><option value="skin">臉部底色</option></select><button id="koAtlas">↓ 圖層 PNG</button></div>`;
document.body.append(koDialog);
const koMouths=['原畫','輕閉','抿緊','嘴角下垂','微啟','咬牙'];
const koPhases=['察覺','驚愕','衝擊','緊繃','閉眼','忍耐','咬牙','屏息','緊閉','吐氣','收緊','皺眉','低頭','失衡','微睜','落定'];
function koDefault(i){
 return {eye:i,mouth:i,lip:[1,0,0,2,2,2,5,1,3,0,2,5,3,2,4,1][i],
 brow:[-2,-5,5,4,6,5,6,4,4,5,6,5,4,3,1,-1][i],asym:[0,1,-1,1,-1,1,-2,0,1,-1,1,0,-1,-2,-1,0][i],
 tilt:[0,0,1,-2,0,1,-1,1,0,1,2,0,-1,1,0,0][i]};
}
function koNew(){return {style:0,hair:'#b42c49',iris:data.iris,poses:clutch.map((_,i)=>koDefault(i))}}
let koDraft,koIndex=0,koTimer=null,koBust=false;
const koLabel=i=>'F'+String(i).padStart(2,'0');
const koCanvas=$('koPreview'),koCtx=koCanvas.getContext('2d');
options($('koEyes'),koPhases.map((s,i)=>koLabel(i)+' '+s));options($('koLip'),koMouths);
const koImages=[];
for(let i=0;i<16;i++){
 const btn=document.createElement('button'),im=new Image();
 im.alt='';im.src=asset('faces/kd16_clutch_'+koLabel(i).slice(1)+'.png');
 koImages.push(im);
 btn.append(im,koLabel(i),document.createElement('small'));btn.onclick=()=>{koPause();koGo(i)};
 $('koStrip').append(btn);
}
function koRender(){
 if(!koDraft||!koDialog.open)return;
 const g=koCtx,p=names.map((_,i)=>project(data.ref.pose,i)),a=p[15],b=p[16];
 const u=Math.max(6,Math.hypot(a[0]-b[0],a[1]-b[1]));
 const scale=(koBust?106:koDraft.style===2?162:213)/u;
 g.setTransform(1,0,0,1,0,0);g.clearRect(0,0,960,900);
 g.translate(480,koBust?265:470);g.scale(scale,scale);g.translate(-(a[0]+b[0])/2,-(a[1]+b[1])/2);
 mannequin(g,p,koDraft.poses[koIndex],koDraft);
 const full=$('koFull').getContext('2d');full.clearRect(0,0,256,352);
 sprite(full,clips.find(c=>c.id==='kd16_clutch'),koIndex,{s:1,x:0,y:0});
}
function koGo(n){
 koIndex=(n+16)%16;const f=koDraft.poses[koIndex];
 $('koIndex').textContent=$('koCurrent').textContent=koLabel(koIndex);
 $('koOriginal').src=$('koMini').src=koImages[koIndex].src;
 $('koState').textContent=koLabel(koIndex)+'  ·  '+koPhases[koIndex]+'  /  '+koMouths[f.lip];
 $('koHair').selectedIndex=koDraft.style;$('koDye').value=koDraft.hair;$('koEyeColor').value=koDraft.iris;
 $('koVisible').textContent=(f.eye<4||f.eye===14)?'虹膜可見':'眼瞼遮擋';
 for(const [id,k] of Object.entries(koFields))$(id).value=f[k];
 [...$('koStrip').children].forEach((b,i)=>{
  b.classList.toggle('active',i===koIndex);b.lastChild.textContent=koMouths[koDraft.poses[i].lip];
 });
 const bar=$('koStrip'),tile=bar.children[koIndex];
 const x=tile.getBoundingClientRect().left-bar.getBoundingClientRect().left;
 if(x<0||x+tile.offsetWidth>bar.clientWidth)bar.scrollLeft+=x-8;
 koRender();
}
function koPause(){clearInterval(koTimer);koTimer=null;$('koPlay').textContent='▶ 播放'}
function koToggle(){
 if(koTimer)return koPause();
 $('koPlay').textContent='Ⅱ 暫停';koTimer=setInterval(()=>koGo(koIndex+1),1000/+$('koSpeed').value);
}
const koFields={koEyes:'eye',koLip:'lip',koBrow:'brow',koAsym:'asym',koTilt:'tilt'};
function koDirty(){$('koMsg').textContent='尚未儲存 · 請按「儲存 16 格設定」'}
for(const [id,k] of Object.entries(koFields))$(id).oninput=e=>{
 koPause();koDraft.poses[koIndex][k]=+e.target.value;koDirty();koGo(koIndex);
};
$('koReset').onclick=()=>{koPause();koDraft.poses[koIndex]=koDefault(koIndex);koDirty();koGo(koIndex)};
$('koRestore').onclick=()=>{koPause();Object.assign(koDraft.poses[koIndex],{lip:0,tilt:0});koDirty();koGo(koIndex)};
for(const id of ['koHair','koDye','koEyeColor'])$(id).oninput=()=>{
 Object.assign(koDraft,{style:$('koHair').selectedIndex,hair:$('koDye').value,iris:$('koEyeColor').value});koDirty();koRender();
};
$('koSpeed').onchange=()=>{if(koTimer){koPause();koToggle()}};
$('koView').onclick=()=>{koBust=!koBust;$('koView').textContent=koBust?'切到臉部':'切到半身';koRender()};
$('koPlay').onclick=koToggle;
$('koBefore').onclick=()=>{koPause();koGo(koIndex-1)};
$('koAfter').onclick=()=>{koPause();koGo(koIndex+1)};
koDialog.onkeydown=e=>{
 e.stopPropagation();if(/INPUT|SELECT/.test(e.target.tagName))return;
 if(['ArrowLeft','ArrowRight',' '].includes(e.key)){
  e.preventDefault();if(e.key===' ')koToggle();else{koPause();koGo(koIndex+(e.key==='ArrowLeft'?-1:1))}
 }
};
function koClose(){
 if($('koMsg').textContent.startsWith('尚未')&&!confirm('放棄未儲存的試套調整？'))return;
 koPause();koDialog.close();
}
koDialog.oncancel=e=>{e.preventDefault();koClose()};
$('koClose').onclick=koClose;
$('koSave').onclick=()=>{
 koPause();change(()=>{data.ko=clone(koDraft);data.iris=koDraft.iris});
 $('koMsg').textContent=$('status').textContent+' · 返回後可匯出整份 JSON';
};
$('koExport').onclick=()=>download({...data,ko:koDraft,iris:koDraft.iris},'KO16');
$('koOpen').onclick=()=>{
 stop();koDraft=clone(data.ko||koNew());koDraft.iris=data.iris;
 $('koMsg').textContent='儲存只更新人偶表情設定，保留骨架與原畫。';
 koDialog.showModal();koDialog.scrollTop=0;koGo(clip.id==='kd16_clutch'?index:koIndex);
};
$('koAtlas').onclick=()=>{
 koPause();if(!Object.values(koArt).every(im=>im.naturalWidth))return;const canvas=document.createElement('canvas');canvas.width=canvas.height=1024;
 const g=canvas.getContext('2d'),p=base().points;
 p[15]=[18,24];p[16]=[46,24];p[17]=[33,43];
 koDraft.poses.forEach((f,i)=>{
  g.save();g.translate((i%4)*256+80,Math.floor(i/4)*256+103);g.scale(1.5,1.5);
  koPaint(g,p,f,koDraft,$('koLayer').value);g.restore();
 });
 const a=document.createElement('a');a.href=canvas.toDataURL();a.download='Boxer-KO16-'+$('koLayer').value+'.png';a.click();
};
for(const [key,uri] of Object.entries(koTextures)){
 const im=koArt[key]=new Image();im.onload=()=>{koRender();draw()};im.src=uri;
}
if(location.hash==='#ko'||globalThis.openKoStudio)$('koOpen').click();
