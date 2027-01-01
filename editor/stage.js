'use strict';
function line(g,a,b,color,w){
 g.beginPath();g.moveTo(...a.slice(0,2));g.lineTo(...b.slice(0,2));g.strokeStyle=color;g.lineWidth=w;g.stroke();
}
function oval(g,p,w,h,c){
 g.fillStyle=c;g.beginPath();g.ellipse(p[0],p[1],w,h,0,0,Math.PI*2);g.fill();
}
function mannequin(g,p,pose,look){
 const dim='#506783',light='#a9c1d3',ink='#152237';
 const s=Math.max(.2,Math.hypot(p[0][0]-p[2][0],p[0][1]-p[2][1])/93);
 g.save();g.lineCap='round';g.lineJoin='round';
 line(g,p[1],p[4],dim,26*s);
 g.beginPath();for(const n of [7,3,10,14,6,13])g.lineTo(p[n][0],p[n][1]);
 g.closePath();g.fillStyle='#708aa6';g.fill();g.strokeStyle=dim;g.lineWidth=13*s;g.stroke();
 line(g,p[13],p[14],dim,16*s);
 for(const i of [7,10]){
  line(g,p[i],p[i+1],dim,24*s);line(g,p[i+1],p[i+2],light,21*s);
  oval(g,p[i+2],17*s,21*s,'#435876');
 }
 if(pose){koPaint(g,p,pose,look);g.restore();return}
 g.save();g.translate(p[1][0],p[1][1]);g.rotate(Math.atan2(p[2][1]-p[0][1],p[2][0]-p[0][0])-Math.PI/2);
 oval(g,[0,0],35*s,46*s,light);g.restore();
 const [open,brow,mouth]=readFace();
 for(const i of [15,16]){
  const [x,y]=p[i],d=i===15?1:-1;
  g.save();g.translate(x,y);g.scale(s,s);
  line(g,[-8,-10-d*brow],[8,-10+d*brow],ink,2.2);
  if(open){
   oval(g,[0,0],8,5*open,'#fff');g.clip();oval(g,[0,0],4.8,5.5,data.iris);oval(g,[0,0],2.4,3,ink);oval(g,[-1,-2],1,1,'white');
  }else line(g,[-6,0],[6,0],ink,1.8);
  g.restore();
 }
 oval(g,p[17],7*s,mouth*s,ink);
 if($('emotion').value==='4'&&mouth>1)oval(g,p[17],6*s,1.5*s,'white');
 g.restore();
}
function skeleton(g,p,u,ghost=false){
 g.save();
 const col=ghost?'#ffbb69':'#6affd5';
 for(const [a,b] of edges){
  line(g,p[a],p[b],'#091323aa',4/u);line(g,p[a],p[b],col,1.6/u);
 }
 p.forEach((v,k)=>{
  const active=!ghost&&k===j,r=active?6:4;
  oval(g,v,(r+1.6)/u,(r+1.6)/u,'#0b1722');
  oval(g,v,r/u,r/u,active?'#ffb548':k>=15&&!ghost?'#fff':col);
 });
 g.restore();
}
function draw(){
 const w=view.clientWidth,h=view.clientHeight,d=devicePixelRatio||1;
 if(!w||!h)return;
 if(view.width!==Math.round(w*d)||view.height!==Math.round(h*d)){view.width=w*d;view.height=h*d}
 unit=Math.min((w-24)/256,(h-24)/352)*+$('zoom').value;
 ox=w/2-128*unit+pan[0];oy=h/2-176*unit+pan[1];
 ctx.setTransform(d,0,0,d,0,0);ctx.clearRect(0,0,w,h);
 ctx.translate(ox,oy);ctx.scale(unit,unit);
 for(let x=-512;x<=768;x+=32)line(ctx,[x,-384],[x,736],x===128?'#5d728e':'#37485966',1/unit);
 for(let y=-384;y<=736;y+=32)line(ctx,[-512,y],[768,y],'#37485966',1/unit);
 ctx.strokeStyle='#71829b';ctx.strokeRect(0,0,256,352);
 const f=visible(current()),p=names.map((_,i)=>project(f,i));
 if(!model){
  if($('onion').checked&&index){ctx.globalAlpha=.32;sprite(ctx,clip,index-1,visible(data.frames[key(index-1)]||data.ref.pose))}
  ctx.globalAlpha=$('dummy').checked?.22:1;sprite(ctx,clip,index,f);ctx.globalAlpha=1;
 }
 const rig=!model&&data.ko&&clip.id==='kd16_clutch'&&!$('overlay').checked;
 if(model||$('dummy').checked)mannequin(ctx,p,rig?data.ko.poses[index]:null,rig?{...data.ko,iris:data.iris}:null);
 const source=libraryFaces[+$('source').value-1];
 if($('overlay').checked&&source?.id==='kd16_clutch'&&imgs.kd16_clutch?.naturalWidth)placeFace(ctx,imgs.kd16_clutch,source.frame,p);
 if(!model&&$('ghost').checked){
  const r=data.ref,c=clips.find(c=>c.id===r.clip);
  ctx.globalAlpha=.36;if(c)sprite(ctx,c,r.index,r.pose);
  ctx.globalAlpha=.85;skeleton(ctx,names.map((_,i)=>project(r.pose,i)),unit,true);ctx.globalAlpha=1;
 }
 if($('bones').checked)skeleton(ctx,p,unit);
 const g=$('side').getContext('2d');g.setTransform(1,0,0,1,0,0);g.clearRect(0,0,220,300);
 const k=Math.min(.83,97/Math.max(1,...p.map(a=>Math.abs(a[2]))));
 line(g,[110,0],[110,300],'#39465c',2);
 skeleton(g,p.map(a=>[110+a[2]*k,150+(a[1]-176)*k]),.65);
}
for(const id of ['bones','ghost','raw','onion','dummy','zoom','overlay'])$(id).onchange=draw;
function pos(e){
 const b=view.getBoundingClientRect();return [(e.clientX-b.left-ox)/unit,(e.clientY-b.top-oy)/unit];
}
view.oncontextmenu=e=>e.preventDefault();
view.ondblclick=()=>{pan=[0,0];draw()};
view.onpointerdown=e=>{
 stop();view.focus();const [x,y]=pos(e),f=visible(current());
 const distances=names.map((_,i)=>{const q=project(f,i);return Math.hypot(x-q[0],y-q[1])*unit});
 const min=Math.min(...distances);
 const move=e.button!==0||min>13||!$('bones').checked;
 if(!move){j=distances.indexOf(min);update()}
 drag={move,x:e.clientX,y:e.clientY,pan:[...pan],p:[...f.points[j]],s:f.s,changed:false};
 view.setPointerCapture(e.pointerId);
};
view.onpointermove=e=>{
 if(!drag)return;
 const dx=e.clientX-drag.x,dy=e.clientY-drag.y;
 if(drag.move){pan=[drag.pan[0]+dx,drag.pan[1]+dy];draw();return}
 if(!drag.changed){if(Math.hypot(dx,dy)<1)return;remember();drag.changed=true}
 const f=frame();
 f.points[j]=[clamp(drag.p[0]+dx/unit/drag.s,1024),clamp(drag.p[1]+dy/unit/drag.s,1024),drag.p[2]];
 if(model){data.ref.clip='base';data.ref.index=0}
 update();
};
view.onlostpointercapture=view.onpointercancel=view.onpointerup=()=>{
 const changed=drag?.changed;drag=null;if(changed)commit();
};
document.addEventListener('keydown',e=>{
 if(/INPUT|SELECT|TEXTAREA/.test(e.target.tagName)||drag)return;
 const k=e.key.toLowerCase();
 if(e.ctrlKey||e.metaKey){
  if(k==='z'||k==='y'){e.preventDefault();$(e.shiftKey||k==='y'?'redo':'undo').click()}return;
 }
 if(k===' '){e.preventDefault();play()}
 if(k==='arrowright'||k==='arrowleft'){e.preventDefault();$(k==='arrowright'?'next':'prev').click()}
 if(e.target===view&&['w','a','s','d'].includes(k)){
  const axis='ad'.includes(k)?0:1;
  change(()=>{const p=frame().points[j];p[axis]=clamp(p[axis]+('wa'.includes(k)?-1:1)*(e.shiftKey?5:1),1024)});
 }
});
for(const c of clips){
 const im=imgs[c.id]=new Image();
 im.onload=()=>{
  if(im.naturalWidth!==1024||im.naturalHeight!==352*c.n/4)say('圖集尺寸不符 '+c.id);
  if(c===clip)thumbnails();draw();if(c.id==="kd16_clutch"&&typeof koRender==="function")koRender();
 };
 im.onerror=()=>say('無法載入 '+c.id);im.src=asset(c.url);
}
new ResizeObserver(draw).observe(view);
library();select(clip);
