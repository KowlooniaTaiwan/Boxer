// Extract face textures for the runtime rig. Source is 8-bit RGBA (noninterlaced).
const fs=require('node:fs'),z=require('node:zlib');
process.chdir(__dirname);
function decode(file){
 const png=fs.readFileSync(file),blocks=[];
 if(png.readUInt32BE(16)!==64||png.readUInt32BE(20)!==64||png[24]!==8||png[25]!==6||png[28])throw Error(file);
 for(let o=8;o<png.length;){
  const size=png.readUInt32BE(o);
  if(png.toString('ascii',o+4,o+8)==='IDAT')blocks.push(png.subarray(o+8,o+8+size));
  o+=12+size;
 }
 const src=z.inflateSync(Buffer.concat(blocks)),out=Buffer.alloc(64*256);
 for(let y=0;y<64;y++)for(let x=0;x<256;x++){
  const i=256*y+x,a=x>=4?out[i-4]:0,b=out[i-256]||0,c=x>=4?out[i-260]||0:0;
  const p=a+b-c,da=Math.abs(p-a),db=Math.abs(p-b),dc=Math.abs(p-c);
  const pred=[0,a,b,(a+b)>>1,da<=db&&da<=dc?a:db<=dc?b:c];
  out[i]=src[y*257+x+1]+pred[src[y*257]];
 }
 return out;
}
const layers=['eyes','iris','mouth'],atlas=layers.map(()=>Buffer.alloc(256*256*4));
const sat=x=>Math.max(0,Math.min(1,x));
const inks=[];
for(let n=0;n<16;n++){
 const src=decode('faces/kd16_clutch_'+String(n).padStart(2,'0')+'.png');
 let iris=0;
 for(let y=0;y<64;y++)for(let x=0;x<64;x++){
  const i=(y*64+x)*4,[r,g,b]=src.subarray(i,i+3);
  const offset=(x+n%4*64+(y+Math.floor(n/4)*64)*256)*4;
  function put(k,r,g,b,a){if(a>0)atlas[k].set([r,g,b,Math.round(255*sat(a))],offset)}
  const open=n<4||n===14;
  const dx=Math.abs(x-(n===2?33:32));
  const center=n===1?24:23;
  if(dx>=7&&dx<=24&&y>=(n<2?16:n<4?18:20)&&y<=(open?30:27)){
   const blue=b>r+7&&dx>=8&&dx<=21;
   const white=r>203&&g>185&&b>175&&b>r-30;
   const hair=r>g*1.62&&g<110&&r>80;
   const dist=Math.hypot((dx-14.5)/10.5,(y-center)/(n<2?8.2:open?6:4.6));
   const mask=sat((1.13-dist)*6);
   if(blue&&open){
    put(1,b,b,b,1);iris++;
   }else if(!hair){
    const alpha=white&&open?1:sat((196-g)/80)*sat((228-r)/66);
    put(0,r,g,b,mask*alpha);
   }
  }
  if(y>=36&&y<=49&&x>=22&&x<=44){
   const dist=Math.hypot((x-33)/10.6,(y-(n<4?44:42))/6.6);
   const white=g>196&&b>163&&r-b<53;
   put(2,r,g,b,sat((1.08-dist)*5)*(white?1:Math.max(sat((190-g)/44),sat((210-r)/60))));
  }
 }
 inks.push(iris);
}
function chunk(name,bytes){
 const raw=Buffer.concat([Buffer.from(name),bytes]),out=Buffer.alloc(raw.length+8);
 out.writeUInt32BE(bytes.length);raw.copy(out,4);out.writeUInt32BE(z.crc32(raw),out.length-4);return out;
}
const result={};
for(const [k,layer] of layers.entries()){
 const h=Buffer.alloc(13);h.writeUInt32BE(256);h.writeUInt32BE(256,4);h[8]=8;h[9]=6;
 const raw=Buffer.alloc(256*1025);for(let i=0;i<256;i++)atlas[k].copy(raw,i*1025+1,i*1024,(i+1)*1024);
 const png=Buffer.concat([Buffer.from('89504e470d0a1a0a','hex'),chunk('IHDR',h),chunk('IDAT',z.deflateSync(raw)),chunk('IEND',Buffer.alloc(0))]);
 fs.writeFileSync('ko-'+layer+'.png',png);result[layer]='data:image/png;base64,'+png.toString('base64');
}
fs.writeFileSync('ko-textures.js','const koTextures='+JSON.stringify(result)+';\n');
console.log('Iris pixels by frame',inks);
