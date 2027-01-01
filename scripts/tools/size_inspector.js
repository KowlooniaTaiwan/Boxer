  // Size inspector. Sprite coordinates below are visual estimates in the 256x352
  // reference frame, not collision geometry. Never write these into combat state.
  const sizeInspector = (() => {
    const $ = id => document.getElementById(id);
    const panel = $('sizePanel'), log = $('sizeLog'), choice = $('sizeChoice');
    const title = $('sizeTitle'), detail = $('sizeDetail'), screen = $('sizeView');
    const idle = 'idle8_loop';
    const names = {idle8_loop:'待機',head_light_hit:'頭部輕擊',head_heavy_turn:'頭部重擊',
      atk_side_head:'側拳攻頭',atk_center_head:'直拳攻頭',atk_side_body:'側拳攻腹',atk_center_body:'直拳攻腹',
      getup_ground:'倒地起身',ab32_solar:'心窩',ab32_liver:'肝臟',ab32_lower:'下腹',ab32_navel:'肚臍',
      ab32_oblique:'側腹',ab32_spleen:'脾臟',ab32_stomach:'胃腹'};
    for (const spec of Object.values(KD_PROFILES)) names[spec.sheet] = spec.label;
    // Eye midpoint, apparent head width (excluding tails), shoulder centre Y,
    // belt centre Y, belt X. An obscured belt or sideways pose has no reliable reference.
    const marks = {
      idle8_loop:[[127,149,76,202,318]],
      head_light_hit:[[126,149,76],[126,149,76],[126,150,74],[126,151,74],[126,152,72],[126,149,72],[126,152,72],[126,151,72]],
      head_heavy_turn:[[124,150,72],[124,150,72],[140,148,70],[140,148,70],[128,150,70],[128,150,70],[126,150,70],[126,150,70]],
      atk_side_head:[[126,150,70],[128,150,70],[133,148,70],[126,150,70]],
      atk_center_head:[[127,149,76],[130,149,76],[138,149,76],[127,149,76]],
      atk_side_body:[[123,148,70],[130,151,70],[133,153,70],[126,149,70]],
      atk_center_body:[[125,150,76],[129,145,76],[129,145,76],[128,145,76]],
      kd16_clutch:[141,145,144,143,145,151,153,155,146,152,155,159,159,178,194,227].map((y,i)=>
        [[121,122,116,121,122,122,123,122,122,122,123,122,121,119,118,117][i],y,72,
          [190,194,190,188,188,189,189,188,188,190,191,192,195,210,224,248][i],
          [290,290,290,290,290,290,290,291,290,290,292,294,296,303,313,330][i]]),
      kd_ab_flank:[[126,140,68,193,280],[132,141,68,193,280],[150,156,66,194,280,117],[152,160,66,196,280,116],[152,165,64,202,278,111],[152,173,62,211,277,106],[148,185,60,220,276,102],[144,206,58,236,284,101]],
      kd_ab_solar:[[128,137,58,178,271],[128,137,58,178,271],[128,141,58,184,271],[128,143,58,186,271],[128,141,56,182,271],[128,149,56,184,271],[128,160,56,193,276],[128,166,56,198,278]],
      kd_head_dazed:[[126,136,56,177,260],[126,137,56,178,260],[127,138,56,178,260],[127,138,56,178,260],[128,141,56,180,260],[122,160,54,195,278],[121,172,54,210,288],[120,190,54,220,300]],
      kd_head_side:[[116,138,56,177,257],[144,143,56,182,255],[155,165,55,194,255,113],[167,183,53,212,265,113],null,null,null,null],
      kd_head_back:[[131,118,40,154,205,129],[141,130,40,165,207,115],[139,150,40,181,213,109],[152,193,40,222,252,126],[149,210,39,240,264,122],[138,193,39,219,243,129],[127,198,39,222,246,127],[127,198,39,222,246,127]],
      getup_ground:[[121,258,66,284,null],[124,220,66,245,311],[119,171,62,195,256],[121,157,62,185,250],[126,145,62,180,254],[125,140,62,176,273],[125,138,62,176,273],[125,138,62,176,273]]
    };
    const abEyes = {solar:[149,149,144,144,146,149,152,146],liver:[149,149,148,148,148,148,148,150],
      stomach:[149,153,147,149,149,150,149,149],navel:[149,149,147,147,148,148,148,149],
      lower:[149,154,154,154,154,154,159,155],spleen:[146,152,146,146,146,146,146,146],oblique:[146,149,146,146,151,151,150,150]};
    for (const [zone,ys] of Object.entries(abEyes)) marks['ab32_'+zone]=ys.map(y=>[126,y,76]);
    const heights = new Map(), scan = document.createElement('canvas');
    scan.width=SAK_W; scan.height=SAK_H;
    const sc=scan.getContext('2d',{willReadFrequently:true});
    function source(key,i) {
      const img=imgs[key], rows=key.startsWith('atk_')?1:key==='kd16_clutch'?4:2;
      const w=img.width/4,h=img.height/rows;
      return [img,(i%4)*w,Math.floor(i/4)*h,w,h];
    }
    function silhouette(key,i) {
      const id=key+'/'+i;
      if (!heights.has(id)) {
        sc.clearRect(0,0,SAK_W,SAK_H);
        sc.drawImage(...source(key,i),0,0,SAK_W,SAK_H);
        const pixels=sc.getImageData(0,0,SAK_W,SAK_H).data;
        let top=SAK_H,bottom=-1;
        for(let y=0;y<SAK_H;y++){
          let count=0;
          for(let p=y*SAK_W*4+3;p<(y+1)*SAK_W*4;p+=4){
            if(pixels[p]>=128 && ++count===5){top=Math.min(top,y);bottom=y;break}
          }
        }

        // Independent cross-check: detect hair crown and two gold strips on
        // opposite sides of the belt buckle. Reject occluded / off-axis belts.
        const m=marks[key]?.[i];
        let crown=null,buckle=null;
        if(m && m[4]!==null){
          const cx=m[0],bx=m[5]??126,by=m[4]??318;
          for(let y=top;y<m[1];y++){
            let count=0;
            for(let x=cx-8;x<=cx+8;x++)if(pixels[(y*SAK_W+x)*4+3]>=160)count++;
            if(count>=9){crown=y;break}
          }
          let best=9,ys=[];
          for(let y=by-14;y<=Math.min(by+14,SAK_H-1);y++){
            let left=0,right=0;
            for(let dx=-48;dx<=48;dx++){
              if(Math.abs(dx)<10)continue;
              const k=(y*SAK_W+bx+dx)*4;
              const r=pixels[k],g=pixels[k+1],b=pixels[k+2];
              if(pixels[k+3]>150 && r>108 && g>b+36 && r>g+9 && r-g<74 && g>b*1.36){
                if(dx<0)left++;else right++;
              }
            }
            const score=2*Math.min(left,right);
            if(score>best){best=score;ys=[y]}else if(score===best)ys.push(y);
          }
          if(ys.length && best>=10)buckle=ys[Math.floor(ys.length/2)];
        }
        heights.set(id,{topRow:top,height:Math.max(0,bottom-top+1),crown,buckle});
      }
      return heights.get(id);
    }
    function pose(key=idle,i=0,flip=false,phase='',scale=1,sink=0,progress=0,fall='') {
      const w=1080*scale*SAK_W/SAK_H,h=1080*scale;
      const base={key,i,flip,phase,scale,zoom:1,left:(W-w)/2,top:H-1080+(1080-h)*(framing.enabled ? .645 : 1)+78+sink,w,h,...silhouette(key,i)};
      const f=framing.fit(key,flip,progress,fall,sink*SAK_H/1080,i);
      return {...framing.apply(base,f),scale:scale*f.s};
    }
    function info(p) {
      const m=marks[p.key]?.[p.i], u=p.w/SAK_W;
      const X=x=>p.left+(p.flip?SAK_W-x:x)*u,Y=y=>p.top+y*p.h/SAK_H;
      const head=m?m[2]*u:null;
      return {head,torso:p.buckle!=null&&p.crown!=null?(p.buckle-p.crown)*p.h/SAK_H:null,eye:m?[X(m[0]),Y(m[1])]:null,belt:m&&m[4]!==null?[X(m[5]??126),Y(m[4]??318)]:null,
        shoulder:m?Y(m[3]??202):null,span:p.height*p.h/SAK_H,crown:Y(p.topRow)};
    }
    const pct=(a,b)=>a&&b?100*(b/a-1):null;
    const fmt=v=>v==null?'—':Math.abs(v)<.05?'0.0%':(v>0?'+':'')+v.toFixed(1)+'%';
    const label=p=>(names[p.key]||p.key)+(p.flip?' ↔':'')+' F'+String(p.i).padStart(2,'0')+' '+p.phase;
    const entries=[],recent=[];
    let previous=null,live=null,mode='off',built=false;
    function pair(a,b,group){
      const x=info(a),y=info(b);
      return {a,b,group,head:pct(x.head,y.head),torso:pct(x.torso,y.torso),span:pct(x.span,y.span),stage:pct(a.scale,b.scale),zoom:pct(a.zoom,b.zoom)};
    }
    function route(group,list){
      for(let j=1;j<list.length;j++) entries.push(pair(list[j-1],list[j],group));
    }
    function atFrame(ms,i){
      return ms.slice(0,i).reduce((a,b)=>a+b,0)/ms.slice(0,-1).reduce((a,b)=>a+b,0);
    }
    function audit(){
      entries.length=0;
      const rest=pose(),follow=[],hits=[];
      for(const [key,atk] of Object.entries(OPP_ATTACKS)){
        const frames=[0,1,2,3].map((i)=>pose(atk.sheet,i,!!atk.flipX,['預備','出拳','出拳','收拳'][i],[0.985,1.065,1.065,1][i],[4,-12,-12,0][i]));
        frames.forEach(p=>p.left+=p.phase==='出拳'?(atk.pos[0]<600?-16:atk.pos[0]>680?16:0):0);
        route('攻擊',[rest,...frames,rest]); follow.push(...frames);
      }
      function hit(key,seq,flip,heavy){
        const at=(i,s)=>pose(key,i,flip,s),impact=seq.impact.map(i=>at(i,heavy?'重擊':'輕擊'));
        const back=seq.recover.map(i=>at(i,'回復')),lock=heavy?at(seq.hitstun[0],'硬直'):null;
        route('受擊',[rest,at(1,'預判'),...impact,...back,rest]);
        if(heavy){route('硬直',[impact.at(-1),lock,back[0]]);follow.push(lock,...back)}
        hits.push(at(1,'預判'),impact[0]);
      }
      for(const [zone,seq] of Object.entries(AB32_ZONE_SEQS)){
        hit('ab32_'+zone,seq,false,true);
        hit('ab32_'+zone,{...seq,impact:seq.light,recover:[]},false,false);
      }
      for(const flip of [false,true]){
        hit('head_heavy_turn',{impact:HEAD16_IMPACT_HEAVY_SEQ,hitstun:HEAD16_HITSTUN_LOOP_SEQ,recover:HEAD16_RECOVER_SEQ},flip,true);
        hit('head_light_hit',{impact:HEAD16_IMPACT_LIGHT_SEQ,recover:[]},flip,false);
      }
      for(const s of Object.values(KD_PROFILES)){
        for(const flip of (['ab_liver','head_side'].includes(s.key)?[false,true]:[false])){
          const n=s.frames,start=Math.floor(n*.38),sink=s.sinkY;
          const down=Array.from({length:n},(_,i)=>{
            const t=Math.max(0,(i-start)/(n-1-start));
            return pose(s.sheet,i,flip,'倒下',1,sink*t*t*(3-2*t),atFrame(s.ms,i));
          });
          const hold=pose(s.sheet,n-1,flip,'讀秒',1,sink,1),len=s.isAbdominal?n:8;
          const up=Array.from({length:len},(_,i)=>{
            const t=1-i/(len-1);
            return pose(s.isAbdominal?s.sheet:'getup_ground',s.isAbdominal?n-1-i:i,flip,'起身',1,sink*t*t*(3-2*t),atFrame(s.isAbdominal?s.revMs:GETUP_GROUND_MS,i),s.sheet);
          });
          route('擊倒',[rest,...down,hold]);route('起身',[hold,...up,rest]);hits.push(down[0]);
        }
      }
      for(const a of follow)for(const b of hits)route('插播推算',[a,b]);
      built=true;
    }

    const colorA='#ffb465',colorB='#55f0d4';
    function lines(g,p,color){
      const m=info(p);
      g.save();g.strokeStyle=g.fillStyle=color;g.lineWidth=3;
      function line(x,y,x2,y2){g.beginPath();g.moveTo(x,y);g.lineTo(x2,y2);g.stroke()}
      g.setLineDash([10,7]);line(0,m.crown,W,m.crown);
      if(m.eye){
        const [x,y]=m.eye,r=m.head/2;
        g.setLineDash([]);line(x-r,y,x+r,y);
        for(const dx of [-r,0,r])line(x+dx,y-9,x+dx,y+9);
        g.setLineDash([10,7]);line(x-155,m.shoulder,x+155,m.shoulder);
        if(m.belt){const [bx,by]=m.belt;line(bx-145,by,bx+145,by);line(bx,by-15,bx,by+15)}
      }
      g.restore();
    }
    function ghost(g,p,alpha){
      g.save();g.globalAlpha=alpha;g.translate(p.left+(p.flip?p.w:0),p.top);
      if(p.flip)g.scale(-1,1);
      if(p.fit.bodyX){
        sc.clearRect(0,0,SAK_W,SAK_H);
        sc.drawImage(...source(p.key,p.i),0,0,SAK_W,SAK_H);
        const frame=sc.getImageData(0,0,SAK_W,SAK_H);
        framing.projectBody(frame.data,p.fit.bodyX);
        sc.putImageData(frame,0,0);
        g.drawImage(scan,0,0,p.w,p.h);
      }else g.drawImage(...source(p.key,p.i),0,0,p.w,p.h);
      g.restore();
    }
    function compare(r){
      if(!r)return;
      const {a,b}=r,g=screen.getContext('2d'),x=info(a),y=info(b);
      const overlay=$('sizeGhost').checked;
      g.clearRect(0,0,1280,620);
      const low=Math.min(x.crown,y.crown),high=Math.max(a.top+a.h,b.top+b.h);
      const z=Math.min(0.69,596/(high-low),310/Math.max(...[a,b].map(p=>Math.abs(p.left+p.w/2-640)+p.w/2)));
      for(const [p,c,offset] of [[a,colorA,320],[b,colorB,960]]){
        g.save();g.translate(overlay?640:offset,12);g.scale(z,z);g.translate(-640,-low);
        ghost(g,p,overlay?(p===a ? .52 : .74):1);g.restore();
      }
      for(const [p,c,offset] of [[a,colorA,320],[b,colorB,960]]){
        g.save();g.translate(overlay?640:offset,12);g.scale(z,z);g.translate(-640,-low);
        g.beginPath();g.rect(640-300/z,low,600/z,612/z);g.clip();lines(g,p,c);g.restore();
      }
      $('sizeFrom').textContent=label(a);$('sizeTo').textContent=label(b);
      const delta=(u,v)=>u&&v?Math.round(v[0]-u[0])+' / '+Math.round(v[1]-u[1]):'—';
      detail.textContent='頭寬估計 '+fmt(r.head)+'　頭頂至腰帶 '+fmt(r.torso)+'　輪廓高 '+fmt(r.span)+'　繪製縮放 '+fmt(r.stage)+'　鏡頭 '+fmt(r.zoom);
      $('sizeOffset').textContent='眼心 Δx / y  '+delta(x.eye,y.eye)+'　腰帶 Δx / y  '+delta(x.belt,y.belt)+' px';
    }
    let rows=[];
    function list(){
      const filter=$('sizeGroup').value;
      rows=filter==='實戰'?recent.slice():entries.filter(r=>filter==='全部'?r.group!=='插播推算':filter===r.group);
      $('sizeFit').disabled=filter==='實戰';
      if(filter!=='實戰'&&$('sizeOrder').checked)rows.sort((a,b)=>Math.abs(b.head??0)-Math.abs(a.head??0));
      choice.replaceChildren(...rows.map((r,i)=>new Option((i+1)+' · '+label(r.a)+' → '+label(r.b)+'   '+fmt(r.head),i)));
      title.textContent=rows.length+' 組';
      if(rows.length)compare(rows[0]);
      else {screen.getContext('2d').clearRect(0,0,1280,620);$('sizeFrom').textContent='尚無紀錄';$('sizeTo').textContent='請先開啟實戰量測';detail.textContent='';$('sizeOffset').textContent=''}
    }
    function step(d){
      if(!rows.length)return;
      choice.selectedIndex=(choice.selectedIndex+d+rows.length)%rows.length;
      compare(rows[choice.selectedIndex]);
    }
    function change(next){
      mode=next;previous=null;live=null;
      panel.hidden=mode!=='audit';log.hidden=mode!=='live';
      $('btnSize').textContent=mode==='off'?'比例除錯 (G)':mode==='live'?'檢視紀錄 (G)':'關閉除錯 (G)';
      if(mode==='audit'&&built)list();
    }
    function toggle(){
      if(mode==='live')$('sizeGroup').value=recent.length?'實戰':'全部';
      change(mode==='audit'?'off':'audit');
    }
    $('btnSize').onclick=toggle;
    $('sizeFit').onchange=()=>{
      framing.enabled=$('sizeFit').checked;
      _bridgeHasPrev=false; _bridgeDur=0;
      const row=entries.indexOf(rows[choice.selectedIndex]);
      if(built){
        audit();list();
        const idx=rows.indexOf(entries[row]);
        if(idx>=0){choice.selectedIndex=idx;step(0)}
      }
    };
    $('sizeExit').onclick=()=>change('off');
    $('sizeLive').onclick=()=>change('live');
    $('sizeOpen').onclick=toggle;
    $('sizeGroup').onchange=$('sizeOrder').onchange=list;
    $('sizeGhost').onchange=choice.onchange=()=>step(0);
    $('sizeNext').onclick=()=>step(1);$('sizePrev').onclick=()=>step(-1);
    $('sizeCSV').onclick=()=>{
      const data=[['分類','前素材','前格','前鏡像','前狀態','後素材','後格','後鏡像','後狀態','素材頭寬估計%','畫面頭寬估計%','頭頂至腰帶%','輪廓高%','動作縮放%','鏡頭%','前眼X','前眼Y','後眼X','後眼Y','前腰X','前腰Y','後腰X','後腰Y']];
      for(const {a,b,group,head,torso,span,stage,zoom} of [...entries,...recent]){
        const x=info(a),y=info(b);
        data.push([group,a.key,a.i,a.flip,a.phase,b.key,b.i,b.flip,b.phase,pct(marks[a.key]?.[a.i]?.[2],marks[b.key]?.[b.i]?.[2]),head,torso,span,stage,zoom,...(x.eye||[null,null]),...(y.eye||[null,null]),...(x.belt||[null,null]),...(y.belt||[null,null])]);
      }
      const link=document.createElement('a');
      link.href=URL.createObjectURL(new Blob(['\ufeff',data.map(row=>row.map(v=>typeof v==='number'?+v.toFixed(2):v).join(',')).join('\r\n')],{type:'text/csv'}));
      link.download='Boxer-transitions.csv';link.click();setTimeout(()=>URL.revokeObjectURL(link.href),1000);
    };
    window.addEventListener('keydown',e=>{
      if(e.key.toLowerCase()==='g'&&!e.ctrlKey&&!e.metaKey&&!e.altKey){if(!e.repeat)toggle();e.stopImmediatePropagation();return}
      if(mode!=='audit')return;
      e.stopImmediatePropagation();
      if(e.key==='Escape')change('off');
      if(e.key==='ArrowRight'||e.key==='ArrowLeft'){e.preventDefault();step(e.key==='ArrowRight'?1:-1)}
    },true);
    const keys=new Map();
    function observe(st){
      if(mode!=='live')return;
      const down=opp.isDownCounting||opp.isKO,s=opp.lastKdSpec||KD_PROFILES.ab_stomach;
      const cel=down?{img:imgs[s.sheet],idx:s.frames-1,flipX:s.flipX}:getActiveCelFrame();
      if(!cel)return;
      const key=cel.isUnifiedSmoothIdle?idle:keys.get(cel.img);
      if(!key||!marks[key])return;
      const phase=down?'讀秒':cel.isUnifiedSmoothIdle?'':key.startsWith('atk_')?opp.state:
        sakuga.active&&key===sakuga.sheetKey?sakuga.phase:'預判';
      const p=pose(key,cel.idx||0,!!cel.flipX,phase);p.scale=st.h/1080;
      const mat=ctx.getTransform(),sink=down?(s.sinkY||90)+Math.sin(tNow*3.8)*2.5:0;
      Object.assign(p,{zoom:mat.a,left:mat.a*st.left+mat.e,top:mat.d*(st.top+sink)+mat.f,w:mat.a*st.w,h:mat.d*st.h});
      if(previous&&(p.key!==previous.key||p.i!==previous.i||p.flip!==previous.flip||p.phase!==previous.phase)){
        live=pair(previous,p,'實戰');recent.unshift(live);if(recent.length>500)recent.pop();
      }
      previous=p;
    }
    function hud(){
      if(mode!=='live'||!previous)return;
      if(live&&$('sizeTrail').checked){ghost(ctx,live.a,.22);lines(ctx,live.a,colorA)}
      lines(ctx,previous,colorB);
      $('sizeNow').textContent=label(previous)+'　身體 X '+(100*(previous.fit.bodyX??1)*previous.w*SAK_H/(SAK_W*1080*previous.zoom)).toFixed(1)+'%　Y '+(100*previous.scale).toFixed(1)+'%　鏡頭 ×'+previous.zoom.toFixed(2);
      $('sizeLast').textContent=live?label(live.a)+' → '+label(live.b)+'　頭寬估計 '+fmt(live.head):'試著出拳或按 1–6 測試擊倒';
    }
    if(new URLSearchParams(location.search).has('sizeDebug'))change('audit');
    return {observe,hud,pause(){
      if(mode==='off'||!assetsReady)return false;
      if(!built){
        for(const key of Object.keys(imgs))keys.set(imgs[key],key);
        audit();
        if(mode==='audit')list();
      }
      return mode==='audit';
    }};
  })();
