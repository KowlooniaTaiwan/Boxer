'use strict';
// F00–F15, measured in each 256x352 tile, not inferred from transparent bounds.
// [eye midpoint X,Y, half eye distance, mouth X,Y, eye openness, brow, mouth, preset]
const clutch=[
 [121,141,14,122,162,1.24,-2,4,1],
 [122,145,14,123,166,1.2,-2,4.5,1],
 [116,144,14,118,165,.72,4,2.6,4],
 [121,143,14,122,163,.67,4,2,4],
 [122,145,14,124,164,0,4,2.5,4],
 [122,151,14,123,170,0,4,4,5],
 [123,153,14,124,172,0,4,2.6,4],
 [122,155,14,123,174,.12,3,2,4],
 [122,146,14,124,165,0,4,2.3,4],
 [122,152,14,123,172,0,4,4.2,5],
 [123,155,14,124,174,0,4,2.3,4],
 [122,159,14,123,177,0,4,2.5,4],
 [121,159,14,123,178,0,4,2,4],
 [119,178,14,121,196,0,3,4.1,5],
 [118,194,14,120,212,.25,3,2.5,4],
 [117,227,14,119,244,.08,2,1.8,4]
];
function cropFace(g,img,i){
 const [x,y]=clutch[i];
 g.drawImage(img,(i%4)*256+x-30,Math.floor(i/4)*352+y-17,60,50,0,0,60,50);
}
// Map the two eyes and mouth independently of the target's hair and costume.
function placeFace(g,img,i,p){
 const [x,y,half,mx,my]=clutch[i],a=p[15],b=p[16],m=p[17];
 const ux=(b[0]-a[0])/(2*half),uy=(b[1]-a[1])/(2*half);
 const cx=(a[0]+b[0])/2,cy=(a[1]+b[1])/2;
 const vx=(m[0]-cx-ux*(mx-x))/(my-y),vy=(m[1]-cy-uy*(mx-x))/(my-y);
 if(ux*vy-uy*vx<.04||Math.hypot(ux,uy)>5||Math.hypot(vx,vy)>5)return;
 g.save();g.transform(ux,uy,vx,vy,cx-30*ux-17*vx,cy-30*uy-17*vy);
 g.beginPath();g.ellipse(30,23,25,22,0,0,2*Math.PI);g.clip();cropFace(g,img,i);g.restore();
}
if(typeof module!=='undefined')module.exports={clutch,placeFace};
