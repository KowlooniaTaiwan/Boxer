// Self-Contained 3D WebGL MToon VRM Sakura Renderer (Normal State @ 30fps, Telephoto 22deg Portrait, Compact Pro-Boxer Guard)
window.Sakura3D = (() => {
  const W = 1280, H = 720;
  const canvas = document.createElement('canvas');
  canvas.width = W; canvas.height = H;
  const gl = canvas.getContext('webgl', { antialias: true, alpha: true, premultipliedAlpha: false, preserveDrawingBuffer: true });
  if (!gl) return { ready: false, canvas, init: async () => false, stepAndRender: () => false };
  const extUint32 = gl.getExtension('OES_element_index_uint');

  const V3 = {
    add: (a, b) => [a[0]+b[0], a[1]+b[1], a[2]+b[2]],
    sub: (a, b) => [a[0]-b[0], a[1]-b[1], a[2]-b[2]],
    mul: (a, s) => [a[0]*s, a[1]*s, a[2]*s],
    dot: (a, b) => a[0]*b[0] + a[1]*b[1] + a[2]*b[2],
    cross: (a, b) => [a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0]],
    len: a => Math.hypot(a[0], a[1], a[2]),
    norm: a => { const l = Math.hypot(a[0], a[1], a[2]) || 1; return [a[0]/l, a[1]/l, a[2]/l]; },
    lerp: (a, b, t) => [a[0]+(b[0]-a[0])*t, a[1]+(b[1]-a[1])*t, a[2]+(b[2]-a[2])*t],
  };

  function mat4Identity() { return new Float32Array([1,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,1]); }
  function mat4Mul(a, b, out = new Float32Array(16)) {
    for (let c = 0; c < 4; c++) {
      const b0=b[c*4], b1=b[c*4+1], b2=b[c*4+2], b3=b[c*4+3];
      out[c*4+0] = a[0]*b0 + a[4]*b1 + a[8]*b2  + a[12]*b3;
      out[c*4+1] = a[1]*b0 + a[5]*b1 + a[9]*b2  + a[13]*b3;
      out[c*4+2] = a[2]*b0 + a[6]*b1 + a[10]*b2 + a[14]*b3;
      out[c*4+3] = a[3]*b0 + a[7]*b1 + a[11]*b2 + a[15]*b3;
    }
    return out;
  }
  function mat4Perspective(fovRad, aspect, near, far) {
    const f = 1 / Math.tan(fovRad * 0.5), nf = 1 / (near - far);
    return new Float32Array([f/aspect,0,0,0, 0,f,0,0, 0,0,(far+near)*nf,-1, 0,0,(2*far*near)*nf,0]);
  }
  function mat4LookAt(eye, target, up) {
    const z = V3.norm(V3.sub(eye, target));
    const x = V3.norm(V3.cross(up, z));
    const y = V3.cross(z, x);
    return new Float32Array([
      x[0], y[0], z[0], 0,
      x[1], y[1], z[1], 0,
      x[2], y[2], z[2], 0,
      -V3.dot(x, eye), -V3.dot(y, eye), -V3.dot(z, eye), 1
    ]);
  }
  function mat3FromEulerYXZ(rx, ry, rz) {
    const cx = Math.cos(rx), sx = Math.sin(rx);
    const cy = Math.cos(ry), sy = Math.sin(ry);
    const cz = Math.cos(rz), sz = Math.sin(rz);
    return [
      cy*cz + sy*sx*sz,  cx*sz, -sy*cz + cy*sx*sz,
     -cy*sz + sy*sx*cz,  cx*cz,  sy*sz + cy*sx*cz,
      sy*cx,            -sx,     cy*cx
    ];
  }
  function mat3FromQuat(q) {
    const x=q[0], y=q[1], z=q[2], w=q[3];
    const x2=x+x, y2=y+y, z2=z+z;
    const xx=x*x2, xy=x*y2, xz=x*z2, yy=y*y2, yz=y*z2, zz=z*z2;
    const wx=w*x2, wy=w*y2, wz=w*z2;
    return [
      1-(yy+zz), xy+wz,     xz-wy,
      xy-wz,     1-(xx+zz), yz+wx,
      xz+wy,     yz-wx,     1-(xx+yy)
    ];
  }
  function mat3FromTwoVecs(fromV, toV) {
    const a = V3.norm(fromV), b = V3.norm(toV);
    const d = Math.max(-1, Math.min(1, V3.dot(a, b)));
    if (d > 0.9999) return [1,0,0, 0,1,0, 0,0,1];
    if (d < -0.9999) {
      const ax = Math.abs(a[0]) < 0.9 ? V3.norm(V3.cross(a, [1,0,0])) : V3.norm(V3.cross(a, [0,1,0]));
      return mat3FromQuat([ax[0], ax[1], ax[2], 0]);
    }
    const c = V3.cross(a, b);
    const s = Math.sqrt((1 + d) * 2), invS = 1 / s;
    const q = [c[0]*invS, c[1]*invS, c[2]*invS, s*0.5];
    const ql = Math.hypot(q[0],q[1],q[2],q[3]) || 1;
    return mat3FromQuat([q[0]/ql, q[1]/ql, q[2]/ql, q[3]/ql]);
  }
  function mat3Mul(a, b) {
    const o = new Array(9);
    for (let c = 0; c < 3; c++) {
      for (let r = 0; r < 3; r++) {
        o[c*3+r] = a[r]*b[c*3] + a[3+r]*b[c*3+1] + a[6+r]*b[c*3+2];
      }
    }
    return o;
  }
  function mat3Trans(m) { return [m[0],m[3],m[6], m[1],m[4],m[7], m[2],m[5],m[8]]; }
  function mat3MulV(m, v) {
    return [m[0]*v[0]+m[3]*v[1]+m[6]*v[2], m[1]*v[0]+m[4]*v[1]+m[7]*v[2], m[2]*v[0]+m[5]*v[1]+m[8]*v[2]];
  }
  function mat3TransMulV(m, v) {
    return [m[0]*v[0]+m[1]*v[1]+m[2]*v[2], m[3]*v[0]+m[4]*v[1]+m[5]*v[2], m[6]*v[0]+m[7]*v[1]+m[8]*v[2]];
  }
  function mat4FromBasisPosScale(b, p, s = [1,1,1]) {
    return new Float32Array([
      b[0]*s[0], b[1]*s[0], b[2]*s[0], 0,
      b[3]*s[1], b[4]*s[1], b[5]*s[1], 0,
      b[6]*s[2], b[7]*s[2], b[8]*s[2], 0,
      p[0],      p[1],      p[2],      1
    ]);
  }


  // --- Balanced Anime Cel-Shading MToon Shader (fixes overexposed white face!) ---
  const VS = `
    attribute vec3 aPos;
    attribute vec3 aNor;
    attribute vec3 aCol;
    attribute vec2 aUV;
    uniform mat4 uVP;
    uniform mat4 uModel;
    varying vec3 vNor;
    varying vec3 vWPos;
    varying vec3 vCol;
    varying vec2 vUV;
    void main() {
      vec4 wp = uModel * vec4(aPos, 1.0);
      vWPos = wp.xyz;
      vNor = normalize(mat3(uModel) * aNor);
      vCol = aCol;
      vUV = aUV;
      gl_Position = uVP * wp;
    }
  `;
  const FS = `
    precision mediump float;
    varying vec3 vNor;
    varying vec3 vWPos;
    varying vec3 vCol;
    varying vec2 vUV;
    uniform vec3 uBaseCol;
    uniform vec3 uCamPos;
    uniform float uAlpha;
    uniform float uAlphaCut;
    uniform float uMode;
    uniform float uUseVCol;
    uniform float uUseTex;
    uniform sampler2D uTex;
    void main() {
      vec4 texel = (uUseTex > 0.5) ? texture2D(uTex, vUV) : vec4(1.0);
      if (uAlphaCut > 0.01 && texel.a < uAlphaCut) discard;
      float outA = texel.a * uAlpha;
      if (outA < 0.01) discard;

      vec3 N = normalize(vNor);
      if (!gl_FrontFacing) N = -N;
      vec3 V = normalize(uCamPos - vWPos);
      vec3 L1 = normalize(vec3(0.35, 0.72, 0.82));

      vec3 base = (uUseVCol > 0.5 && uUseVCol < 1.5) ? vCol : uBaseCol;
      if (uUseTex > 0.5) {
        base = (uUseVCol > 1.5) ? (texel.rgb * vCol) : (texel.rgb * base);
      }

      float ndl = dot(N, L1);
      float ndv = max(0.0, dot(N, V));
      float rim = pow(1.0 - ndv, 3.0);
      // Crisp 2D-anime dark ink silhouette edge contour (matches hand-drawn cel lineart!)
      float ink = smoothstep(0.06, 0.28, ndv);
      vec3 inkCol = vec3(0.22, 0.12, 0.16);
      if (uMode > 0.15 && uMode < 0.40) {
        // Balanced Anime Face & Blue Eyes (warm peach tone, ZERO white blowout!)
        float shade = smoothstep(-0.22, 0.26, ndl);
        vec3 lit = mix(vec3(0.84, 0.72, 0.72), vec3(0.99, 0.94, 0.90), shade);
        vec3 col = base * lit + vec3(0.96, 0.88, 0.84) * rim * 0.05;
        col = mix(inkCol, col, smoothstep(0.03, 0.20, ndv));
        gl_FragColor = vec4(col, outA);
        return;
      }
      // Rich Anime MToon Cel Body, Pink Twintails & Glossy Red Gloves with crisp anime ink edge!
      float shade = smoothstep(-0.14, 0.16, ndl);
      vec3 lit = mix(vec3(0.74, 0.64, 0.68), vec3(0.99, 0.95, 0.92), shade);
      float spec = pow(max(0.0, dot(reflect(-L1, N), V)), 22.0) * 0.14;
      vec3 col = base * lit + vec3(1.0, 0.95, 0.92) * (spec + rim * 0.08);
      col = mix(inkCol, col, 0.28 + 0.72 * ink);
      gl_FragColor = vec4(col, outA);
    }
  `;

  function compileShader(type, src) {
    const s = gl.createShader(type); gl.shaderSource(s, src); gl.compileShader(s);
    if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s));
    return s;
  }
  const prog = gl.createProgram();
  gl.attachShader(prog, compileShader(gl.VERTEX_SHADER, VS));
  gl.attachShader(prog, compileShader(gl.FRAGMENT_SHADER, FS));
  gl.linkProgram(prog);
  gl.useProgram(prog);

  const loc = {
    aPos: gl.getAttribLocation(prog, 'aPos'), aNor: gl.getAttribLocation(prog, 'aNor'),
    aCol: gl.getAttribLocation(prog, 'aCol'), aUV: gl.getAttribLocation(prog, 'aUV'),
    uVP: gl.getUniformLocation(prog, 'uVP'), uModel: gl.getUniformLocation(prog, 'uModel'),
    uBaseCol: gl.getUniformLocation(prog, 'uBaseCol'), uCamPos: gl.getUniformLocation(prog, 'uCamPos'),
    uAlpha: gl.getUniformLocation(prog, 'uAlpha'), uAlphaCut: gl.getUniformLocation(prog, 'uAlphaCut'),
    uMode: gl.getUniformLocation(prog, 'uMode'), uUseVCol: gl.getUniformLocation(prog, 'uUseVCol'),
    uUseTex: gl.getUniformLocation(prog, 'uUseTex'), uTex: gl.getUniformLocation(prog, 'uTex'),
  };

  function makeFallbackTex(rgba = [255,255,255,255]) {
    const t = gl.createTexture(); gl.bindTexture(gl.TEXTURE_2D, t);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, 1, 1, 0, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array(rgba));
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
    return t;
  }
  const WHITE_TEX = makeFallbackTex();

  function createMesh(pos, nor, idx, col = null, uv = null) {
    const pb = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, pb); gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(pos), gl.STATIC_DRAW);
    const nb = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, nb); gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(nor), gl.STATIC_DRAW);
    const cb = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, cb);
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(col || new Array(pos.length).fill(1)), gl.STATIC_DRAW);
    const uvb = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, uvb);
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(uv || new Array((pos.length / 3) * 2).fill(0.5)), gl.STATIC_DRAW);
    const ib = gl.createBuffer(); gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, ib);
    gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, new Uint16Array(idx), gl.STATIC_DRAW);
    return { pb, nb, cb, uvb, ib, count: idx.length, idxType: gl.UNSIGNED_SHORT };
  }
  function makeSphereMesh(rx, ry, rz, segU = 18, segV = 12) {
    const pos = [], nor = [], uv = [], idx = [];
    for (let iv = 0; iv <= segV; iv++) {
      const v = iv / segV, phi = v * Math.PI, sp = Math.sin(phi), cp = Math.cos(phi);
      for (let iu = 0; iu <= segU; iu++) {
        const u = iu / segU, th = (u - 0.5) * Math.PI * 2, st = Math.sin(th), ct = Math.cos(th);
        pos.push(rx * sp * st, ry * cp, rz * sp * ct);
        const n = V3.norm([sp * st / rx, cp / ry, sp * ct / rz]);
        nor.push(n[0], n[1], n[2]); uv.push(u, v);
      }
    }
    for (let iv = 0; iv < segV; iv++) for (let iu = 0; iu < segU; iu++) {
      const a = iv*(segU+1)+iu, b = a+1, c = a+segU+1, d = c+1;
      idx.push(a, c, b, b, c, d);
    }
    return createMesh(pos, nor, idx, null, uv);
  }
  function makeCapsuleMesh(rTop, rBot, len, y0 = 0, segU = 16, segV = 8) {
    const pos = [], nor = [], uv = [], idx = [];
    for (let iv = 0; iv <= segV; iv++) {
      const t = iv / segV, y = y0 + t * len, cap = Math.sin(t * Math.PI);
      const r = (rBot + (rTop - rBot) * t) * Math.pow(Math.max(0.08, cap), 0.25);
      for (let iu = 0; iu <= segU; iu++) {
        const u = iu / segU, th = (u - 0.5) * Math.PI * 2, st = Math.sin(th), ct = Math.cos(th);
        pos.push(r * st, y, r * ct);
        const n = V3.norm([st, (t - 0.5) * 0.4 * (1 - cap), ct]);
        nor.push(n[0], n[1], n[2]); uv.push(u, 1 - t);
      }
    }
    for (let iv = 0; iv < segV; iv++) for (let iu = 0; iu < segU; iu++) {
      const a = iv*(segU+1)+iu, b = a+1, c = a+segU+1, d = c+1;
      idx.push(a, b, c, b, d, c);
    }
    return createMesh(pos, nor, idx, null, uv);
  }


  // Procedural glossy red boxing glove & white athletic wrap textures (canvas-painted!)
  function makeCanvasTex(w, h, fn) {
    const c = document.createElement('canvas'); c.width = w; c.height = h;
    fn(c.getContext('2d'), w, h);
    const t = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, t);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, c);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
    return t;
  }
  const TEX_GLOVE = makeCanvasTex(128, 128, (ctx, w, h) => {
    const g = ctx.createLinearGradient(0, 0, 0, h);
    g.addColorStop(0, '#e62638'); g.addColorStop(0.55, '#c41628'); g.addColorStop(1, '#8c0d1c');
    ctx.fillStyle = g; ctx.fillRect(0, 0, w, h);
    ctx.fillStyle = 'rgba(255,190,196,0.28)';
    ctx.beginPath(); ctx.ellipse(w*0.5, h*0.30, w*0.26, h*0.18, 0, 0, Math.PI*2); ctx.fill();
    ctx.strokeStyle = 'rgba(80,8,16,0.55)'; ctx.lineWidth = 3;
    ctx.beginPath(); ctx.arc(w*0.5, h*0.62, w*0.28, 0.2, Math.PI - 0.2); ctx.stroke();
  });
  const TEX_WRAP = makeCanvasTex(128, 128, (ctx, w, h) => {
    ctx.fillStyle = '#f2f1f6'; ctx.fillRect(0, 0, w, h);
    for (let y = 0; y < h; y += 18) {
      ctx.strokeStyle = '#c8c4d4'; ctx.lineWidth = 2.5;
      ctx.beginPath(); ctx.moveTo(0, y); ctx.lineTo(w, y + 6); ctx.stroke();
    }
    ctx.fillStyle = '#bf1828'; ctx.fillRect(0, 0, w, h * 0.18);
  });

  // Exact equal-sized boxing glove geometry (sized cleanly to Sakura's forearms)
  const GLOVE_MESH = {
    glove: makeSphereMesh(0.056, 0.064, 0.066, 18, 14),
    gloveThumb: makeSphereMesh(0.022, 0.032, 0.026, 12, 8),
    gloveCuff: makeCapsuleMesh(0.033, 0.030, 0.072, -0.068, 14, 6),
  };

  // Sculpted 3D Anime Twintail Hair Strand & Gold Ribbon Meshes (matches 2D Sakura's pink twintails & gold ribbons!)
  function makeCurvedHairMesh(len, rBase, curveOut, curveBack, segU = 14, segV = 16) {
    const pos = [], nor = [], uv = [], idx = [];
    for (let iv = 0; iv <= segV; iv++) {
      const t = iv / segV; // 0 = ribbon tie root, 1 = tapered hair tip
      // Sweeps smoothly outward then gently curves down like 2D Sakura's anime twintails!
      const cx = curveOut * (0.45 * Math.sin(t * Math.PI * 0.75) + 0.85 * Math.pow(t, 0.85));
      const cy = -len * Math.pow(t, 1.08);
      const cz = curveBack * Math.sin(t * Math.PI * 0.7);
      const rad = rBase * (0.58 + 0.62 * Math.sin(Math.min(1, t * 1.1) * Math.PI)) * (1.0 - 0.90 * Math.pow(t, 1.7));
      const rx = Math.max(0.002, rad * 1.15), rz = Math.max(0.002, rad * 0.82);
      for (let iu = 0; iu <= segU; iu++) {
        const u = iu / segU, th = u * Math.PI * 2;
        const ct = Math.cos(th), st = Math.sin(th);
        pos.push(cx + rx * ct, cy, cz + rz * st);
        // Outward-facing normal biased slightly forward (+Z) & upward (+Y) for bright anime hair cel lighting!
        const n = V3.norm([ct, 0.35, st + 0.45]);
        nor.push(n[0], n[1], n[2]); uv.push(u, t);
      }
    }
    for (let iv = 0; iv < segV; iv++) for (let iu = 0; iu < segU; iu++) {
      const a = iv * (segU + 1) + iu, b = a + 1, c = a + segU + 1, d = c + 1;
      idx.push(a, b, c, b, d, c);
    }
    return createMesh(pos, nor, idx, null, uv);
  }
  const TEX_HAIR = makeCanvasTex(128, 128, (ctx, w, h) => {
    const g = ctx.createLinearGradient(0, 0, 0, h);
    g.addColorStop(0.00, '#e84874');
    g.addColorStop(0.24, '#ff6490');
    g.addColorStop(0.45, '#ff8eb0'); // bright anime halo sheen matching remapped bangs!
    g.addColorStop(0.72, '#f0527c');
    g.addColorStop(1.00, '#d43a64');
    ctx.fillStyle = g; ctx.fillRect(0, 0, w, h);
    ctx.strokeStyle = 'rgba(155, 28, 64, 0.22)'; ctx.lineWidth = 2;
    for (let x = 8; x < w; x += 14) { ctx.beginPath(); ctx.moveTo(x, 0); ctx.lineTo(x, h); ctx.stroke(); }
  });
  const TEX_RIBBON = makeCanvasTex(64, 64, (ctx, w, h) => {
    const g = ctx.createLinearGradient(0, 0, w, h);
    g.addColorStop(0, '#ffe878'); g.addColorStop(0.55, '#f2c138'); g.addColorStop(1, '#cf901a');
    ctx.fillStyle = g; ctx.fillRect(0, 0, w, h);
  });
  const TWINTAIL_MESH = {
    mainP: makeCurvedHairMesh(0.34, 0.044,  0.145, -0.035), // flares toward +X
    mainN: makeCurvedHairMesh(0.34, 0.044, -0.145, -0.035), // flares toward -X
    subP:  makeCurvedHairMesh(0.28, 0.032,  0.195, -0.015),
    subN:  makeCurvedHairMesh(0.28, 0.032, -0.195, -0.015),
    backP: makeCurvedHairMesh(0.31, 0.034,  0.095, -0.065),
    backN: makeCurvedHairMesh(0.31, 0.034, -0.095, -0.065),
    bowKnot: makeSphereMesh(0.015, 0.015, 0.012, 12, 8),
    bowLoop: makeSphereMesh(0.024, 0.014, 0.011, 12, 8),
    bowTailP: makeCurvedHairMesh(0.16, 0.012,  0.095, 0.005, 8, 10),
    bowTailN: makeCurvedHairMesh(0.16, 0.012, -0.095, 0.005, 8, 10),
  };

  let vrmAvatar = null;
  let cam = { eye: [0, 1.25, 1.55], target: [0, 1.25, 0], dist: 1.55, fovDeg: 22 };

  // Dummy human shim for glb_block compatibility (not used in Normal 3D mode)
  const human = {
    rootRest: [0, 0.896, 0], rootPos: [0, 0.896, 0],
    rebuildSoftAbdomen() {},
    joints: { lumbar_lower:{off:[0,0,0]}, lumbar_upper:{off:[0,0,0]}, ribcage:{off:[0,0,0]}, neck:{off:[0,0,0]}, head:{off:[0,0,0]} },
    reset() {},
  };
  const CAM_PRESETS = [{dist:1.55}, {dist:1.55}, {dist:1.55}, {dist:1.55}];
  let vrmStatusText = '';

  function readAccessor(gltf, bin, accIdx) {
    const acc = gltf.accessors[accIdx];
    const bv = gltf.bufferViews[acc.bufferView];
    const byteOff = (bv.byteOffset || 0) + (acc.byteOffset || 0);
    const nComp = { SCALAR:1, VEC2:2, VEC3:3, VEC4:4, MAT4:16 }[acc.type];
    const Ctor = { 5120:Int8Array, 5121:Uint8Array, 5122:Int16Array, 5123:Uint16Array, 5125:Uint32Array, 5126:Float32Array }[acc.componentType];
    const bpe = Ctor.BYTES_PER_ELEMENT;
    const stride = bv.byteStride || (nComp * bpe);
    const out = new Ctor(acc.count * nComp);
    if (stride === nComp * bpe) {
      out.set(new Ctor(bin.buffer, bin.byteOffset + byteOff, acc.count * nComp));
    } else {
      const dv = new DataView(bin.buffer, bin.byteOffset);
      for (let i = 0; i < acc.count; i++) {
        const base = byteOff + i * stride;
        for (let k = 0; k < nComp; k++) {
          const p = base + k * bpe;
          if (acc.componentType === 5126) out[i*nComp+k] = dv.getFloat32(p, true);
          else if (acc.componentType === 5123) out[i*nComp+k] = dv.getUint16(p, true);
          else if (acc.componentType === 5125) out[i*nComp+k] = dv.getUint32(p, true);
          else if (acc.componentType === 5121) out[i*nComp+k] = dv.getUint8(p);
          else if (acc.componentType === 5122) out[i*nComp+k] = dv.getInt16(p, true);
        }
      }
    }
    return { data: out, count: acc.count, nComp, componentType: acc.componentType, min: acc.min, max: acc.max };
  }

  function loadGLBFromArrayBuffer(ab, label = 'Custom VRM') {
    const dv = new DataView(ab);
    if (dv.getUint32(0, true) !== 0x46546C67) throw new Error('Invalid GLB/VRM header');
    const jsonLen = dv.getUint32(12, true);
    const gltf = JSON.parse(new TextDecoder('utf-8').decode(new Uint8Array(ab, 20, jsonLen)));
    const binOff = 20 + jsonLen;
    const binLen = dv.getUint32(binOff, true);
    const bin = new Uint8Array(ab, binOff + 8, binLen);

    const isVrm0 = !!(gltf.extensions && gltf.extensions.VRM);
    const isVrm1 = !!(gltf.extensions && gltf.extensions.VRMC_vrm);
    const flipZ = isVrm0 ? -1 : 1; // VRM0 faces -Z -> rotate 180 deg around Y to face +Z camera!

    // 1. Identify per-image material roles so we match 2D Sakura's exact Blue Eyes, Pink-Rose Hair & Warm Peach Skin!
    const imgRoles = {};
    for (const m of (gltf.materials || [])) {
      const pbr = m.pbrMetallicRoughness || {};
      if (pbr.baseColorTexture && gltf.textures && gltf.textures[pbr.baseColorTexture.index]) {
        const srcIdx = gltf.textures[pbr.baseColorTexture.index].source;
        const nm = (m.name || '').toLowerCase();
        if (nm.includes('eyeiris')) imgRoles[srcIdx] = 'iris';
        else if (nm.includes('hair') || nm.includes('brow')) imgRoles[srcIdx] = 'hair';
        else if (nm.includes('skin')) imgRoles[srcIdx] = 'skin';
      }
    }

    const texPromises = [];
    const bytesToDataUrl = (u8, mime) => {
      let s = '';
      const CHUNK = 8192;
      for (let i = 0; i < u8.length; i += CHUNK) {
        s += String.fromCharCode.apply(null, u8.subarray(i, Math.min(u8.length, i + CHUNK)));
      }
      return `data:${mime || 'image/png'};base64,${btoa(s)}`;
    };

    const glTextures = (gltf.images || []).map((im, imgIdx) => {
      const tex = makeFallbackTex([255, 255, 255, 255]);
      const role = imgRoles[imgIdx] || '';
      if (im.bufferView !== undefined) {
        const bv = gltf.bufferViews[im.bufferView];
        const raw = bin.subarray(bv.byteOffset || 0, (bv.byteOffset || 0) + bv.byteLength);
        const dataUrl = bytesToDataUrl(raw, im.mimeType || 'image/png');
        const p = new Promise(resolve => {
          const img = new Image();
          img.onload = () => {
            let srcElem = img;
            if (role === 'iris' || role === 'hair' || role === 'skin') {
              try {
                const c = document.createElement('canvas');
                c.width = img.width; c.height = img.height;
                const c2 = c.getContext('2d');
                c2.drawImage(img, 0, 0);
                const id = c2.getImageData(0, 0, c.width, c.height);
                const d = id.data;
                for (let k = 0; k < d.length; k += 4) {
                  if (d[k + 3] < 8) continue;
                  const r = d[k], g = d[k + 1], b = d[k + 2];
                  if (role === 'iris') {
                    const lum = 0.299 * r + 0.587 * g + 0.114 * b;
                    const sat = Math.max(r, g, b) - Math.min(r, g, b);
                    if (sat > 14 && lum < 230) {
                      d[k]     = Math.min(255, Math.round(lum * 0.24));
                      d[k + 1] = Math.min(255, Math.round(lum * 0.68 + 18));
                      d[k + 2] = Math.min(255, Math.round(lum * 1.48 + 52));
                    }
                  } else if (role === 'hair') {
                    const lum = 0.299 * r + 0.587 * g + 0.114 * b;
                    d[k]     = Math.min(255, Math.round(r * 1.24 + 54));
                    d[k + 1] = Math.min(255, Math.round(g * 0.92 + 26 + lum * 0.10));
                    d[k + 2] = Math.min(255, Math.round(b * 1.15 + 48 + lum * 0.12));
                  } else if (role === 'skin') {
                    d[k]     = Math.min(255, Math.round(r * 1.00));
                    d[k + 1] = Math.min(255, Math.round(g * 0.93));
                    d[k + 2] = Math.min(255, Math.round(b * 0.87));
                  }
                }
                c2.putImageData(id, 0, 0);
                srcElem = c;
              } catch (e) {
                srcElem = img; // Fallback cleanly to original skin/hair texture if canvas readback is restricted
              }
            }
            gl.bindTexture(gl.TEXTURE_2D, tex);
            gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, srcElem);
            gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
            gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
            gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
            gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
            resolve();
          };
          img.onerror = () => resolve();
          img.src = dataUrl;
        });
        texPromises.push(p);
      }
      return tex;
    });

    // 2. Parse materials & VRM renderQueue
    const vrmMatProps = (isVrm0 && gltf.extensions.VRM.materialProperties) || [];
    const materials = (gltf.materials || []).map((m, idx) => {
      const pbr = m.pbrMetallicRoughness || {};
      let tex = WHITE_TEX;
      if (pbr.baseColorTexture && gltf.textures && gltf.textures[pbr.baseColorTexture.index]) {
        const srcIdx = gltf.textures[pbr.baseColorTexture.index].source;
        if (srcIdx !== undefined && glTextures[srcIdx]) tex = glTextures[srcIdx];
      }
      const alphaMode = m.alphaMode || 'OPAQUE';
      const alphaCut = alphaMode === 'MASK' ? (m.alphaCutoff !== undefined ? m.alphaCutoff : 0.5) : 0.0;
      const mp = vrmMatProps[idx];
      const renderQ = mp && mp.renderQueue ? mp.renderQueue : (alphaMode === 'BLEND' ? 3000 : (alphaMode === 'MASK' ? 2450 : 2000));
      const nm = (m.name || '').toLowerCase();
      const isFace = nm.includes('face') || nm.includes('eye') || nm.includes('brow') || nm.includes('mouth');
      return {
        name: m.name || ('mat_' + idx),
        tex,
        hasTex: tex !== WHITE_TEX,
        color: pbr.baseColorFactor ? pbr.baseColorFactor.slice(0, 3) : [1,1,1],
        alpha: pbr.baseColorFactor ? pbr.baseColorFactor[3] : 1.0,
        alphaMode, alphaCut,
        doubleSided: !!m.doubleSided || nm.includes('hair') || nm.includes('eyelash') || nm.includes('eyeline'),
        renderQ, isFace
      };
    });

    // 3. Parse Node Hierarchy & Humanoid Bone Map
    const nodes = (gltf.nodes || []).map((n, idx) => ({
      idx, name: n.name || ('node_' + idx),
      parent: -1, children: n.children || [],
      t0: n.translation ? [...n.translation] : [0,0,0],
      q0: n.rotation ? [...n.rotation] : [0,0,0,1],
      s0: n.scale ? [...n.scale] : [1,1,1],
      mesh: n.mesh !== undefined ? n.mesh : -1,
      skin: n.skin !== undefined ? n.skin : -1,
      wPos: [0,0,0], wBasis: [1,0,0,0,1,0,0,0,1], wMat: mat4Identity(),
      bindPos: [0,0,0],
    }));
    nodes.forEach(n => n.children.forEach(c => { if (nodes[c]) nodes[c].parent = n.idx; }));

    const boneMap = {};
    if (isVrm0 && gltf.extensions.VRM.humanoid) {
      for (const hb of (gltf.extensions.VRM.humanoid.humanBones || [])) boneMap[hb.bone] = hb.node;
    } else if (isVrm1 && gltf.extensions.VRMC_vrm.humanoid) {
      const hb = gltf.extensions.VRMC_vrm.humanoid.humanBones || {};
      for (const k of Object.keys(hb)) boneMap[k] = hb[k].node;
    } else {
      // Heuristic fallback for plain Mixamo/Blender humanoid GLBs!
      const hints = {
        hips: /hips|pelvis/i, spine: /^.*spine$/i, chest: /spine1|chest/i, upperChest: /spine2|upperchest/i,
        neck: /neck/i, head: /head/i,
        leftShoulder: /l.*shoulder|shoulder.*l|leftshoulder/i, rightShoulder: /r.*shoulder|shoulder.*r|rightshoulder/i,
        leftUpperArm: /l.*upperarm|leftarm|upperarm.*l/i, rightUpperArm: /r.*upperarm|rightarm|upperarm.*r/i,
        leftLowerArm: /l.*lowerarm|leftforearm|lowerarm.*l/i, rightLowerArm: /r.*lowerarm|rightforearm|lowerarm.*r/i,
        leftHand: /l.*hand|lefthand/i, rightHand: /r.*hand|righthand/i,
        leftUpperLeg: /l.*upleg|l.*upperleg|leftupleg/i, rightUpperLeg: /r.*upleg|r.*upperleg|rightupleg/i,
        leftLowerLeg: /l.*leg$|l.*lowerleg|leftleg/i, rightLowerLeg: /r.*leg$|r.*lowerleg|rightleg/i,
      };
      for (const [bk, rx] of Object.entries(hints)) {
        const hit = nodes.find(n => rx.test(n.name));
        if (hit) boneMap[bk] = hit.idx;
      }
    }

    // Collect hair spring bone chains for dynamic whip!
    const springBones = [];
    if (isVrm0 && gltf.extensions.VRM.secondaryAnimation) {
      const addChain = (ni, depth) => {
        if (ni < 0 || !nodes[ni] || depth > 5) return;
        springBones.push({ idx: ni, depth });
        for (const c of nodes[ni].children) addChain(c, depth + 1);
      };
      for (const bg of (gltf.extensions.VRM.secondaryAnimation.boneGroups || [])) {
        for (const bi of (bg.bones || [])) {
          if (nodes[bi] && /hair/i.test(nodes[bi].name)) addChain(bi, 1);
        }
      }
    }

    // Compute exact bind-pose world positions (in +Z-front world space!)
    const rootRotM = flipZ < 0 ? [-1,0,0, 0,1,0, 0,0,-1] : [1,0,0, 0,1,0, 0,0,1];
    const evalBind = (i, vis) => {
      if (vis[i]) return; vis[i] = 1;
      const n = nodes[i];
      const lb = mat3FromQuat(n.q0);
      if (n.parent < 0) {
        n.wBasis = mat3Mul(rootRotM, lb);
        n.bindPos = mat3MulV(rootRotM, n.t0);
      } else {
        evalBind(n.parent, vis);
        const p = nodes[n.parent];
        n.bindPos = V3.add(p.bindPos, mat3MulV(p.wBasis, n.t0));
        n.wBasis = mat3Mul(p.wBasis, lb);
      }
    };
    const vis0 = new Uint8Array(nodes.length);
    for (let i = 0; i < nodes.length; i++) evalBind(i, vis0);

    // Measure VRM exact anatomy heights (auto-calibrates physics & waist-up close-up camera!)
    const hipsY  = boneMap.hips !== undefined ? nodes[boneMap.hips].bindPos[1] : 0.90;
    const chestY = boneMap.chest !== undefined ? nodes[boneMap.chest].bindPos[1] : hipsY + 0.17;
    const upperY = boneMap.upperChest !== undefined ? nodes[boneMap.upperChest].bindPos[1] : chestY + 0.11;
    const headY  = boneMap.head !== undefined ? nodes[boneMap.head].bindPos[1] : upperY + 0.18;
    const abMinY = hipsY + 0.005;
    const abMaxY = Math.max(abMinY + 0.16, upperY - 0.005);

    // 4. Parse Skins (Inverse Bind Matrices)
    const skins = (gltf.skins || []).map(sk => {
      const ibmData = sk.inverseBindMatrices !== undefined ? readAccessor(gltf, bin, sk.inverseBindMatrices).data : null;
      const ibms = sk.joints.map((_, ji) => {
        if (!ibmData) return mat4Identity();
        return new Float32Array(ibmData.subarray(ji * 16, ji * 16 + 16));
      });
      return { joints: sk.joints, ibms, mats: sk.joints.map(() => mat4Identity()) };
    });

    // 5. Parse BlendShape Expression Preset Map (VRM 0.x & VRM 1.0)
    const exprBinds = {}; // presetName (lowercase) -> [{ meshIdx, targetIdx, weight }]
    if (isVrm0 && gltf.extensions.VRM.blendShapeMaster) {
      for (const g of (gltf.extensions.VRM.blendShapeMaster.blendShapeGroups || [])) {
        const key = (g.presetName && g.presetName !== 'unknown' ? g.presetName : g.name || '').toLowerCase();
        exprBinds[key] = (g.binds || []).map(b => ({ mesh: b.mesh, index: b.index, weight: (b.weight || 100) / 100 }));
      }
    } else if (isVrm1 && gltf.extensions.VRMC_vrm.expressions) {
      const pr = gltf.extensions.VRMC_vrm.expressions.preset || {};
      const alias = { aa:'a', ih:'i', ou:'u', ee:'e', oh:'o', sad:'sorrow' };
      for (const [k, v] of Object.entries(pr)) {
        const key = alias[k] || k.toLowerCase();
        exprBinds[key] = (v.morphTargetBinds || []).map(b => {
          const mn = nodes[b.node];
          return { mesh: mn ? mn.mesh : -1, index: b.index, weight: b.weight !== undefined ? b.weight : 1.0 };
        });
      }
    }

    // 6. Parse Meshes with shared-vertex deduplication & Soft-Abdomen Cage Pre-binding!
    const drawGroups = []; // { meshIdx, skinIdx, vCount, basePos, baseNor, uv, joints4, weights4, targets, abBind, curPos, curNor, curCol, pb, nb, cb, uvb, prims }
    let maxMeshY = headY + 0.20;

    nodes.forEach(n => {
      if (n.mesh < 0) return;
      const mDef = gltf.meshes[n.mesh];
      if (!mDef || !mDef.primitives || !mDef.primitives.length) return;

      // Group primitives sharing identical POSITION accessor so we only skin each unique vertex buffer ONCE per frame!
      const byPosAcc = new Map();
      mDef.primitives.forEach(pr => {
        const pa = pr.attributes.POSITION;
        if (!byPosAcc.has(pa)) byPosAcc.set(pa, []);
        byPosAcc.get(pa).push(pr);
      });

      byPosAcc.forEach((prList, posAccIdx) => {
        const p0 = prList[0];
        const posA = readAccessor(gltf, bin, p0.attributes.POSITION);
        const norA = p0.attributes.NORMAL !== undefined ? readAccessor(gltf, bin, p0.attributes.NORMAL) : null;
        const uvA  = p0.attributes.TEXCOORD_0 !== undefined ? readAccessor(gltf, bin, p0.attributes.TEXCOORD_0) : null;
        const jA   = p0.attributes.JOINTS_0 !== undefined ? readAccessor(gltf, bin, p0.attributes.JOINTS_0) : null;
        const wA   = p0.attributes.WEIGHTS_0 !== undefined ? readAccessor(gltf, bin, p0.attributes.WEIGHTS_0) : null;
        const vCount = posA.count;

        if (posA.max && posA.max[1] > maxMeshY) maxMeshY = posA.max[1];

        // Load only morph targets referenced by our expression presets (fast & lean!)
        const usedT = new Set();
        Object.values(exprBinds).forEach(arr => arr.forEach(b => { if (b.mesh === n.mesh) usedT.add(b.index); }));
        const targets = {};
        if (p0.targets && p0.targets.length) {
          usedT.forEach(ti => {
            const tg = p0.targets[ti];
            if (tg && tg.POSITION !== undefined) targets[ti] = readAccessor(gltf, bin, tg.POSITION).data;
          });
        }

        // Precompute Real 3D Soft-Abdomen Vertex Cage bindings for torso skin vertices!
        // In VRM bind pose (before flipZ), x_world = flipZ*x, z_world = flipZ*z, y_world = y
        const abBind = [];
        const isBodyMesh = !/face|hair/i.test(mDef.name || '');
        if (isBodyMesh) {
          for (let vi = 0; vi < vCount; vi++) {
            const xw = posA.data[vi*3] * flipZ;
            const yw = posA.data[vi*3+1];
            const zw = posA.data[vi*3+2] * flipZ;
            if (yw >= abMinY && yw <= abMaxY && Math.abs(xw) < 0.165) {
              const h = (yw - abMinY) / (abMaxY - abMinY);
              const edgeFade = Math.sin(Math.min(1, Math.max(0, h)) * Math.PI);
              const theta = Math.atan2(xw, zw); // 0 = front belly (+Z), +PI/2 = +X left, -PI/2 = -X right (liver)
              const w = Math.pow(edgeFade, 0.55);
              if (w > 0.03) abBind.push({ vi, theta, h, w });
            }
          }
        }

        const curPos = new Float32Array(posA.data);
        const curNor = norA ? new Float32Array(norA.data) : new Float32Array(vCount * 3);
        const curCol = new Float32Array(vCount * 3).fill(1.0);

        const pb = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, pb); gl.bufferData(gl.ARRAY_BUFFER, curPos, gl.DYNAMIC_DRAW);
        const nb = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, nb); gl.bufferData(gl.ARRAY_BUFFER, curNor, gl.DYNAMIC_DRAW);
        const cb = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, cb); gl.bufferData(gl.ARRAY_BUFFER, curCol, gl.DYNAMIC_DRAW);
        const uvb = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, uvb);
        gl.bufferData(gl.ARRAY_BUFFER, uvA ? uvA.data : new Float32Array(vCount * 2), gl.STATIC_DRAW);

        const prims = prList.map(pr => {
          const idxA = readAccessor(gltf, bin, pr.indices);
          const ib = gl.createBuffer(); gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, ib);
          let idxArr = idxA.data, idxType = gl.UNSIGNED_SHORT;
          if (idxA.componentType === 5125) {
            if (vCount < 65536) { idxArr = new Uint16Array(idxA.data); idxType = gl.UNSIGNED_SHORT; }
            else if (extUint32) { idxType = gl.UNSIGNED_INT; }
            else { idxArr = new Uint16Array(idxA.data); idxType = gl.UNSIGNED_SHORT; }
          }
          gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, idxArr, gl.STATIC_DRAW);
          return { ib, count: idxA.count, idxType, mat: materials[pr.material] || materials[0] };
        });

        drawGroups.push({
          nodeIdx: n.idx, meshIdx: n.mesh, skinIdx: n.skin, name: mDef.name || '',
          vCount, basePos: posA.data, baseNor: norA ? norA.data : curNor,
          joints4: jA ? jA.data : null, weights4: wA ? wA.data : null,
          targets, abBind, curPos, curNor, curCol, pb, nb, cb, uvb, prims
        });
      });
    });


    // Telephoto 22deg Portrait Framing aligned 1:1 with 2D F01 (head crown below HUD pill, gold waistband at bottom edge!)
    const frameBot = hipsY + 0.045;
    const frameTop = maxMeshY + 0.025;
    const frameMidY = (frameBot + frameTop) * 0.5;
    const halfH = (frameTop - frameBot) * 0.5;
    const idealDist = (halfH / Math.tan((cam.fovDeg * Math.PI / 180) * 0.5)) + 0.08;
    cam.target = [0, frameMidY, 0];
    cam.dist = idealDist;

    const exprCur = { angry: 0.25, blink: 0, surprised: 0, sorrow: 0, a: 0, e: 0, o: 0, u: 0 };
    vrmAvatar = { isVrm0, isVrm1, flipZ, nodes, boneMap, springBones, skins, drawGroups, exprBinds, exprCur, hipsY, headY, maxMeshY, texPromises };
  }

  function drawMesh(mesh, modelMat, baseCol, alpha = 1.0, mode = 0.0, useVCol = 0.0, tex = null) {
    gl.uniformMatrix4fv(loc.uModel, false, modelMat);
    gl.uniform3fv(loc.uBaseCol, baseCol);
    gl.uniform1f(loc.uAlpha, alpha);
    gl.uniform1f(loc.uAlphaCut, 0.0);
    gl.uniform1f(loc.uMode, mode);
    gl.uniform1f(loc.uUseVCol, useVCol);
    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_2D, tex || WHITE_TEX);
    gl.uniform1i(loc.uTex, 0);
    gl.uniform1f(loc.uUseTex, tex ? 1.0 : 0.0);
    gl.bindBuffer(gl.ARRAY_BUFFER, mesh.pb); gl.enableVertexAttribArray(loc.aPos); gl.vertexAttribPointer(loc.aPos, 3, gl.FLOAT, false, 0, 0);
    gl.bindBuffer(gl.ARRAY_BUFFER, mesh.nb); gl.enableVertexAttribArray(loc.aNor); gl.vertexAttribPointer(loc.aNor, 3, gl.FLOAT, false, 0, 0);
    gl.bindBuffer(gl.ARRAY_BUFFER, mesh.cb); gl.enableVertexAttribArray(loc.aCol); gl.vertexAttribPointer(loc.aCol, 3, gl.FLOAT, false, 0, 0);
    gl.bindBuffer(gl.ARRAY_BUFFER, mesh.uvb); gl.enableVertexAttribArray(loc.aUV); gl.vertexAttribPointer(loc.aUV, 2, gl.FLOAT, false, 0, 0);
    gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, mesh.ib);
    gl.drawElements(gl.TRIANGLES, mesh.count, mesh.idxType || gl.UNSIGNED_SHORT, 0);
  }

  function updatePose(st) {
    if (!vrmAvatar) return;
    const av = vrmAvatar;
    const { nodes, boneMap, flipZ } = av;
    const rootRotM = flipZ < 0 ? [-1,0,0, 0,1,0, 0,0,-1] : [1,0,0, 0,1,0, 0,0,1];
    const fS = flipZ;

    const t = st.t || 0;
    const bp = st.breathPhase || (t * 2.9);
    const guardMode = st.guardMode || 'IDLE';
    const oppState = st.state || 'IDLE';
    const winded = st.winded || 0;
    const dizzy = st.dizzy || 0;
    const strikeProg = st.strikeProg || 0; // 0..1 during TELEGRAPH/STRIKE/RECOVER
    const strikeSide = st.strikeSide || 1; // 1=right, -1=left
    const dt = st.dt || (1 / 30);

    // Rhythmic 30fps boxer bounce, weave & breathing
    const bounce = Math.sin(bp * 2.0) * (winded > 0 ? 0.008 : 0.011);
    const swayX = Math.sin(bp * 1.0) * (dizzy > 0 ? 0.032 : 0.012);
    const chestLift = Math.sin(bp) * (winded > 0 ? 0.045 : 0.022);
    const torsoYaw = Math.sin(bp * 1.0) * 0.055 + (oppState === 'STRIKE' ? strikeSide * 0.22 * Math.sin(strikeProg * Math.PI) : 0);
    const torsoPitch = (guardMode === 'BODY' ? 0.09 : 0.04) + (winded > 0 ? 0.06 : 0) + chestLift;

    const localRotOverride = new Map();
    if (boneMap.spine !== undefined)      localRotOverride.set(boneMap.spine,      mat3FromEulerYXZ(torsoPitch * 0.45 * fS, torsoYaw * 0.5, swayX * 0.8 * fS));
    if (boneMap.chest !== undefined)      localRotOverride.set(boneMap.chest,      mat3FromEulerYXZ(torsoPitch * 0.55 * fS, torsoYaw * 0.5, swayX * 0.5 * fS));
    if (boneMap.upperChest !== undefined) localRotOverride.set(boneMap.upperChest, mat3FromEulerYXZ(-chestLift * 0.5 * fS, 0, 0));
    if (boneMap.neck !== undefined)       localRotOverride.set(boneMap.neck,       mat3FromEulerYXZ((-torsoPitch * 0.5 + 0.02) * fS, -torsoYaw * 0.5, -swayX * 0.6 * fS));
    if (boneMap.head !== undefined)       localRotOverride.set(boneMap.head,       mat3FromEulerYXZ((-torsoPitch * 0.4) * fS, -torsoYaw * 0.4, Math.sin(t * 6) * (dizzy > 0 ? 0.06 : 0) * fS));

    // Hair gentle bounce
    for (const sb of av.springBones) {
      const k = 0.22 + sb.depth * 0.14;
      localRotOverride.set(sb.idx, mat3FromEulerYXZ((-bounce * 3.5) * k * fS, 0, (-swayX * 3.2) * k * fS));
    }

    // Curl fingers inside gloves
    for (const side of ['left', 'right']) {
      const sgn = side === 'left' ? 1 : -1;
      for (const f of ['Index', 'Middle', 'Ring', 'Little']) {
        for (const seg of ['Proximal', 'Intermediate', 'Distal']) {
          const ni = boneMap[side + f + seg];
          if (ni !== undefined) localRotOverride.set(ni, mat3FromEulerYXZ(0, 0, sgn * 1.15 * fS));
        }
      }
    }

    // 1. FK pass for spine, head, legs & shoulders
    const hipsIdx = boneMap.hips !== undefined ? boneMap.hips : -1;
    const rootShift = [swayX, bounce, 0];
    const evalNode = (i, vis) => {
      if (vis[i]) return; vis[i] = 1;
      const n = nodes[i];
      const lb = localRotOverride.has(i) ? localRotOverride.get(i) : mat3FromQuat(n.q0);
      if (n.parent < 0) {
        n.wBasis = mat3Mul(rootRotM, lb);
        n.wPos = mat3MulV(rootRotM, n.t0);
      } else {
        evalNode(n.parent, vis);
        const p = nodes[n.parent];
        n.wPos = V3.add(p.wPos, mat3MulV(p.wBasis, n.t0));
        n.wBasis = mat3Mul(p.wBasis, lb);
      }
      if (i === hipsIdx) n.wPos = V3.add(n.wPos, rootShift);
      n.wMat = mat4FromBasisPosScale(n.wBasis, n.wPos, n.s0);
    };
    const vis1 = new Uint8Array(nodes.length);
    for (let i = 0; i < nodes.length; i++) evalNode(i, vis1);

    // 2. Symmetrical Anatomically-Connected Compact Pro-Boxer Guard Solver!
    // BOTH elbows tucked tightly to ribs (+-0.148m), BOTH gloves symmetrically raised at EQUAL Z (+0.175m) -> 100% EQUAL GLOVE SIZE!
    const chestN = nodes[boneMap.upperChest !== undefined ? boneMap.upperChest : boneMap.chest];
    const headN  = nodes[boneMap.head];
    const aimArm = (uName, lName, hName, elbowOff, handOff) => {
      const ui = boneMap[uName], li = boneMap[lName], hi = boneMap[hName];
      if (ui === undefined || li === undefined || hi === undefined || !chestN || !headN) return;
      const uN = nodes[ui], lN = nodes[li], hN = nodes[hi];
      const pN = nodes[uN.parent];
      const tgtElbow = V3.add(chestN.wPos, mat3MulV(chestN.wBasis, elbowOff));
      const tgtHand  = V3.add(headN.wPos,  mat3MulV(chestN.wBasis, handOff));

      const wantDirU = V3.norm(V3.sub(tgtElbow, uN.wPos));
      const wantLocU = mat3TransMulV(pN.wBasis, wantDirU);
      const rotU = mat3FromTwoVecs(lN.t0, wantLocU);
      uN.wBasis = mat3Mul(pN.wBasis, rotU);
      uN.wMat = mat4FromBasisPosScale(uN.wBasis, uN.wPos, uN.s0);

      lN.wPos = V3.add(uN.wPos, mat3MulV(uN.wBasis, lN.t0));
      const wantDirL = V3.norm(V3.sub(tgtHand, lN.wPos));
      const wantLocL = mat3TransMulV(uN.wBasis, wantDirL);
      const rotL = mat3FromTwoVecs(hN.t0, wantLocL);
      lN.wBasis = mat3Mul(uN.wBasis, rotL);
      lN.wMat = mat4FromBasisPosScale(lN.wBasis, lN.wPos, lN.s0);

      const prop = (idx) => {
        const nd = nodes[idx], par = nodes[nd.parent];
        const lb = localRotOverride.has(idx) ? localRotOverride.get(idx) : mat3FromQuat(nd.q0);
        nd.wPos = V3.add(par.wPos, mat3MulV(par.wBasis, nd.t0));
        nd.wBasis = mat3Mul(par.wBasis, lb);
        nd.wMat = mat4FromBasisPosScale(nd.wBasis, nd.wPos, nd.s0);
        for (const c of nd.children) prop(c);
      };
      for (const c of lN.children) prop(c);
    };

    const bobG = Math.sin(bp * 2.0) * 0.010;
    // Default compact orthodox high guard (symmetrical X & Z!)
    let rElb = [ 0.148 * -fS, -0.178, 0.075 * fS];
    let rHnd = [ 0.130 * -fS, -0.055 + bobG, 0.175 * fS];
    let lElb = [-0.148 * -fS, -0.178, 0.075 * fS];
    let lHnd = [-0.130 * -fS, -0.062 - bobG, 0.175 * fS];

    if (guardMode === 'HIGH') {
      rElb = [ 0.132 * -fS, -0.150, 0.095 * fS];
      rHnd = [ 0.088 * -fS, -0.008, 0.185 * fS];
      lElb = [-0.132 * -fS, -0.150, 0.095 * fS];
      lHnd = [-0.088 * -fS, -0.012, 0.185 * fS];
    } else if (guardMode === 'BODY') {
      rElb = [ 0.125 * -fS, -0.215, 0.085 * fS];
      rHnd = [ 0.092 * -fS, -0.155, 0.175 * fS];
      lElb = [-0.125 * -fS, -0.215, 0.085 * fS];
      lHnd = [-0.092 * -fS, -0.158, 0.175 * fS];
    } else if (guardMode === 'OPEN' || dizzy > 0) {
      rElb = [ 0.168 * -fS, -0.190, 0.060 * fS];
      rHnd = [ 0.162 * -fS, -0.095, 0.155 * fS];
      lElb = [-0.168 * -fS, -0.190, 0.060 * fS];
      lHnd = [-0.162 * -fS, -0.100, 0.155 * fS];
    }

    if (oppState === 'TELEGRAPH') {
      const w = Math.sin(Math.min(1, strikeProg) * Math.PI * 0.5);
      if (strikeSide > 0) { rElb[2] -= 0.06 * w * fS; rHnd[2] -= 0.07 * w * fS; }
      else                { lElb[2] -= 0.06 * w * fS; lHnd[2] -= 0.07 * w * fS; }
    } else if (oppState === 'STRIKE') {
      const ext = Math.sin(Math.min(1, strikeProg) * Math.PI);
      if (strikeSide > 0) {
        rElb = [ 0.11 * -fS, -0.11, (0.14 + 0.14 * ext) * fS];
        rHnd = [ 0.04 * -fS, -0.02, (0.19 + 0.28 * ext) * fS];
      } else {
        lElb = [-0.11 * -fS, -0.11, (0.14 + 0.14 * ext) * fS];
        lHnd = [-0.04 * -fS, -0.02, (0.19 + 0.28 * ext) * fS];
      }
    }

    aimArm('rightUpperArm', 'rightLowerArm', 'rightHand', rElb, rHnd);
    aimArm('leftUpperArm',  'leftLowerArm',  'leftHand',  lElb, lHnd);

    // 3. Eye gaze lock onto challenger
    if (headN) {
      const oppPos = [0, headN.wPos[1] + 0.01, 1.50];
      const toOppW = V3.norm(V3.sub(oppPos, headN.wPos));
      const toOppL = mat3TransMulV(headN.wBasis, toOppW);
      const fwdZ = Math.max(0.15, toOppL[2] * fS);
      const eyeYaw = Math.max(-0.20, Math.min(0.20, Math.atan2(toOppL[0] * fS, fwdZ)));
      const eyePitch = Math.max(-0.14, Math.min(0.14, -Math.atan2(toOppL[1], fwdZ)));
      const eyeRot = mat3FromEulerYXZ(eyePitch * fS, eyeYaw, 0);
      for (const eName of ['leftEye', 'rightEye']) {
        const ei = boneMap[eName];
        if (ei === undefined) continue;
        const eN = nodes[ei], pN = nodes[eN.parent];
        eN.wPos = V3.add(pN.wPos, mat3MulV(pN.wBasis, eN.t0));
        eN.wBasis = mat3Mul(pN.wBasis, eyeRot);
        eN.wMat = mat4FromBasisPosScale(eN.wBasis, eN.wPos, eN.s0);
      }
    }

    // 4. Skin joint matrices & facial blendshapes
    for (const sk of av.skins) {
      for (let ji = 0; ji < sk.joints.length; ji++) mat4Mul(nodes[sk.joints[ji]].wMat, sk.ibms[ji], sk.mats[ji]);
    }
    const blinkP = (t % 3.8) > 3.66 ? Math.sin(((t % 3.8) - 3.66) / 0.14 * Math.PI) : 0;
    const tgt = { angry: 0.34, blink: blinkP, surprised: 0, sorrow: 0, a: 0, e: 0, o: 0, u: 0 };
    if (dizzy > 0) { tgt.surprised = 0.50; tgt.a = 0.35; tgt.angry = 0; }
    else if (winded > 0) { tgt.angry = 0.55; tgt.o = 0.35; tgt.sorrow = 0.25; }
    const lr = Math.min(1, dt * 12);
    for (const k of Object.keys(tgt)) av.exprCur[k] += (tgt[k] - av.exprCur[k]) * lr;

    for (const g of av.drawGroups) {
      const { vCount, basePos, baseNor, joints4, weights4, curPos, curNor, curCol } = g;
      curPos.set(basePos); curNor.set(baseNor); curCol.fill(1.0);
      if (Object.keys(g.targets).length > 0) {
        for (const [preset, wVal] of Object.entries(av.exprCur)) {
          if (wVal < 0.005) continue;
          const binds = av.exprBinds[preset];
          if (!binds) continue;
          for (const b of binds) {
            if (b.mesh !== g.meshIdx) continue;
            const tData = g.targets[b.index];
            if (!tData) continue;
            const w = wVal * b.weight;
            for (let k = 0; k < tData.length; k++) curPos[k] += tData[k] * w;
          }
        }
      }
      if (g.skinIdx >= 0 && joints4 && weights4) {
        const mats = av.skins[g.skinIdx].mats;
        for (let vi = 0; vi < vCount; vi++) {
          const i3 = vi * 3, i4 = vi * 4;
          const px = curPos[i3], py = curPos[i3+1], pz = curPos[i3+2];
          const nx = curNor[i3], ny = curNor[i3+1], nz = curNor[i3+2];
          let ox = 0, oy = 0, oz = 0, onx = 0, ony = 0, onz = 0;
          for (let k = 0; k < 4; k++) {
            const w = weights4[i4 + k];
            if (w <= 0.0001) continue;
            const m = mats[joints4[i4 + k]];
            ox  += (m[0]*px + m[4]*py + m[8]*pz  + m[12]) * w;
            oy  += (m[1]*px + m[5]*py + m[9]*pz  + m[13]) * w;
            oz  += (m[2]*px + m[6]*py + m[10]*pz + m[14]) * w;
            onx += (m[0]*nx + m[4]*ny + m[8]*nz) * w;
            ony += (m[1]*nx + m[5]*ny + m[9]*nz) * w;
            onz += (m[2]*nx + m[6]*ny + m[10]*nz) * w;
          }
          curPos[i3] = ox; curPos[i3+1] = oy; curPos[i3+2] = oz;
          const nl = Math.hypot(onx, ony, onz) || 1;
          curNor[i3] = onx / nl; curNor[i3+1] = ony / nl; curNor[i3+2] = onz / nl;
        }
      } else {
        const m = nodes[g.nodeIdx].wMat;
        for (let vi = 0; vi < vCount; vi++) {
          const i3 = vi * 3;
          const px = curPos[i3], py = curPos[i3+1], pz = curPos[i3+2];
          curPos[i3]   = m[0]*px + m[4]*py + m[8]*pz  + m[12];
          curPos[i3+1] = m[1]*px + m[5]*py + m[9]*pz  + m[13];
          curPos[i3+2] = m[2]*px + m[6]*py + m[10]*pz + m[14];
        }
      }
      gl.bindBuffer(gl.ARRAY_BUFFER, g.pb); gl.bufferSubData(gl.ARRAY_BUFFER, 0, curPos);
      gl.bindBuffer(gl.ARRAY_BUFFER, g.nb); gl.bufferSubData(gl.ARRAY_BUFFER, 0, curNor);
      gl.bindBuffer(gl.ARRAY_BUFFER, g.cb); gl.bufferSubData(gl.ARRAY_BUFFER, 0, curCol);
    }
  }

  function renderScene(panX = 0) {
    if (!vrmAvatar) return;
    cam.eye = [cam.target[0] + panX, cam.target[1] + 0.02, cam.target[2] + cam.dist];
    const proj = mat4Perspective(cam.fovDeg * Math.PI / 180, W / H, 0.05, 25.0);
    const view = mat4LookAt(cam.eye, [cam.target[0] + panX * 0.4, cam.target[1], cam.target[2]], [0, 1, 0]);
    const vp = mat4Mul(proj, view);

    gl.viewport(0, 0, W, H);
    gl.clearColor(0, 0, 0, 0);
    gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
    gl.enable(gl.DEPTH_TEST);
    gl.enable(gl.BLEND);
    gl.blendFuncSeparate(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA, gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
    gl.useProgram(prog);
    gl.uniformMatrix4fv(loc.uVP, false, vp);
    gl.uniform3fv(loc.uCamPos, cam.eye);

    const av = vrmAvatar;
    const drawList = [];
    for (const g of av.drawGroups) for (const pr of g.prims) drawList.push({ g, pr, q: pr.mat.renderQ });
    drawList.sort((a, b) => a.q - b.q);

    gl.uniformMatrix4fv(loc.uModel, false, mat4Identity());
    let lastG = null;
    for (const item of drawList) {
      const { g, pr } = item;
      const m = pr.mat;
      const isBlend = (m.alphaMode === 'BLEND');
      gl.depthMask(!isBlend);
      if (m.doubleSided) gl.disable(gl.CULL_FACE); else gl.enable(gl.CULL_FACE);
      if (g !== lastG) {
        gl.bindBuffer(gl.ARRAY_BUFFER, g.pb); gl.enableVertexAttribArray(loc.aPos); gl.vertexAttribPointer(loc.aPos, 3, gl.FLOAT, false, 0, 0);
        gl.bindBuffer(gl.ARRAY_BUFFER, g.nb); gl.enableVertexAttribArray(loc.aNor); gl.vertexAttribPointer(loc.aNor, 3, gl.FLOAT, false, 0, 0);
        gl.bindBuffer(gl.ARRAY_BUFFER, g.cb); gl.enableVertexAttribArray(loc.aCol); gl.vertexAttribPointer(loc.aCol, 3, gl.FLOAT, false, 0, 0);
        gl.bindBuffer(gl.ARRAY_BUFFER, g.uvb); gl.enableVertexAttribArray(loc.aUV); gl.vertexAttribPointer(loc.aUV, 2, gl.FLOAT, false, 0, 0);
        lastG = g;
      }
      gl.uniform3fv(loc.uBaseCol, m.color);
      gl.uniform1f(loc.uAlpha, m.alpha);
      gl.uniform1f(loc.uAlphaCut, m.alphaCut);
      gl.uniform1f(loc.uMode, m.isFace ? 0.25 : 0.0);
      gl.uniform1f(loc.uUseVCol, 0.0);
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, m.hasTex ? m.tex : WHITE_TEX);
      gl.uniform1i(loc.uTex, 0);
      gl.uniform1f(loc.uUseTex, m.hasTex ? 1.0 : 0.0);
      gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, pr.ib);
      gl.drawElements(gl.TRIANGLES, pr.count, pr.idxType, 0);
    }
    gl.depthMask(true);
    gl.disable(gl.CULL_FACE);

    // Mount Equal-Sized Glossy Red 3D Boxing Gloves + White Wraps onto rightHand & leftHand
    const mountGlove = (handName, foreName, side) => {
      const hi = av.boneMap[handName], fi = av.boneMap[foreName];
      if (hi === undefined || fi === undefined) return;
      const hN = av.nodes[hi], fN = av.nodes[fi];
      const dirY = V3.norm(V3.sub(hN.wPos, fN.wPos));
      const refF = Math.abs(dirY[2]) < 0.9 ? [0,0,1] : [1,0,0];
      const dirX = V3.norm(V3.cross(dirY, refF));
      const dirZ = V3.cross(dirX, dirY);
      const gb = [dirX[0],dirX[1],dirX[2], dirY[0],dirY[1],dirY[2], dirZ[0],dirZ[1],dirZ[2]];
      const cuffP = V3.add(hN.wPos, V3.mul(dirY, 0.006));
      const fistP = V3.add(hN.wPos, V3.mul(dirY, 0.058));
      drawMesh(GLOVE_MESH.gloveCuff, mat4FromBasisPosScale(gb, cuffP, [1,1,1]), [1,1,1], 1.0, 0.25, 0.0, TEX_WRAP);
      drawMesh(GLOVE_MESH.glove,     mat4FromBasisPosScale(gb, fistP, [1,1,1]), [1,1,1], 1.0, 0.0, 0.0, TEX_GLOVE);
      const thP = V3.add(fistP, mat3MulV(gb, [side * 0.042, -0.008, 0.028]));
      drawMesh(GLOVE_MESH.gloveThumb, mat4FromBasisPosScale(gb, thP, [1,1,1]), [1,1,1], 1.0, 0.0, 0.0, TEX_GLOVE);
    };
    mountGlove('rightHand', 'rightLowerArm',  1);
    mountGlove('leftHand',  'leftLowerArm',  -1);

    // Mount Sakura's Iconic 3D Pink Twintails + Gold Hair Ribbons onto head bone (flaring OUTWARD symmetrically!)
    const headIdx = av.boneMap.head;
    if (headIdx !== undefined) {
      const hN = av.nodes[headIdx];
      const tSw = Math.sin((av._tNow || 0) * 5.2) * 0.045;
      // worldDir = +1 (viewer-right, +X) and -1 (viewer-left, -X) directly in world space relative to headN.wPos!
      for (const wd of [1, -1]) {
        const rootW = V3.add(hN.wPos, [wd * 0.098, 0.128, -0.022]);
        const swRot = mat3FromEulerYXZ(0.04, 0, wd * (0.03 + tSw));
        const hairB = mat3Mul(swRot, [1,0,0, 0,1,0, 0,0,1]);

        const mMain = wd > 0 ? TWINTAIL_MESH.mainP : TWINTAIL_MESH.mainN;
        const mSub  = wd > 0 ? TWINTAIL_MESH.subP  : TWINTAIL_MESH.subN;
        const mBack = wd > 0 ? TWINTAIL_MESH.backP : TWINTAIL_MESH.backN;
        const mTail = wd > 0 ? TWINTAIL_MESH.bowTailP : TWINTAIL_MESH.bowTailN;
        // Mode 0.25 gives bright vibrant pink matching remapped bangs!
        drawMesh(mMain, mat4FromBasisPosScale(hairB, rootW, [1, 1, 1]), [1,1,1], 1.0, 0.25, 0.0, TEX_HAIR);
        drawMesh(mSub,  mat4FromBasisPosScale(hairB, V3.add(rootW, [wd * 0.012, -0.006, 0.008]), [1, 1, 1]), [1,1,1], 1.0, 0.25, 0.0, TEX_HAIR);
        drawMesh(mBack, mat4FromBasisPosScale(hairB, V3.add(rootW, [-wd * 0.006, -0.010, -0.018]), [1, 1, 1]), [1,1,1], 1.0, 0.25, 0.0, TEX_HAIR);

        // Sleek Gold Ribbon Bow hugging the twintail tie point + flowing gold ribbon tail!
        const bowW = V3.add(rootW, [wd * 0.006, 0.010, 0.020]);
        const bowRot = mat3FromEulerYXZ(0.12, wd * -0.22, wd * 0.42);
        drawMesh(TWINTAIL_MESH.bowKnot, mat4FromBasisPosScale(bowRot, bowW, [1, 1, 1]), [1,1,1], 1.0, 0.25, 0.0, TEX_RIBBON);
        drawMesh(TWINTAIL_MESH.bowLoop, mat4FromBasisPosScale(bowRot, V3.add(bowW, mat3MulV(bowRot, [-0.018, 0.004, 0])), [1, 1, 1]), [1,1,1], 1.0, 0.25, 0.0, TEX_RIBBON);
        drawMesh(TWINTAIL_MESH.bowLoop, mat4FromBasisPosScale(bowRot, V3.add(bowW, mat3MulV(bowRot, [ 0.018, 0.004, 0])), [1, 1, 1]), [1,1,1], 1.0, 0.25, 0.0, TEX_RIBBON);
        drawMesh(mTail, mat4FromBasisPosScale(hairB, V3.add(bowW, [wd * 0.008, -0.008, 0.006]), [1, 1, 1]), [1,1,1], 1.0, 0.25, 0.0, TEX_RIBBON);
      }
    }
  }

  const api = {
    ready: false,
    canvas,
    async init(gzB64) {
      try {
        const binStr = atob(gzB64);
        const gz = new Uint8Array(binStr.length);
        for (let i = 0; i < binStr.length; i++) gz[i] = binStr.charCodeAt(i);
        const ds = new DecompressionStream('gzip');
        const ab = await new Response(new Blob([gz]).stream().pipeThrough(ds)).arrayBuffer();
        loadGLBFromArrayBuffer(ab, 'Sakura_3D');
        if (vrmAvatar && vrmAvatar.texPromises && vrmAvatar.texPromises.length) {
          await Promise.all(vrmAvatar.texPromises);
        }
        this.ready = !!vrmAvatar;
        if (this.ready) { updatePose({ t: 0, dt: 1/30 }); renderScene(0); }
        return this.ready;
      } catch (err) {
        console.error('Sakura3D init failed:', err);
        return false;
      }
    },
    stepAndRender(st) {
      if (!this.ready) return false;
      updatePose(st);
      renderScene(st.panX || 0);
      return true;
    },
  };
  return api;
})();
