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
