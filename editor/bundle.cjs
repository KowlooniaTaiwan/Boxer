// node editor/bundle.cjs <destination.html>
const fs=require('node:fs'),path=require('node:path');
const out=path.resolve(process.argv[2]||'Boxer-Skeleton-Editor.html');
process.chdir(__dirname);
const assets={};
function add(file){assets[file]='data:image/png;base64,'+fs.readFileSync(file).toString('base64')}
for(const c of require('./rig').clips)add(c.url);
for(const row of require('./faces.json'))add(row.file);
for(const folder of ['../assets/sprites/','../assets/sprites/live2d/'])
 for(const file of fs.readdirSync(folder))if(/^sakura_face_.*\.png$/.test(file))add(folder+file);
const read=f=>fs.readFileSync(f,'utf8');
const html=read('index.html').replace('<link rel="stylesheet" href="style.css">',()=>'<style>'+read('style.css')+'</style>')
 .replace(/<script src="([\w-]+\.js)"><\/script>/g,(_,f)=>'<script>\n'+read(f)+'\n</script>')
 .replace('<header>',()=>'<script>globalThis.openKoStudio='+process.argv.includes('--ko')+';globalThis.bundledImages='+JSON.stringify(assets)+'</script>\n<header>');
fs.writeFileSync(out,html);
console.log(Object.keys(assets).length,'embedded PNGs');
