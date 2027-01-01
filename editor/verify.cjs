const assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm');
process.chdir(__dirname);
const {clips,blank,base,project,fitTo,blend,validate,lengthOf,measures}=require('./rig');
const {cuts,tags}=require('./cuts'),entries=require('./faces.json');
for(const file of fs.readdirSync('.').filter(x=>x.endsWith('.js')))new vm.Script(fs.readFileSync(file,'utf8'));
const d=blank();
let n=0;
for(const c of clips){
 const src=fs.readFileSync(c.url);
 assert.equal(src.readUInt32BE(16),1024);
 assert.equal(src.readUInt32BE(20),c.n/4*352);
 for(let k=0;k<c.n;k++){
  const e=entries[n],img=fs.readFileSync(e.file);
  assert.equal(e.id,c.id);assert.equal(e.frame,k);assert.equal(e.tag,+tags[n]);
  assert.equal(e.size,cuts[n][2]||72);
  assert.equal(img.readUInt32BE(16),e.size);assert.equal(img.readUInt32BE(20),e.size);
  assert(e.x>=0&&e.y>=0&&e.x+e.size<=256&&e.y+e.size<=352);
  d.frames[c.id+':'+k]={...base(),face:[.2,3,4],source:17+n};n++;
 }
}
assert.equal(n,176);assert.equal(n,entries.length);
const round=validate(JSON.parse(JSON.stringify(d)));
assert.deepEqual(d,round);
const a=base(),b=base();b.points[7][0]-=20;b.points[3][1]+=10;b.points[9][2]=60;
const fitted=fitTo(b,a,measures[0]);
assert(Math.abs(lengthOf(fitted,measures[0])-lengthOf(a,measures[0]))<1e-8);
assert.deepEqual(project(fitted,3),project(a,3));assert.equal(blend(a,b,.5).points[9][2],30);
assert.equal(a.points[7][0],82);assert.equal(b.points[7][0],62);
b.points[7]=b.points[10];assert.throws(()=>fitTo(b,a,measures[0]));
round.frames['idle8_loop:0'].points[0][0]=Infinity;assert.throws(()=>validate(round));
console.log('PASS: clips, 176 PNGs, bounds, alignment, interpolation and JSON round-trip');
const ui=fs.readFileSync('ko-ui.js','utf8');
const defaults=vm.runInNewContext(ui.slice(ui.indexOf('function koDefault'),ui.indexOf('let koDraft'))+';koNew()', {clutch:require('./clutch').clutch,data:blank()});
const koProject=blank();koProject.ko=JSON.parse(JSON.stringify(defaults));
assert.deepEqual(validate(JSON.parse(JSON.stringify(koProject))),koProject);
assert.equal(koProject.ko.poses.length,16);
assert.deepEqual(koProject.ko.poses.filter(f=>!f.lip).map(f=>f.mouth),[1,2,9]);
koProject.ko.poses[9].lip=15;assert.throws(()=>validate(koProject));
const textures=vm.runInNewContext(fs.readFileSync('ko-textures.js','utf8')+';koTextures');
const zlib=require('node:zlib');
for(const layer of ['eyes','iris','mouth']){
 const raw=Buffer.from(textures[layer].split(',')[1],'base64');
 assert(raw.equals(fs.readFileSync('ko-'+layer+'.png')));
 const rgba=zlib.inflateSync(raw.subarray(41,41+raw.readUInt32BE(33)));
 for(let n=0;n<16;n++){
  let pixels=0;
  for(let y=0;y<64;y++)for(let x=0;x<64;x++){
   const k=(Math.floor(n/4)*64+y)*1025+1+(64*(n%4)+x)*4;
   if(rgba[k+3])pixels++;
  }
  assert.equal(pixels>0,layer!=='iris'||n<4||n===14);
 }
}
console.log('PASS: 16 KO settings, JSON validation, eye, iris and mouth layers');
