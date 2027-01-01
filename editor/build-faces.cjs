// Regenerate the lossless crops on Windows using Node and System.Drawing.
const fs=require('fs'),path=require('path'),{execFileSync}=require('child_process');
const {clips}=require('./rig'),{cuts,tags}=require('./cuts');
process.chdir(__dirname);
fs.mkdirSync('faces',{recursive:true});
let n=0;
const items=clips.flatMap(({id,name,n:count,url,group})=>Array.from({length:count},(_,frame)=>{
 const [x,y,size=72]=cuts[n],tag=Number(tags[n++]);
 return {id,name,group,frame,tag,url,x:x-size/2,y:y-Math.round(size*.38),size,
   file:'faces/'+id+'_'+String(frame).padStart(2,'0')+'.png'};
}));
if(n!==cuts.length||tags.length!==n)throw Error('Check sprite layout');
fs.writeFileSync('faces.json',JSON.stringify(items,null,2));
execFileSync('powershell.exe',['-NoProfile','-Command',`
 $ErrorActionPreference='Stop'
 Add-Type -AssemblyName System.Drawing
 $last=''
 foreach($f in (Get-Content -Encoding UTF8 faces.json -Raw | ConvertFrom-Json)){
   if($last -ne $f.id){
     if($last){$b.Dispose()}
     $b=[Drawing.Bitmap]::new([IO.Path]::GetFullPath($f.url))
     $last=$f.id
   }
   $rect=[Drawing.Rectangle]::new(($f.frame%4*256+$f.x),([math]::Floor($f.frame/4)*352+$f.y),$f.size,$f.size)
   $crop=$b.Clone($rect,$b.PixelFormat)
   $crop.Save([IO.Path]::GetFullPath($f.file),[Drawing.Imaging.ImageFormat]::Png)
   $crop.Dispose()
 }
 $b.Dispose()
`],{stdio:'inherit'});
console.log(n+' PNGs');
