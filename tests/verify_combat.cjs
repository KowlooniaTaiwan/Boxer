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
  // Same input sequence across modes. Second jab during hitstop.
  for(const fps of [30,60,120]) for(const enabled of [false,true]){
    setup();flow.set(enabled);
    const nose=liveHitboxes.find(h=>h.zone==='FACE_CENTER');
    const jab=x=>applyPlayerPunch(x,nose.y,false,classifyGesture(x,nose.y,x,nose.y,.04));
    jab(nose.x-9);
    for(let i=0;i<fps&&!player.pendingImpact.resolved;i++)update(1/fps);
    assert(hs.isFrozen());
    const first=player.pendingImpact, hp=opp.hp;
    jab(nose.x+9);
    assert.equal(opp.hp,hp);
    let overlap=false;
    for(let i=0;i<fps;i++){
      update(1/fps);
      if(flow.returning)overlap=true;
      if(player.pendingImpact && player.pendingImpact!==first && !player.pendingImpact.resolved){
        assert.equal(player.punchLeft,false);
        assert.equal(getActiveCelFrame().img,imgs.head_light_hit);
        assert.equal(getActiveCelFrame().flipX,false);
        assert(getActiveCelFrame().idx>=2);
      }
    }
    assert.equal(overlap,enabled);
    assert.equal(combo,enabled?2:1);
    assert.equal(opp.hp<hp,enabled);
    assert.equal(flow.queued,null);
  }
  setup();flow.set(true);
  applyPlayerPunch(119,150,false);applyPlayerPunch(137,150,false);
  assert(flow.queued);
  flow.advance(.4);assert.equal(flow.queued,null);
  applyPlayerPunch(137,150,false);assert(flow.queued);
  flow.set(false);assert.equal(flow.queued,null);
  for(let i=0;i<60;i++)update(1/60);
  assert.equal(combo,1);
  console.log('PASS: original/flow 30/60/120 Hz, buffered jabs, overlap, expiry, toggle');
  assert.deepEqual(Object.keys(portraitZones).sort(),Object.keys(ZONES).sort());
  for(const key in ZONES){
    assert(portraitAnatomy[portraitMirrors[key]||key],key);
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
      assert.equal(portrait.last.key,key);
      assert(portrait.damage(key)>0,key);
      drawHUD();
    }
  }
  setup();assert.equal(portrait.last,null);
  for(const key in ZONES)assert.equal(portrait.damage(key),0,key);
  applyPlayerPunch(128,192,false);assert.equal(player.punchType,'uppercut');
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
