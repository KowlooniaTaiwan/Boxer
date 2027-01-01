'use strict';
const moods=['自然','驚訝','專注','閉眼','咬牙','張口','恍惚'];
const libraryFaces=references.slice(1).map((file,k)=>{
 const parts=file.split('/'),leaf=parts.pop();
 return {id:'legacy',name:$('source').options[k+1].text,path:'../assets/sprites/'+(parts.length?'live2d/':'')+'sakura_face_'+leaf+'.png',size:parts.length?267:360,tag:[5,5,5,4,5,6,1,5,3,6,6,5,3,5,1,6][k]};
});
const label=i=>'F'+String(i).padStart(2,'0');
let number=0;
for(const c of clips)for(let frame=0;frame<c.n;frame++){
 const name=c.name+' '+label(frame);
 libraryFaces.push({id:c.id,name,frame,path:'faces/'+c.id+'_'+label(frame).slice(1)+'.png',size:cuts[number][2]||72,tag:+tags[number]});
 $('source').add(new Option(name,libraryFaces.length));number++;
}
const stars=new Set();
try{for(const n of JSON.parse(localStorage.getItem('boxer-favorites')||'[]'))stars.add(n)}catch{}
let choice=16+112,starred=false;
$('action').add(new Option('全部動作',''));
$('action').add(new Option('獨立表情圖','legacy'));
for(const c of clips)$('action').add(new Option(c.name,c.id));
$('mood').add(new Option('全部表情',''));options($('mood'),moods);
function inspect(n){
 choice=n;const item=libraryFaces[n];
 for(const b of $('cards').children)b.classList.toggle('active',+b.dataset.n===n);
 $('detail').src=$('download').href=asset(item.path);$('download').download=item.path.split('/').pop();
 $('desc').textContent=item.name;
 $('meta').textContent=moods[item.tag]+' · '+item.size+' px 寬 · '+item.id;
 $('star').textContent=stars.has(n)?'★ 已收藏':'☆ 收藏';
 $('locate').disabled=item.id==='legacy';
 $('use').textContent=model?'預覽人偶表情':'套用到 '+clip.name+' '+label(index);
 const ko=item.id==='kd16_clutch';
 $('instructions').textContent=(ko?'抱腹 KO 可勾選「試貼」檢視原臉。':'套用人偶參數與原圖參考，保留角色眼色。')+(item.size<50?' 遠景低解析度。':'')+(['kd_head_side','head_heavy_turn','kd_ab_flank'].includes(item.id)?' 側轉或傾斜，請核對角度。':'')+(item.id==='guard4_block'?' 局部有拳套遮擋。':'');
}
function showCards(){
 const a=$('action').value,t=$('mood').value,grid=$('cards');grid.replaceChildren();
 $('favorites').textContent=starred?'★ 收藏':'☆ 收藏';
 let first=-1,found=false;
 libraryFaces.forEach((item,n)=>{
  if((a&&a!==item.id)||(t!==''&&+t!==item.tag)||(starred&&!stars.has(n)))return;
  if(first<0)first=n;if(n===choice)found=true;
  const b=document.createElement('button');b.dataset.n=n;b.title=item.name+' · '+moods[item.tag];
  const im=new Image();im.src=asset(item.path);im.loading='lazy';im.alt='';
  b.append(im,(stars.has(n)?'★ ':'')+item.name);b.onclick=()=>inspect(n);grid.append(b);
 });
 $('count').textContent=grid.childElementCount+' / '+libraryFaces.length;
 $('inspect').hidden=first<0;
 if(first>=0)inspect(found?choice:first);
 else grid.textContent='目前沒有符合的表情';
}
function browseOnly(id){
 starred=false;$('action').value=id;$('mood').value='';showCards();$('cards').scrollTop=0;
}
$('browse').onclick=()=>{$('gallery').showModal();browseOnly('kd16_clutch')};
$('close').onclick=()=>$('gallery').close();
$('ko').onclick=()=>browseOnly('kd16_clutch');
$('everything').onclick=()=>browseOnly('');
$('favorites').onclick=()=>{starred=!starred;$('action').value='';$('mood').value='';showCards()};
$('action').onchange=$('mood').onchange=showCards;
$('star').onclick=()=>{
 if(stars.has(choice))stars.delete(choice);else stars.add(choice);
 try{localStorage.setItem('boxer-favorites',JSON.stringify([...stars]))}catch{say('收藏僅保留本次工作階段')}
 showCards();
};
$('locate').onclick=()=>{
 const item=libraryFaces[choice];$('gallery').close();
 select(clips.find(c=>c.id===item.id));go(item.frame);
};
$('use').onclick=()=>{
 const item=libraryFaces[choice],ko=item.id==='kd16_clutch'?clutch[item.frame]:null;
 const exp=ko?ko[8]:[0,1,2,3,4,5,5][item.tag],params=ko?ko.slice(5,8):item.tag===6?[.4,-1,1.4]:Object.values(faces)[exp];
 $('gallery').close();document.body.dataset.panel='';$('dummy').checked=true;$('bones').checked=false;
 $('source').value=choice+1;$('emotion').value=exp;setFace(params);showReference();
 $('facelib').open=true;
 if(!model)$('bind').click();else draw();
};
$('browse').addEventListener('click',stop);
$('gallery').onkeydown=e=>e.stopPropagation();
