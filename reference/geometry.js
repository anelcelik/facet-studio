// The geometry of the original Facet Bulb web page (facet-bulb.html, 2026-12-22),
// copied unchanged apart from the module wrapper, so the Swift port in
// ios/FacetCore can be checked against it (tools/golden.mjs).
//
// One deliberate difference, marked FIX below: the web page's bulbFit placed the
// bulb 3 mm (PLATE) lower than the 3D preview drew it. The app uses the preview's
// position, so this copy does too.
"use strict";

let WALL = 1.8;
const PLATE = 3.0;
const SOCKETS = {
  E27: { hole: 41, top: 22, base: 14, drop: 0 },
  E14: { hole: 29, top: 18, base: 10, drop: 6 }
};
let HOLE = SOCKETS.E27.hole;
const HOLE_SEG = 96;
let SOCKET_TOP = SOCKETS.E27.top;
const D2R = Math.PI/180;
const LEVELS = [
  { s: 6,  n: 3 }, { s: 7,  n: 4 }, { s: 8,  n: 5 },
  { s: 10, n: 6 }, { s: 12, n: 7 }, { s: 14, n: 8 }
];

const SHAPES = {
  globe: { label: "Globe", rings(N){
    const tb = 40*D2R, tt = 136*D2R, out = [];
    for (let i=0;i<=N;i++){ const th = tb+(tt-tb)*i/N; out.push([Math.sin(th), Math.cos(tb)-Math.cos(th)]); }
    return out;
  }},
  egg: { label: "Egg", rings(N){
    const tb = 40*D2R, tt = 140*D2R, c = 1.3, zmax = c*(Math.cos(tb)-Math.cos(tt)), out = [];
    for (let i=0;i<=N;i++){
      const th = tb+(tt-tb)*i/N, z = c*(Math.cos(tb)-Math.cos(th));
      out.push([Math.sin(th)*(1-0.1*z/zmax), z]);
    }
    return out;
  }},
  barrel: { label: "Barrel", rings(N){
    const out = [];
    for (let i=0;i<=N;i++){ const u=i/N, a = u<0.5 ? 0.38 : 0.28; out.push([1-a*(2*u-1)*(2*u-1), 1.6*u]); }
    return out;
  }}
};

const BULBS = {
  A60:  { label: "A60",  d: 60,  top: 102, stretch: 1,    neck: 20 },
  G45:  { label: "G45",  d: 45,  top: 75,  stretch: 1,    neck: 15 },
  ST64: { label: "ST64", d: 64,  top: 137, stretch: 1.45, neck: 18 },
  G95:  { label: "G95",  d: 95,  top: 132, stretch: 1,    neck: 20 },
  G125: { label: "G125", d: 125, top: 167, stretch: 1,    neck: 22 }
};

function sub(a,b){return [a[0]-b[0],a[1]-b[1],a[2]-b[2]]}
function cross(a,b){return [a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]]}
function dot(a,b){return a[0]*b[0]+a[1]*b[1]+a[2]*b[2]}

function buildShade(shapeKey, D, level){
  const { s: S, n: N } = LEVELS[level-1];
  const R = D/2;
  const prof = SHAPES[shapeKey].rings(N).map(p => [p[0]*R, p[1]*R]);
  const tris = [];
  function add(a,b,c,ref){
    const n = cross(sub(b,a), sub(c,a));
    const r = typeof ref === "function" ? ref([(a[0]+b[0]+c[0])/3,(a[1]+b[1]+c[1])/3,(a[2]+b[2]+c[2])/3]) : ref;
    if (dot(n,r) < 0) tris.push(a,c,b); else tris.push(a,b,c);
  }
  const outRef = p => [p[0],p[1],0];
  const inRef = p => [-p[0],-p[1],0];

  const ang = i => Math.atan2(prof[i+1][0]-prof[i][0], prof[i+1][1]-prof[i][1]);
  const inner = prof.map((p,i) => {
    if (i===0){ const a=ang(0); return [p[0] + PLATE*Math.tan(a) - WALL/Math.cos(a), PLATE]; }
    if (i===N){ const a=ang(N-1); return [p[0] - WALL*Math.cos(a), p[1] + WALL*Math.sin(a)]; }
    const a1=ang(i-1), a2=ang(i), b=(a1+a2)/2, m=WALL/Math.cos((a2-a1)/2);
    return [p[0] - m*Math.cos(b), p[1] + m*Math.sin(b)];
  });

  function ring(r, z, i){
    const out = [];
    for (let j=0;j<S;j++){ const p = 2*Math.PI*j/S + (i%2)*Math.PI/S; out.push([r*Math.cos(p), r*Math.sin(p), z]); }
    return out;
  }
  const O = prof.map((p,i) => ring(p[0], p[1], i));
  const I = inner.map((p,i) => ring(p[0], p[1], i));

  function strip(A,B,parity,ref){
    for (let j=0;j<S;j++){
      const a0=A[j], a1=A[(j+1)%S], b0=B[j], b1=B[(j+1)%S];
      if (parity===0){ add(a0,a1,b0,ref); add(b0,a1,b1,ref); }
      else { add(a0,a1,b1,ref); add(a0,b1,b0,ref); }
    }
  }
  for (let i=0;i<N;i++){ strip(O[i],O[i+1],i%2,outRef); strip(I[i],I[i+1],i%2,inRef); }
  for (let j=0;j<S;j++){
    const o0=O[N][j], o1=O[N][(j+1)%S], i0=I[N][j], i1=I[N][(j+1)%S];
    add(o0,o1,i1,[0,0,1]); add(o0,i1,i0,[0,0,1]);
  }
  const h = HOLE/2, c0 = [], cT = [];
  for (let m=0;m<HOLE_SEG;m++){
    const a = 2*Math.PI*m/HOLE_SEG;
    c0.push([h*Math.cos(a), h*Math.sin(a), 0]);
    cT.push([h*Math.cos(a), h*Math.sin(a), PLATE]);
  }
  function zipLoops(A,B,ref){
    const na=A.length, nb=B.length; let i=0,j=0;
    const d2 = (p,q) => (p[0]-q[0])**2 + (p[1]-q[1])**2;
    while(i<na || j<nb){
      const advA = j>=nb || (i<na && d2(A[(i+1)%na], B[j%nb]) <= d2(A[i%na], B[(j+1)%nb]));
      if (advA){ add(A[i%na],A[(i+1)%na],B[j%nb],ref); i++; }
      else { add(A[i%na],B[(j+1)%nb],B[j%nb],ref); j++; }
    }
  }
  zipLoops(O[0], c0, [0,0,-1]);
  zipLoops(I[0], cT, [0,0,1]);
  for (let m=0;m<HOLE_SEG;m++){
    const a=c0[m], b=c0[(m+1)%HOLE_SEG], c=cT[(m+1)%HOLE_SEG], d=cT[m];
    const ref = p => [-p[0],-p[1],0];
    add(a,b,c,ref); add(a,c,d,ref);
  }

  let minX=Infinity,maxX=-Infinity,minY=Infinity,maxY=-Infinity,maxZ=0,vol=0,over=0;
  for (const v of tris){ minX=Math.min(minX,v[0]);maxX=Math.max(maxX,v[0]);minY=Math.min(minY,v[1]);maxY=Math.max(maxY,v[1]);maxZ=Math.max(maxZ,v[2]); }
  for (let t=0;t<tris.length;t+=3){
    const a=tris[t], b=tris[t+1], c=tris[t+2];
    vol += dot(a, cross(b,c))/6;
    if (a[2] < 0.01 && b[2] < 0.01 && c[2] < 0.01) continue;
    const n = cross(sub(b,a), sub(c,a)), l = Math.hypot(n[0],n[1],n[2]);
    if (l > 0 && n[2] < 0) over = Math.max(over, Math.asin(Math.min(1,-n[2]/l))/D2R);
  }
  const cosS = Math.cos(Math.PI/S);
  return {
    tris, S, N, volume: vol, overhang: over,
    width: maxX-minX, depth: maxY-minY, height: maxZ,
    topOpening: 2*inner[N][0]*cosS,
    innerProfile: inner.map(p => [p[0]*cosS, p[1]])
  };
}

function bulbFit(m, b){
  const r = b.d/2, rz = r*b.stretch, cz = PLATE + b.top - rz;   // FIX: + PLATE
  const prof = m.innerProfile;
  let gap = Infinity;
  for (let k=0;k<=40;k++){
    const z = cz - rz + (2*rz)*k/40;
    if (z <= PLATE + SOCKET_TOP || z > prof[prof.length-1][1]) continue;
    const t = (z-cz)/rz, rb = r*Math.sqrt(Math.max(0,1-t*t));
    let rs = null;
    for (let i=0;i<prof.length-1;i++){
      const [r0,z0]=prof[i], [r1,z1]=prof[i+1];
      if (z >= Math.min(z0,z1) && z <= Math.max(z0,z1)){ rs = z1===z0 ? Math.min(r0,r1) : r0+(r1-r0)*(z-z0)/(z1-z0); break; }
    }
    if (rs !== null) gap = Math.min(gap, rs - rb);
  }
  return { gap, over: PLATE + b.top - m.height, passes: m.topOpening >= b.d + 2 };   // FIX: + PLATE
}

function toSTL(tris){
  const n = tris.length/3;
  const buf = new ArrayBuffer(84 + n*50);
  const dv = new DataView(buf);
  const head = "Facet Bulb lamp shade";
  for (let i=0;i<head.length;i++) dv.setUint8(i, head.charCodeAt(i));
  dv.setUint32(80, n, true);
  let o = 84;
  for (let t=0;t<n;t++){
    const a=tris[t*3], b=tris[t*3+1], c=tris[t*3+2];
    let nr = cross(sub(b,a), sub(c,a));
    const l = Math.hypot(nr[0],nr[1],nr[2]) || 1;
    nr = [nr[0]/l,nr[1]/l,nr[2]/l];
    for (const v of [nr,a,b,c]) for (const x of v){ dv.setFloat32(o, x, true); o+=4; }
    dv.setUint16(o, 0, true); o+=2;
  }
  return new Uint8Array(buf);
}

// Module wrapper: set the slider/socket state the page kept in globals.
function configure({ wall, socket }){
  WALL = wall;
  HOLE = SOCKETS[socket].hole;
  SOCKET_TOP = SOCKETS[socket].top;
}

module.exports = { configure, buildShade, bulbFit, toSTL, SOCKETS, BULBS, PLATE };
