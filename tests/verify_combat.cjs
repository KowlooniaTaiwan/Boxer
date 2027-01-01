// Run from the repository root. Exercise the shipped game logic with a synthetic alpha mask.
const fs=require('node:fs'), vm=require('node:vm'), assert=require('node:assert/strict');
const html=fs.readFileSync('demo/index.html','utf8').replaceAll('\r','');
const source=fs.readFileSync('scripts/tools/demo_live2d_template.html','utf8').replaceAll('\r','');
const code=source.slice(source.indexOf('(() => {'),source.indexOf('  __SIZE_INSPECTOR_JS__'));
assert(html.includes(code),'Rebuild demo/index.html');
const noop=()=>{};
const ui={addEventListener:noop,setAttribute:noop,style:{},getContext:()=>ctx};
const ctx=new Proxy({measureText:s=>({width:s.length*6}),createLinearGradient:()=>({addColorStop:noop}),createRadialGradient:()=>({addColorStop:noop})},{get:(o,k)=>o[k]||noop});
const env={window:ui,document:{getElementById:()=>ui,createElement:()=>ui},performance,SPRITES_DATA:{},URLSearchParams,location:{search:'?camera=fixed&practice=free'},assert,console};
vm.runInNewContext(code+`
  soundOn=false;
  // White holes in one cel must not punch through neighbouring artwork.
  const rgba=new Uint8ClampedArray(1024*704*4);
  for(let i=0;i<rgba.length;i+=4)rgba[i+3]=255;
  const paint=(x,y,v)=>{const i=(y*1024+x)*4;rgba.fill(v,i,i+3)};
  const alpha=(x,y)=>rgba[(y*1024+x)*4+3];
  ctx.getImageData=()=>({data:rgba});
  paint(68,155,250);paint(109,141,250);paint(60,200,245);paint(324,155,250);
  prepareFighterEdges('kd_ab_flank',{width:1024,height:704});
  assert.equal(alpha(68,155),0);
  for(const [x,y] of [[109,141],[60,200],[324,155]])assert.equal(alpha(x,y),255);
  paint(86,656,192);prepareFighterEdges('kd_head_back',{width:1024,height:704});
  assert.equal(alpha(86,656),0);
  for(const id of ['NAVEL_CENTER','LOWER_ABDOMEN','OBLIQUE_LOW'])
    assert.equal(ZONE_TO_SUBSYSTEM[id].primary,'lower_gut');
  const stage={left:0,top:0,w:256,h:352};
  function setup(){
    resetMatch();rebuildHitboxes(stage);_bridgePrev.fill(255);
    hitFrame={stage,st:stage,zoom:1,fx:640,fy:360,dx:0,dy:0};
  }
  setup();
  for(let y=92;y<352;y+=2) for(let x=25;x<230;x+=2)assert(queryHitbox(x,y));
  assert.equal(queryHitbox(128,192).zone,'CHIN');
  assert.equal(queryHitbox(145,199).zone,'CHEST_STERNUM');
  assert.equal(queryHitbox(52,245).zone,'GUARD_RIGHT');
  opp.guardBroken=1;rebuildHitboxes(stage);
  assert(!ZONES[queryHitbox(52,245).zone].isGuard);
  setup();
  assert.equal(queryHitbox(128,324).zone,'LOWER_ABDOMEN');
  _bridgePrev[(192*256+128)*4+3]=0;
  assert.equal(queryHitbox(128,192),null);
  applyPlayerPunch(128,192,false);assert(!player.punchActive);
  _bridgePrev[(192*256+128)*4+3]=255;
  Object.assign(hitFrame,{zoom:1.2,fx:128,fy:192,dx:2,dy:3});
  assert.equal(queryHitbox(642,363).zone,'CHIN');
  Object.assign(imgs,{head_light_hit:{},head_heavy_turn:{},head_jaw_uppercut:{}});
  for(const left of [true,false])for(const heavy of [false,true]){
    setup();
    const nose=liveHitboxes.find(h=>h.zone==='FACE_CENTER');
    const x=nose.x+(left?-9:9);
    const g=classifyGesture(x,nose.y,x,nose.y,heavy?.3:.05);
    if(heavy)g.useLeft=left;
    applyPlayerPunch(x,nose.y,heavy,g);
    assert.equal(player.punchLeft,left);
    for(let i=0;i<15&&!player.pendingImpact?.resolved;i++)update(1/60);
    assert.equal(sakuga.sheetKey,heavy?'head_heavy_turn':'head_light_hit');
    assert.equal(sakuga.flipX,!left);
    assert(showContactCel(sakuga));
    const cel=getActiveCelFrame();
    assert.equal(cel.flipX,!left);
    assert.equal(cel.idx,2);
  }
  for(const key in ZONES){
    for(const heavy of [false,true]){
      setup();const h={...liveHitboxes.find(h=>h.zone===key)}; if(key.startsWith('SHOULDER')) h.x+=(h.x<128?7:-7);
      assert.equal(queryHitbox(h.x,h.y).zone,key);
      applyPlayerPunch(h.x,h.y,heavy);
      assert.equal(opp.hp,100);
      if(key==='CHIN')assert.equal(player.punchType,'uppercut');
      for(let i=0;i<12;i++) update(1/60);
      assert(player.pendingImpact?.resolved||!player.punchActive,key);
      assert(Object.values(opp.subsystems.dmg).some(x=>x>0),key);
      assert(Number.isFinite(opp.hp)&&Number.isFinite(opp.focus));
      drawHUD();
    }
  }
  setup();applyPlayerPunch(128,192,false);assert.equal(player.punchType,'uppercut');
  assert.equal(player.punchHeavy,false);
  assert.equal(resolveAnticipation({reacted:true},false,.5),'BRACED');
  assert.equal(resolveAnticipation({reacted:true},false,3),'BROKEN');
  assert.equal(resolveAnticipation({reacted:false},false,.5),'OPEN');
  setup();assert.equal(opp.focus,80);assert(Object.values(opp.subsystems.dmg).every(x=>x===0));
  for(const key of OPP_ATTACK_KEYS){
    setup();aiMode='combat';aiEnabled=true;startOppAttack(key);
    for(let i=0;i<58;i++)update(1/60);
    assert(Object.values(player.subsystems.dmg).some(x=>x>0),key);
  }
  console.log('PASS: silhouette, background, jaw, camera, 18 zones x 2, focus, HUD, 6 AI attacks, reset');
})();`,env);
