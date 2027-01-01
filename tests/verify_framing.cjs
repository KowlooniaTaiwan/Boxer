/* Run with node tests/verify_framing.cjs from project root. No browser required. */
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const template = fs.readFileSync('scripts/tools/demo_live2d_template.html','utf8').replaceAll('\r','');
const html = fs.readFileSync('demo/index.html','utf8').replaceAll('\r','');
const section = (start,end) => {
  const a=template.indexOf(start), b=template.indexOf(end,a+1);
  assert(a>=0 && b>a);
  const src=template.slice(a,b);
  assert(html.includes(src),'rebuild demo/index.html from the updated template');
  return src;
};
const {fit, apply, uv, projectBody, bodyWeight, profiles, torsoSamples, stages, attacks} = vm.runInNewContext(
  'const SAK_W=256,SAK_H=352;'+
  section('  const KD16_FRAME_MS','  function resolveKnockdownSpec')+
  section('  const OPP_ATTACKS','  function startOppAttack')+
  section('  const framing =','  const imageKeys').replace('return {fit,apply','return {profiles,torsoSamples,fit,apply')+
  '({...framing,stages:KD_PROFILES,attacks:OPP_ATTACKS})');
const close=(a,b)=>assert(Math.abs(a-b)<1e-6,a+' != '+b);
const ref={left:0,top:0,w:256,h:352};
for(const [key,[width,eye]] of Object.entries(profiles)){
  const p=key==='getup_ground'?1:0;
  for(const mirror of [false,true]){
    const r=apply(ref,fit(key,mirror,p));
    if(!torsoSamples[key])close(r.w/r.h,256/352);
    if(!torsoSamples[key])close(r.w/256*width,76);
    close(r.top+eye*r.h/352,149);
    for(const [u,v] of [[.5,.42],[.35,.76],[.65,.85]]){
      const [x,y]=uv(r,u,v);
      close(r.left+x*r.w/256,u*256);close(r.top+y*r.h/352,v*352);
    }
  }
}
for(const a of Object.values(attacks))assert(profiles[a.sheet]);
for(const id of ['solar','liver','lower','stomach','spleen','oblique','navel','idle8_loop'])close(fit(id==='idle8_loop'?id:'ab32_'+id).s,1);
const widths={kd_head_dazed:54,kd_head_side:54,kd_head_back:39};
for(const spec of Object.values(stages)){
  const key=spec.sheet;
  assert(profiles[key]);
  for(const mirror of [false,true]){
    const last=fit(key,mirror,1,key,spec.sinkY*352/1080);
    if(spec.isAbdominal)assert.deepEqual(last,fit(key,mirror,0,key,spec.sinkY*352/1080));
    else close(last.s*widths[key],66*fit('getup_ground',mirror,0,key).s);
    for(const seq of [key,...(spec.isAbdominal?[]:['getup_ground'])]){
      let prev=fit(seq,mirror,0,key);
      for(let j=1;j<=120;j++){
        const next=fit(seq,mirror,j/120,key);
        assert(Math.abs(next.s/prev.s-1)<.015);
        assert(Number.isFinite(next.y+next.x));
        prev=next;
      }
    }
  }
}
console.log('PASS: profiles, mirrored poses, canonical impacts, KD holds and stand-up continuity');

const {armBoundary,armWeight}=vm.runInNewContext('const SAK_W=256;'+section('  function smoothstep(', '  // Zero-bleed RGBA')+';({armBoundary,armWeight})');
for(let y=220;y<=256;y++){
  for(let x=78;x<=177;x++)close(armWeight(x,armBoundary(y)),0);
  close(armWeight(48,armBoundary(y)),1);
  close(armWeight(207,armBoundary(y)),1);
}
let n=0,raw=0,after=0;
assert.equal(Object.keys(torsoSamples).length,13);
for(const [key,[belt,waist]] of Object.entries(torsoSamples)){
  for(let i=0;i<belt.length;i++){
    const r=apply(ref,fit(key,false,0,'',0,i));
    const flipped=apply(ref,fit(key,true,0,'',0,i));
    close(r.h,352);close(r.top,0);close(r.cx,128);close(flipped.w,r.w);
    const [x,y]=uv(r,.413,.771);
    close(r.left+x*r.w/256,.413*256);close(y,.771*352);
    const scale=r.fit.bodyX;
    close(r.w,256);close(scale,flipped.fit.bodyX);
    const img=new Uint8ClampedArray(256*352*4);
    for(let y=0;y<352;y++)for(let x=0;x<256;x++){
      const pos=(y*256+x)*4;
      img[pos]=x;img[pos+1]=y%256;img[pos+3]=(y!==318||x>=Math.floor((256-belt[i])/2)&&x<Math.floor((256-belt[i])/2)+belt[i])?255:0;
    }
    const original=img.slice();
    projectBody(img,scale);
    assert.deepEqual(img.subarray(0,193*1024),original.subarray(0,193*1024));
    for(let y=193;y<=217;y++){
      for(const x of [0,25,54,201,230,255])close(img[(y*256+x)*4],x);
    }
    for(let y=193;y<352;y++)close(img[(y*256+126)*4+1],y%256);
    let count=0;
    for(let x=0;x<256;x++)if(img[(318*256+x)*4+3]>=128)count++;
    assert(Math.abs(count-belt[i]*scale)<=2);
    close(bodyWeight(128,254),1);
    assert(Math.abs(scale*belt[i]-104)<4,key+' frame '+i);
    raw+=Math.abs(belt[i]-104);after+=Math.abs(belt[i]*scale-104);n++;
  }
}
assert.equal(n,88);
console.log('Chest protected. '+n+' combat cels, mean absolute belt error (px): '+(raw/n).toFixed(2)+' -> '+(after/n).toFixed(2));
