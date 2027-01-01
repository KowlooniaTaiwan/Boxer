'use strict';
// Face coordinates: eye line y=24, eyes x=18,46, mouth (33,43).
const koArt={},koTint=document.createElement('canvas');
koTint.width=koTint.height=256;
let lastColor='';
function koRecolor(hex){
 if(!koArt.iris?.naturalWidth||hex===lastColor)return;
 const g=koTint.getContext('2d',{willReadFrequently:true});
 g.clearRect(0,0,256,256);g.drawImage(koArt.iris,0,0);
 const img=g.getImageData(0,0,256,256),a=img.data;
 const rgb=hex.slice(1).match(/../g).map(c=>parseInt(c,16));
 for(let i=0;i<a.length;i+=4)if(a[i+3]){
  const l=a[i]/255;
  for(let k=0;k<3;k++)a[i+k]=l<.7?rgb[k]*l/.7:rgb[k]+(255-rgb[k])*(l-.7)/.3;
 }
 g.putImageData(img,0,0);lastColor=hex;
}
function koPaint(g,p,pose,look,only='all'){
 const a=p[15],b=p[16],m=p[17],cx=(a[0]+b[0])/2,cy=(a[1]+b[1])/2;
 const ux=(b[0]-a[0])/28,uy=(b[1]-a[1])/28;
 const vx=(m[0]-cx-ux)/19,vy=(m[1]-cy-uy)/19;
 if(ux*vy-uy*vx<.04||Math.hypot(ux,uy)>5||Math.hypot(vx,vy)>5)return;
 g.save();g.transform(ux,uy,vx,vy,cx-32*ux-24*vx,cy-32*uy-24*vy);
 const show=k=>only==='all'||only===k;
 const ink='#442531',dark='#211c30';
 function path(d,fill,stroke,w=.7){
  const shape=new Path2D(d);
  if(fill){g.fillStyle=fill;g.fill(shape)}
  if(stroke){g.strokeStyle=stroke;g.lineWidth=w;g.stroke(shape)}
 }
 function grad(x,y,end,colors){
  const gr=g.createLinearGradient(x,y,x,end);colors.forEach((c,i)=>gr.addColorStop(i/(colors.length-1),c));return gr;
 }
 function pair(fn){for(const q of [1,-1]){g.save();if(q===-1){g.translate(64,0);g.scale(-1,1)}fn(q);g.restore()}}
 function texture(im,n){
  if(!im?.width)return;
  g.drawImage(im,64*(n%4),64*Math.floor(n/4),64,64,0,0,64,64);
 }
 const hair=look.style!==0,h=look.hair;
 const hairPaint=grad(0,-28,44,[h,'#ffffff',h,h,'#291c34']);
 g.lineJoin='round';g.lineCap='round';
 if(show('hair')&&hair){
  if(look.style===2)pair(()=>{
   path('M6 -12 Q-9 -33 -19 -7 C-27 15 -48 13 -46 39 Q-43 30 -37 29 Q-43 40 -35 51 C-37 33 -7 28 2 8Z',h,dark);
   path('M-8 -14 C-15 17 -41 19 -39 39 C-33 28 -13 28 -4 5Z','#220e375e');
   path('M-11 -11 Q-22 13 -36 16 Q-20 12 -11 -11','#ffffff73');
   path('M-3 -15 L5 -8 L0 -1 L-8 -9Z','#ffd17b',ink);
  });
  path('M2 40 C-11 -9 1 -27 31 -28 C65 -29 72 1 63 40 L56 34 L49 43 L11 43Z',h,dark);
 }
 if(show('skin')||(only==='hair'&&hair)){
  if(only==='hair')g.globalCompositeOperation='destination-out';
  pair(()=>{oval(g,[4,29],4.6,7,'#edb09c');oval(g,[4,29],2,4,'#cc817a')});
  path('M32 -20 C10 -20 0 -5 3 23 Q5 39 12 43 Q27 55 32 55 Q37 55 52 43 Q59 39 61 23 C64 -5 54 -20 32 -20Z',grad(0,-14,54,['#f5c09e','#ffe5cf','#ffdfc9','#ffd5ba']),ink,.78);
 }
 if(show('skin')){
  pair(()=>{
   const blush=g.createRadialGradient(15,31,0,15,31,12);
   blush.addColorStop(0,'#ff5e6266');blush.addColorStop(1,'#ff765000');oval(g,[15,31],12,8,blush);
  });
  path('M31 32 L30 34 L32 35',null,'#b87066',.65);
  path('M33 33 L34 34',null,'#fffaf0',1);
 }
 g.globalCompositeOperation='source-over';
 if(show('brow')){
  pair(q=>{
   const y=pose.brow+(q===1?pose.asym:0);
   g.save();g.translate(17,14+Math.max(0,y)*.22);g.rotate(y*.063);
   path('M-10 1 Q-6 -3 1 -1 L10 0 Q11 2 8 2 L-1 .2 Q-6 -1 -10 1Z',ink);
   path('M-6 4 Q0 2 7 4',null,'#bf746499',.54);g.restore();
  });
 }
 if(show('eyes')){
  texture(koArt.eyes,pose.eye);
  // Reinforce the original low-resolution contours at portrait scale.
  pair(q=>{
   const f=pose.eye;
   g.save();g.translate(0,q===1?.35:-.35);
   if(f<2)path('M10 24 Q12 14 21 18 L24 21 Q15 15 10 24',dark);
   else if(f<4)path('M9 22 Q12 17 20 20 L24 22 Q16 19 9 22',dark);
   else if(f===14)path('M10 23 Q14 21 24 23 L22 24 Q14 23 10 23',dark);
   else {
    const rise=[3,4,4,1,4,4,3,3,4,3,1,1][f-4];
    path('M10 23 Q16 '+(23-rise)+' 23 25 Q16 '+(26-rise)+' 10 23',dark);
    path('M12 24 L9 22 M13 23 L11 21',null,ink,.55);
   }
   g.restore();
  });
 }
 if(show('iris')){koRecolor(look.iris);texture(koTint,pose.eye)}
 if(show('mouth')){
  g.save();g.translate(33,43);g.rotate(pose.tilt*.035);
  if(pose.lip===0){g.translate(-33,-43);texture(koArt.mouth,pose.mouth)}
  if(pose.lip===1){
   path('M-6 0 Q-3 -1 0 -.3 Q3 -1 6 .2',null,ink,.95);
   path('M-2 2 Q0 2.6 2 2',null,'#fff3db',.85);
  }
  if(pose.lip===2){
   path('M-8 1 Q-7 -1 -4 -.6 Q0 -.3 4 -.9 Q7 -1 8 .8',null,ink,1.3);
   path('M-4 1.6 Q0 2.5 4 1.5',null,'#b6645e',.66);
   path('M-9 0 L-9 2 M9 -1 L9 1',null,'#cb8072',.7);
  }
  if(pose.lip===3){
   path('M-6 1.2 Q-1 -2.6 6 1.4',null,ink,1.15);
   path('M-2 2 Q0 2.4 2 2',null,'#fff7e2',.9);
  }
  if(pose.lip===4){
   path('M-7 1 Q0 -2.7 7 -.3 Q5 1 2 1 Q-2 .4 -7 1Z','#743344',ink,.74);
  }
  if(pose.lip===5){
   path('M-8 -.3 Q-6 -2 -1 -1.5 Q4 -2 8 -1 L7 2 Q0 1 -7 2Z','#fff7ec',ink,1.1);
   path('M-6 .4 L5 0',null,'#b79086',.55);
  }
  g.restore();
 }
 if(show('hair')&&hair){
  path('M2 33 C-10 -1 2 -27 31 -27 Q70 -27 62 34 L54 8 L51 11 Q42 6 39 0 Q40 6 43 9 Q31 5 26 -3 Q27 3 30 7 Q17 4 14 1 L12 8 L9 7Z',h,dark,.7);
  g.save();g.globalAlpha=.18;path('M1 9 Q6 -26 31 -26 Q61 -26 63 10 Q45 -4 30 -4 Q16 -4 1 9Z',hairPaint);g.restore();
  path('M7 -5 Q18 -25 34 -23 M18 -2 Q16 -14 30 -22 M40 -18 Q55 -9 55 10 M23 -15 Q24 0 37 8',null,'#28072866',.95);
  path('M8 -5 Q18 -14 24 -12 L19 -9 L21 -9 L12 -6Z M34 -13 L40 -12 L38 -10 L48 -8 Q43 -13 34 -13','#ffffff57');
  pair(()=>path('M3 2 Q0 26 9 41 Q6 17 12 7 L8 12Z',h,dark,.45));
 }
 g.restore();
}
