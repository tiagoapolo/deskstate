// DeskState landing page: a 3D home office that tidies itself as you scroll.
// Everything is procedural (no models, no image files). Units are metres.
import * as THREE from "three";
import { RoundedBoxGeometry } from "three/addons/geometries/RoundedBoxGeometry.js";
import { RoomEnvironment } from "three/addons/environments/RoomEnvironment.js";

const V3 = THREE.Vector3, Q = THREE.Quaternion, E = THREE.Euler, C = THREE.Color;
const D = 0.75;                       // desk top height
const BG = 0x07080f;

const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v));
const band = (p, a, b) => clamp((p - a) / (b - a));
const ease = t => (t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2);
const snap = t => { const c1 = 1.25, c3 = c1 + 1; return 1 + c3 * (t - 1) ** 3 + c1 * (t - 1) ** 2; };
const lerp = (a, b, t) => a + (b - a) * t;
const rand = (() => { let s = 7; return () => ((s = (s * 16807) % 2147483647) - 1) / 2147483646; })();

/* ------------------------------------------------------------------ */
/* Renderer, scene, camera                                             */
/* ------------------------------------------------------------------ */
const canvas = document.getElementById("office");
let renderer;
try {
  renderer = new THREE.WebGLRenderer({ canvas, antialias: true, powerPreference: "high-performance" });
} catch (e) {
  document.documentElement.classList.add("no3d");
  throw e;
}
renderer.setPixelRatio(Math.min(devicePixelRatio, 1.75));
renderer.toneMapping = THREE.ACESFilmicToneMapping;
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFSoftShadowMap;

const scene = new THREE.Scene();
scene.background = new C(BG);
scene.fog = new THREE.Fog(BG, 4, 10);
const pmrem = new THREE.PMREMGenerator(renderer);
scene.environment = pmrem.fromScene(new RoomEnvironment(), 0.04).texture;
scene.environmentIntensity = 0.35;

const camera = new THREE.PerspectiveCamera(40, 16 / 9, 0.05, 40);

/* ------------------------------------------------------------------ */
/* Helpers                                                             */
/* ------------------------------------------------------------------ */
const rb = (w, h, d, r = 0.006, seg = 3) => new RoundedBoxGeometry(w, h, d, seg, Math.min(r, w / 2.01, h / 2.01, d / 2.01));
const mat = (color, roughness = 0.6, metalness = 0, extra = {}) =>
  new THREE.MeshStandardMaterial({ color, roughness, metalness, ...extra });
function mesh(geo, m, x = 0, y = 0, z = 0) {
  const me = new THREE.Mesh(geo, m);
  me.position.set(x, y, z);
  return me;
}
function group(x = 0, y = 0, z = 0, ...kids) {
  const g = new THREE.Group();
  g.position.set(x, y, z);
  kids.forEach(k => g.add(k));
  return g;
}
function rod(a, b, r, m) {
  const dir = new V3().subVectors(b, a), len = dir.length();
  const me = mesh(new THREE.CylinderGeometry(r, r, len, 14), m);
  me.position.copy(a).addScaledVector(dir, 0.5);
  me.quaternion.setFromUnitVectors(new V3(0, 1, 0), dir.normalize());
  return me;
}
function canvasTex(w, h, draw, { repeat, srgb = true } = {}) {
  const c = document.createElement("canvas");
  c.width = w; c.height = h;
  const g = c.getContext("2d");
  draw(g, w, h);
  const t = new THREE.CanvasTexture(c);
  if (srgb) t.colorSpace = THREE.SRGBColorSpace;
  if (repeat) { t.wrapS = t.wrapT = THREE.RepeatWrapping; t.repeat.set(...repeat); }
  t.anisotropy = renderer.capabilities.getMaxAnisotropy();
  return t;
}
function grain(g, w, h, rgb, n = 260, amp = 8) {
  for (let i = 0; i < n; i++) {
    const y = rand() * h;
    g.strokeStyle = `rgba(${rgb},${rand() * 0.12 + 0.03})`;
    g.lineWidth = rand() * 2 + 0.4;
    g.beginPath();
    for (let x = 0; x <= w; x += 12) g.lineTo(x, y + Math.sin(x * 0.008 + i) * amp + Math.sin(x * 0.002 + i * 3) * amp * 1.6);
    g.stroke();
  }
}

/* ------------------------------------------------------------------ */
/* Textures                                                            */
/* ------------------------------------------------------------------ */
const oakTex = canvasTex(1024, 512, (g, w, h) => {
  g.fillStyle = "#b07a4a"; g.fillRect(0, 0, w, h);
  grain(g, w, h, "70,38,15", 320, 6);
  grain(g, w, h, "255,220,170", 80, 10);
});
const floorTex = canvasTex(1024, 1024, (g, w, h) => {
  const rows = 8, rh = h / rows;
  for (let r = 0; r < rows; r++) {
    let x = -rand() * 400;
    while (x < w) {
      const len = 300 + rand() * 300, l = 46 + rand() * 12;
      g.fillStyle = `hsl(28, 32%, ${l}%)`;
      g.fillRect(x, r * rh, len, rh);
      g.save(); g.beginPath(); g.rect(x, r * rh, len, rh); g.clip();
      g.translate(0, r * rh); grain(g, w, rh, "60,30,10", 24, 3); g.restore();
      g.fillStyle = "rgba(30,15,5,.55)"; g.fillRect(x, r * rh, 2, rh);
      x += len;
    }
    g.fillStyle = "rgba(30,15,5,.6)"; g.fillRect(0, r * rh, w, 2);
  }
}, { repeat: [3, 3] });
const rugTex = canvasTex(512, 512, (g, w, h) => {
  g.fillStyle = "#2f3a4a"; g.fillRect(0, 0, w, h);
  g.strokeStyle = "#d9cdb8"; g.lineWidth = 10; g.strokeRect(28, 28, w - 56, h - 56);
  g.lineWidth = 3; g.strokeRect(48, 48, w - 96, h - 96);
  for (let i = 0; i < 6000; i++) { g.fillStyle = `rgba(255,255,255,${rand() * 0.05})`; g.fillRect(rand() * w, rand() * h, 2, 2); }
});
const corkTex = canvasTex(256, 256, (g, w, h) => {
  g.fillStyle = "#b58a5c"; g.fillRect(0, 0, w, h);
  for (let i = 0; i < 4000; i++) { g.fillStyle = `rgba(${rand() < 0.5 ? "80,50,25" : "230,200,160"},${rand() * 0.35})`; g.fillRect(rand() * w, rand() * h, 2, 2); }
});
const paperTex = [0, 1, 2].map(v => canvasTex(256, 362, (g, w, h) => {
  g.fillStyle = "#f6f4ee"; g.fillRect(0, 0, w, h);
  g.fillStyle = "#2b2b2b"; g.fillRect(22, 26, 110 + v * 20, 10);
  g.fillStyle = "rgba(0,0,0,.28)";
  for (let y = 56; y < h - 30; y += 13) if (rand() > 0.08) g.fillRect(22, y, (w - 44) * (0.55 + rand() * 0.45), 4);
  if (v === 1) { g.fillStyle = "#5b7cff33"; g.fillRect(22, 170, w - 44, 80); }
}));
const clockTex = canvasTex(256, 256, (g, w) => {
  g.fillStyle = "#f4f2ec"; g.beginPath(); g.arc(w / 2, w / 2, w / 2, 0, 7); g.fill();
  g.fillStyle = "#222";
  for (let i = 0; i < 12; i++) {
    g.save(); g.translate(w / 2, w / 2); g.rotate((i / 12) * Math.PI * 2);
    g.fillRect(-3, -w / 2 + 14, 6, i % 3 ? 16 : 28); g.restore();
  }
});

/* Sky behind the window: shifts from dusk to morning */
const skyCanvas = document.createElement("canvas");
skyCanvas.width = 256; skyCanvas.height = 256;
const skyTex = new THREE.CanvasTexture(skyCanvas);
skyTex.colorSpace = THREE.SRGBColorSpace;
const skyline = Array.from({ length: 14 }, (_, i) => [i * 20 - 6, 150 + rand() * 60, 14 + rand() * 10]);
function drawSky(m) {
  const g = skyCanvas.getContext("2d");
  const mix = (a, b) => `#${new C(a).lerp(new C(b), m).getHexString()}`;
  const gr = g.createLinearGradient(0, 0, 0, 256);
  gr.addColorStop(0, mix(0x272a63, 0x5aa8ff));
  gr.addColorStop(0.7, mix(0xe9875e, 0xcfe9ff));
  gr.addColorStop(1, mix(0xffb37a, 0xf3fbff));
  g.fillStyle = gr; g.fillRect(0, 0, 256, 256);
  g.fillStyle = mix(0xffd2a0, 0xffffff);
  g.globalAlpha = 0.8; g.beginPath(); g.arc(70, lerp(200, 70, m), 22, 0, 7); g.fill(); g.globalAlpha = 1;
  g.fillStyle = mix(0x1d1a2e, 0x8aa2b8);
  skyline.forEach(([x, y, w]) => g.fillRect(x, y, w, 256 - y));
  skyTex.needsUpdate = true;
}

/* ------------------------------------------------------------------ */
/* Materials                                                           */
/* ------------------------------------------------------------------ */
const M = {
  wall: mat(0xd8cfc2, 0.95),
  wall2: mat(0xcdc3b4, 0.95),
  trim: mat(0xf1ede6, 0.7),
  floor: mat(0xffffff, 0.72, 0, { map: floorTex }),
  oak: mat(0xffffff, 0.55, 0, { map: oakTex }),
  white: mat(0xeeeeea, 0.5),
  black: mat(0x1b1c20, 0.55, 0.3),
  alu: mat(0xc4c8cf, 0.32, 0.85),
  darkAlu: mat(0x5a5e66, 0.4, 0.8),
  fabric: mat(0x2c3039, 0.95),
  cushion: mat(0x111216, 0.8),
  leaf: mat(0x3f8f55, 0.6, 0, { side: THREE.DoubleSide }),
  leaf2: mat(0x2f7a46, 0.6, 0, { side: THREE.DoubleSide }),
  pot: mat(0xe6dccd, 0.85),
  potDark: mat(0x3c3f45, 0.7),
  soil: mat(0x3a2a1c, 1),
  paper: paperTex.map(t => mat(0xffffff, 0.9, 0, { map: t, side: THREE.DoubleSide })),
  ball: mat(0xf1eee6, 0.95, 0, { flatShading: true }),
  cardboard: mat(0xb88a5b, 0.92),
  tape: mat(0xd9c39a, 0.5),
  glass: mat(0x0a0a0c, 0.15, 0.2),
};

/* ------------------------------------------------------------------ */
/* Room                                                                */
/* ------------------------------------------------------------------ */
const WALL_Z = -0.45, WALL_X = -1.25;
const floor = mesh(new THREE.PlaneGeometry(10, 10), M.floor, 1.5, 0, 2);
floor.rotation.x = -Math.PI / 2;
scene.add(floor);

const backWall = mesh(new THREE.PlaneGeometry(7, 3), M.wall, 2.25, 1.5, WALL_Z);
const leftWall = mesh(new THREE.PlaneGeometry(6, 3), M.wall2, WALL_X, 1.5, 2.55);
leftWall.rotation.y = Math.PI / 2;
scene.add(backWall, leftWall);
scene.add(mesh(rb(7, 0.09, 0.015, 0.003), M.trim, 2.25, 0.045, WALL_Z + 0.008));
const bb2 = mesh(rb(6, 0.09, 0.015, 0.003), M.trim, WALL_X + 0.008, 0.045, 2.55);
bb2.rotation.y = Math.PI / 2;
scene.add(bb2);

// Window on the left wall
{
  const wz = 0.55, wy = 1.4, ww = 1.0, wh = 1.05;
  const sky = mesh(new THREE.PlaneGeometry(ww, wh), new THREE.MeshBasicMaterial({ map: skyTex, toneMapped: false }), WALL_X + 0.004, wy, wz);
  sky.rotation.y = Math.PI / 2;
  scene.add(sky);
  const f = 0.05, dep = 0.06;
  const bars = [
    [0, wh / 2, ww + f, f], [0, -wh / 2, ww + f, f], [ww / 2, 0, f, wh], [-ww / 2, 0, f, wh], [0, 0, 0.025, wh], [0, 0.12, ww, 0.025],
  ];
  bars.forEach(([z, y, w, h]) => scene.add(mesh(new THREE.BoxGeometry(dep, h, w), M.trim, WALL_X + dep / 2, wy + y, wz + z)));
  scene.add(mesh(rb(0.14, 0.03, ww + 0.16, 0.006), M.trim, WALL_X + 0.07, wy - wh / 2 - 0.03, wz));
}

// Rug
const rug = mesh(new THREE.PlaneGeometry(1.9, 1.3), mat(0xffffff, 1, 0, { map: rugTex }), 0.05, 0.004, 0.75);
rug.rotation.x = -Math.PI / 2;
scene.add(rug);

/* ------------------------------------------------------------------ */
/* Furniture                                                           */
/* ------------------------------------------------------------------ */
// Desk: oak top, drawer unit on the right, black steel legs on the left (like the app icon)
scene.add(mesh(rb(1.6, 0.035, 0.75, 0.008), M.oak, 0, D - 0.0175, 0));
{
  const unit = group(0.57, 0, -0.01);
  unit.add(mesh(rb(0.42, 0.715, 0.7, 0.008), M.white, 0, 0.3575, 0));
  [0.58, 0.36, 0.13].forEach((y, i) => {
    unit.add(mesh(rb(0.4, i === 2 ? 0.22 : 0.2, 0.02, 0.006), M.white, 0, y, 0.355));
    unit.add(mesh(rb(0.14, 0.012, 0.02, 0.005), M.alu, 0, y + 0.06, 0.37));
  });
  scene.add(unit);
  [-0.32, 0.32].forEach(z => scene.add(mesh(rb(0.04, 0.715, 0.04, 0.006), M.black, -0.75, 0.3575, z)));
  scene.add(mesh(rb(0.04, 0.04, 0.64, 0.006), M.black, -0.75, 0.68, 0));
  scene.add(mesh(rb(1.1, 0.04, 0.03, 0.006), M.black, -0.2, 0.68, -0.32));
}

// Shelf + corkboard + clock on the back wall
const SHELF_Y = 1.38, SHELF_Z = WALL_Z + 0.1;
scene.add(mesh(rb(0.66, 0.022, 0.19, 0.004), M.oak, -0.52, SHELF_Y - 0.011, SHELF_Z));
[-0.78, -0.26].forEach(x => scene.add(mesh(rb(0.02, 0.1, 0.16, 0.003), M.black, x, SHELF_Y - 0.07, SHELF_Z - 0.01)));

const CORK = { x: 0.66, y: 1.36, z: WALL_Z + 0.015 };
scene.add(mesh(rb(0.5, 0.36, 0.022, 0.006), M.oak, CORK.x, CORK.y, WALL_Z + 0.011));
scene.add(mesh(new THREE.PlaneGeometry(0.46, 0.32), mat(0xffffff, 1, 0, { map: corkTex }), CORK.x, CORK.y, CORK.z + 0.008));

const clock = group(-1.0, 1.26, WALL_Z + 0.02);
{
  const rim = mesh(new THREE.CylinderGeometry(0.13, 0.13, 0.03, 48), M.black);
  rim.rotation.x = Math.PI / 2;
  const face = mesh(new THREE.CircleGeometry(0.118, 48), mat(0xffffff, 0.6, 0, { map: clockTex }), 0, 0, 0.016);
  clock.add(rim, face);
  scene.add(clock);
}
function hand(len, w) {
  const pivot = group(0, 0, 0.02);
  pivot.add(mesh(new THREE.BoxGeometry(w, len, 0.004), M.black, 0, len / 2 - 0.01, 0));
  clock.add(pivot);
  return pivot;
}
const hourHand = hand(0.065, 0.008), minHand = hand(0.1, 0.005);

// Office chair
function makeChair() {
  const c = new THREE.Group();
  for (let i = 0; i < 5; i++) {
    const a = (i / 5) * Math.PI * 2;
    const leg = mesh(rb(0.3, 0.03, 0.045, 0.01), M.black, Math.cos(a) * 0.15, 0.07, Math.sin(a) * 0.15);
    leg.rotation.y = -a;
    c.add(leg, mesh(new THREE.SphereGeometry(0.026, 16, 12), M.black, Math.cos(a) * 0.29, 0.026, Math.sin(a) * 0.29));
  }
  c.add(mesh(new THREE.CylinderGeometry(0.028, 0.028, 0.32, 16), M.alu, 0, 0.24, 0));
  c.add(mesh(rb(0.5, 0.08, 0.48, 0.035), M.fabric, 0, 0.45, 0));
  c.add(mesh(rb(0.05, 0.3, 0.03, 0.01), M.black, 0, 0.55, 0.25));
  c.add(mesh(rb(0.46, 0.42, 0.065, 0.035), M.fabric, 0, 0.74, 0.27));
  [-1, 1].forEach(s => {
    c.add(mesh(rb(0.03, 0.18, 0.03, 0.008), M.black, s * 0.26, 0.55, 0.02));
    c.add(mesh(rb(0.06, 0.025, 0.24, 0.01), M.cushion, s * 0.26, 0.645, 0.02));
  });
  return c;
}

// Plants
function makePlant(s = 1, potMat = M.pot) {
  const p = new THREE.Group();
  const potGeo = new THREE.LatheGeometry([new THREE.Vector2(0, 0), new THREE.Vector2(0.11, 0), new THREE.Vector2(0.14, 0.26), new THREE.Vector2(0.13, 0.26), new THREE.Vector2(0.1, 0.02), new THREE.Vector2(0, 0.02)], 32);
  p.add(mesh(potGeo, potMat));
  const soil = mesh(new THREE.CircleGeometry(0.13, 24), M.soil, 0, 0.24, 0);
  soil.rotation.x = -Math.PI / 2;
  p.add(soil);
  const leafGeo = new THREE.SphereGeometry(1, 14, 10);
  for (let i = 0; i < 18; i++) {
    const th = 0.5 + rand() * 0.75, len = 0.16 + rand() * 0.12;
    const pivot = group(0, 0.24 + rand() * 0.08, 0);
    pivot.rotation.y = i * 2.4 + rand() * 0.3;
    const leaf = mesh(leafGeo, i % 2 ? M.leaf : M.leaf2, 0, Math.sin(th) * len, Math.cos(th) * len);
    leaf.scale.set(0.045 + rand() * 0.02, 0.006, len);
    leaf.rotation.x = -th;
    pivot.add(leaf);
    p.add(pivot);
  }
  p.scale.setScalar(s);
  return p;
}
const floorPlant = makePlant(1.25);
floorPlant.position.set(-1.0, 0, -0.18);
scene.add(floorPlant);
const deskPlant = makePlant(0.42, M.potDark);
deskPlant.position.set(0.7, D, -0.26);
scene.add(deskPlant);
const shelfPlant = makePlant(0.32);
shelfPlant.position.set(-0.3, SHELF_Y, SHELF_Z);
scene.add(shelfPlant);

// Bin (right of the desk, on the floor)
const BIN = new V3(1.02, 0, 0.02);
scene.add(group(BIN.x, 0, BIN.z, mesh(new THREE.LatheGeometry(
  [new THREE.Vector2(0, 0), new THREE.Vector2(0.12, 0), new THREE.Vector2(0.15, 0.32), new THREE.Vector2(0.142, 0.32), new THREE.Vector2(0.112, 0.01), new THREE.Vector2(0, 0.01)], 36),
  mat(0x3a3d44, 0.5, 0.5, { side: THREE.DoubleSide }))));

/* ------------------------------------------------------------------ */
/* Desk gear (static)                                                  */
/* ------------------------------------------------------------------ */
// Monitor with a live canvas screen
const MON = { x: 0, z: -0.2 };
const SW = 1280, SH = 720;
const screenCanvas = document.createElement("canvas");
screenCanvas.width = SW; screenCanvas.height = SH;
const screenTex = new THREE.CanvasTexture(screenCanvas);
screenTex.colorSpace = THREE.SRGBColorSpace;
screenTex.anisotropy = 8;
{
  const mon = group(MON.x, D, MON.z);
  mon.add(mesh(rb(0.25, 0.012, 0.18, 0.005), M.alu, 0, 0.006, 0.0));
  const neck = mesh(rb(0.055, 0.34, 0.018, 0.008), M.alu, 0, 0.18, -0.045);
  neck.rotation.x = -0.12;
  mon.add(neck);
  mon.add(mesh(rb(0.66, 0.4, 0.026, 0.012), M.alu, 0, 0.34, 0));
  mon.add(mesh(new THREE.PlaneGeometry(0.645, 0.385), M.glass, 0, 0.343, 0.0132));
  mon.add(mesh(new THREE.PlaneGeometry(0.62, 0.349), new THREE.MeshBasicMaterial({ map: screenTex, toneMapped: false }), 0, 0.352, 0.0135));
  scene.add(mon);
}
const MON_FRONT = MON.z + 0.0145;

// Desk lamp
const LAMP = new V3(-0.66, D, -0.24);
const lampHead = new V3(LAMP.x + 0.2, D + 0.44, LAMP.z + 0.14);
{
  const elbow = new V3(LAMP.x - 0.02, D + 0.4, LAMP.z - 0.06);
  scene.add(mesh(new THREE.CylinderGeometry(0.075, 0.08, 0.022, 32), M.black, LAMP.x, D + 0.011, LAMP.z));
  scene.add(rod(new V3(LAMP.x, D + 0.02, LAMP.z), elbow, 0.008, M.black));
  scene.add(rod(elbow, lampHead, 0.008, M.black));
  scene.add(mesh(new THREE.SphereGeometry(0.014, 12, 10), M.black, elbow.x, elbow.y, elbow.z));
  const head = mesh(new THREE.ConeGeometry(0.07, 0.11, 32, 1, true), mat(0x1b1c20, 0.5, 0.3, { side: THREE.DoubleSide }), lampHead.x, lampHead.y, lampHead.z);
  head.rotation.set(-0.35, 0, -0.35);
  scene.add(head);
  scene.add(mesh(new THREE.SphereGeometry(0.025, 16, 12), new THREE.MeshBasicMaterial({ color: 0xfff1d6 }), lampHead.x, lampHead.y - 0.04, lampHead.z));
}

// Small static items
const CUP = new V3(-0.5, D, -0.16);
scene.add(group(CUP.x, D, CUP.z, mesh(new THREE.LatheGeometry(
  [new THREE.Vector2(0, 0), new THREE.Vector2(0.038, 0), new THREE.Vector2(0.038, 0.1), new THREE.Vector2(0.035, 0.1), new THREE.Vector2(0.035, 0.004), new THREE.Vector2(0, 0.004)], 28),
  mat(0x2b2f36, 0.45, 0.6))));
const TRAY = new V3(-0.5, D, 0.14);
scene.add(mesh(rb(0.25, 0.012, 0.33, 0.004), M.black, TRAY.x, D + 0.006, TRAY.z));
scene.add(mesh(rb(0.27, 0.0035, 0.23, 0.003), mat(0x23262c, 0.9), 0.3, D + 0.0018, 0.13));          // mousepad
scene.add(mesh(new THREE.CylinderGeometry(0.048, 0.048, 0.006, 32), mat(0x6d5844, 0.9), 0.56, D + 0.003, -0.03)); // coaster
scene.add(mesh(new THREE.CylinderGeometry(0.045, 0.048, 0.007, 32), mat(0xe8e8e8, 0.4), 0.67, D + 0.0035, 0.21));  // charger
const HSTAND = new V3(0.44, D, -0.25);
scene.add(mesh(new THREE.CylinderGeometry(0.055, 0.06, 0.012, 32), M.darkAlu, HSTAND.x, D + 0.006, HSTAND.z));
scene.add(mesh(new THREE.CylinderGeometry(0.008, 0.008, 0.26, 12), M.darkAlu, HSTAND.x, D + 0.13, HSTAND.z));
scene.add(mesh(rb(0.09, 0.012, 0.03, 0.005), M.darkAlu, HSTAND.x, D + 0.26, HSTAND.z));

/* ------------------------------------------------------------------ */
/* Clutter that moves                                                  */
/* ------------------------------------------------------------------ */
const movers = [];
function mover(obj, a, b, d, o = {}) {
  const pa = new V3(...a[0]), pb = new V3(...b[0]);
  movers.push({
    obj, pa, pb, d,
    qa: new Q().setFromEuler(new E(...a[1])),
    qb: new Q().setFromEuler(new E(...b[1])),
    lift: o.lift ?? Math.min(0.28, pa.distanceTo(pb) * 0.35) + 0.04,
    vanish: o.vanish, onT: o.onT, s: obj.scale.x,
  });
  scene.add(obj);
  return obj;
}

// Keyboard
function makeKeyboard() {
  const k = new THREE.Group();
  k.add(mesh(rb(0.44, 0.014, 0.135, 0.006), M.alu, 0, 0.007, 0));
  const keyGeo = rb(0.025, 0.006, 0.022, 0.003, 2);
  const keys = new THREE.InstancedMesh(keyGeo, mat(0x2a2c31, 0.6), 14 * 5);
  const m4 = new THREE.Matrix4();
  let n = 0;
  for (let r = 0; r < 5; r++) for (let c = 0; c < 14; c++) {
    if (r === 4 && c > 3 && c < 10) { if (c === 4) { m4.makeScale(6.6, 1, 1).setPosition(-0.0145 * 13 + 0.029 * 6.5, 0.017, -0.052 + r * 0.026); keys.setMatrixAt(n++, m4); } continue; }
    m4.makeTranslation(-0.0145 * 13 + c * 0.029, 0.017, -0.052 + r * 0.026);
    keys.setMatrixAt(n++, m4);
  }
  keys.count = n;
  k.add(keys);
  return k;
}
mover(makeKeyboard(), [[-0.08, D, 0.16], [0, 0.32, 0]], [[-0.05, D, 0.12], [0, 0, 0]], 0.12);

// Mouse
{
  const m = mesh(new THREE.SphereGeometry(1, 24, 16, 0, Math.PI * 2, 0, Math.PI / 2), mat(0xf2f2f2, 0.35));
  m.scale.set(0.032, 0.022, 0.058);
  mover(group(0, 0, 0, m), [[0.36, D, 0.3], [0, 1.3, 0]], [[0.3, D + 0.0035, 0.14], [0, 0, 0]], 0.3);
}

// Mug (tipped over, with a coffee spill) and the spill itself
const spill = mesh(new THREE.CircleGeometry(0.1, 32), mat(0x3b2213, 0.15, 0, { transparent: true }), 0.1, D + 0.0009, 0.05);
spill.rotation.x = -Math.PI / 2;
spill.scale.set(1, 0.65, 1);
scene.add(spill);
const coffee = mesh(new THREE.CircleGeometry(0.035, 24), mat(0x3b2213, 0.15), 0, 0.08, 0);
coffee.rotation.x = -Math.PI / 2;
{
  const ceramic = mat(0x8fb8a8, 0.35);
  const body = mesh(new THREE.LatheGeometry([new THREE.Vector2(0, 0), new THREE.Vector2(0.04, 0), new THREE.Vector2(0.042, 0.095), new THREE.Vector2(0.037, 0.095), new THREE.Vector2(0.035, 0.006), new THREE.Vector2(0, 0.006)], 32), ceramic);
  const handleM = mesh(new THREE.TorusGeometry(0.026, 0.007, 10, 20, Math.PI), ceramic, 0.042, 0.05, 0);
  handleM.rotation.z = -Math.PI / 2;
  mover(group(0, 0, 0, body, handleM, coffee),
    [[0.2, D + 0.042, 0.06], [0, 0.6, Math.PI / 2]], [[0.56, D + 0.006, -0.03], [0, -0.5, 0]], 0.2,
    { onT: t => { coffee.visible = t > 0.95; spill.material.opacity = 1 - band(t, 0.2, 0.9); } });
}

// Pencils → cup
function makePencil(color) {
  return group(0, 0, 0,
    mesh(new THREE.CylinderGeometry(0.0045, 0.0045, 0.15, 6), mat(color, 0.5)),
    mesh(new THREE.ConeGeometry(0.0045, 0.02, 6), mat(0xe6c7a0, 0.8), 0, 0.085, 0),
    mesh(new THREE.CylinderGeometry(0.0046, 0.0046, 0.012, 8), M.alu, 0, -0.081, 0),
    mesh(new THREE.CylinderGeometry(0.0045, 0.0045, 0.01, 8), mat(0xff8fa3, 0.8), 0, -0.092, 0));
}
const PY = D + 0.0046;
[
  [0xf4c430, [[-0.12, PY, 0.29], [0, 0.3, Math.PI / 2]], [-0.012, 0.012, -0.1, 0.08]],
  [0x2f6fde, [[0.42, PY, 0.32], [0, 1.2, Math.PI / 2]], [0.012, 0.008, 0.06, -0.1]],
  [0xd7263d, [[-0.64, PY, 0.33], [0, -0.6, Math.PI / 2]], [0, -0.012, 0, 0.12]],
  [0x2bb37a, [[0.22, PY, -0.06], [0, 2.4, Math.PI / 2]], [-0.008, -0.004, -0.12, -0.06]],
  [0xf4c430, [[0.15, 0.0046, 0.72], [0, 2.0, Math.PI / 2]], [0.006, -0.01, 0.1, 0.04]],
].forEach(([c, a, [dx, dz, rx, rz]], i) =>
  mover(makePencil(c), a, [[CUP.x + dx, D + 0.1, CUP.z + dz], [rx, i, rz]], 0.42 + i * 0.05));

// Papers → tray
function makePaper(i) {
  const g = new THREE.Group();
  const m = mesh(new THREE.PlaneGeometry(0.21, 0.297), M.paper[i % 3]);
  m.rotation.x = -Math.PI / 2;
  g.add(m);
  return g;
}
[
  [[-0.38, D + 0.002, 0.2], [0, 0.5, 0]],
  [[-0.26, D + 0.004, 0.04], [0.02, -0.35, 0]],
  [[0.5, D + 0.002, 0.1], [0, 1.1, 0]],
  [[0.04, D + 0.025, 0.22], [0, 0.2, 0]],
  [[-0.55, 0.002, 0.85], [0, 0.8, 0]],
  [[0.32, 0.002, 1.05], [0, -0.4, 0]],
].forEach((a, i) => mover(makePaper(i), a, [[TRAY.x + (rand() - 0.5) * 0.008, D + 0.0135 + i * 0.0016, TRAY.z], [0, (rand() - 0.5) * 0.04, 0]], 0.5 + i * 0.06));

// Books → shelf
function makeBook(color, t, h, dep) {
  const cover = mat(color, 0.7);
  return group(0, 0, 0,
    mesh(new THREE.BoxGeometry(0.003, h, dep), cover, -t / 2 + 0.0015, 0, 0),
    mesh(new THREE.BoxGeometry(0.003, h, dep), cover, t / 2 - 0.0015, 0, 0),
    mesh(new THREE.BoxGeometry(t, h, 0.004), cover, 0, 0, dep / 2 - 0.002),
    mesh(new THREE.BoxGeometry(t - 0.006, h - 0.008, dep - 0.008), mat(0xf1ebdc, 0.9), 0, 0, -0.002),
    mesh(new THREE.BoxGeometry(t + 0.001, 0.012, 0.001), mat(0xf0e2c0, 0.4, 0.6), 0, h * 0.3, dep / 2 + 0.0005));
}
{
  const books = [
    [0x2f4f8f, 0.034, 0.23, 0.16], [0xc8553d, 0.028, 0.21, 0.15], [0x2a7f62, 0.04, 0.24, 0.165], [0xe0b04a, 0.03, 0.2, 0.14], [0x3c3f58, 0.036, 0.22, 0.155],
  ];
  const messy = [
    [[-0.6, D + 0.017, 0.02], [0, 0.35, Math.PI / 2]],
    [[-0.62, D + 0.048, 0.05], [0, -0.45, Math.PI / 2]],
    [[-0.15, 0.02, 0.92], [0, 1.2, Math.PI / 2]],
    [[0.24, D + 0.1, -0.08], [0, 0.1, 0.32]],
    [[0.6, 0.018, 0.62], [0, -0.7, Math.PI / 2]],
  ];
  let x = -0.8;
  books.forEach(([c, t, h, dep], i) => {
    x += t / 2 + 0.002;
    mover(makeBook(c, t, h, dep), messy[i], [[x, SHELF_Y + h / 2, SHELF_Z + 0.005], [0, 0, 0]], 0.3 + i * 0.07);
    x += t / 2;
  });
}

// Sticky notes: on the screen → corkboard
[
  [0xffd166, [[-0.27, D + 0.47, MON_FRONT + 0.001], [0, 0, 0.3]], [CORK.x - 0.12, CORK.y + 0.07]],
  [0x7ce0c3, [[0.26, D + 0.45, MON_FRONT + 0.001], [0, 0, -0.2]], [CORK.x - 0.02, CORK.y + 0.07]],
  [0xff9ec4, [[0.28, D + 0.23, MON_FRONT + 0.001], [0, 0, 0.45]], [CORK.x - 0.12, CORK.y - 0.04]],
  [0x9ec5ff, [[0.1, D + 0.001, 0.3], [-Math.PI / 2, 0, 1]], [CORK.x - 0.02, CORK.y - 0.04]],
].forEach(([c, a, [x, y]], i) => {
  const s = mesh(new THREE.PlaneGeometry(0.076, 0.076), mat(c, 0.85, 0, { side: THREE.DoubleSide }));
  mover(group(0, 0, 0, s), a, [[x, y, CORK.z + 0.012], [0, 0, (rand() - 0.5) * 0.06]], 0.55 + i * 0.06);
});
// pinned paper on the corkboard (static, for realism)
{
  const pp = mesh(new THREE.PlaneGeometry(0.12, 0.17), M.paper[1], CORK.x + 0.13, CORK.y + 0.01, CORK.z + 0.011);
  pp.rotation.z = -0.04;
  scene.add(pp, mesh(new THREE.SphereGeometry(0.008, 10, 8), mat(0xd7263d, 0.4), CORK.x + 0.13, CORK.y + 0.085, CORK.z + 0.016));
}

// Headphones → stand
{
  const band_ = mesh(new THREE.TorusGeometry(0.085, 0.009, 10, 32, Math.PI), M.cushion, 0, -0.085, 0);
  const hp = group(0, 0, 0, band_);
  [-1, 1].forEach(s => {
    const cup = mesh(new THREE.CylinderGeometry(0.045, 0.045, 0.035, 28), M.black, s * 0.085, -0.11, 0);
    cup.rotation.z = Math.PI / 2;
    hp.add(cup);
  });
  mover(hp, [[-0.3, D + 0.045, -0.04], [-Math.PI / 2, 0, 0.6]], [[HSTAND.x, D + 0.275, HSTAND.z], [0, 0, 0]], 0.35);
}

// Phone: face down → on the charger
{
  const ph = group(0, 0, 0,
    mesh(rb(0.075, 0.008, 0.155, 0.003), M.black),
    mesh(new THREE.PlaneGeometry(0.069, 0.149), mat(0x0d1020, 0.15, 0, { emissive: 0x1f2a55, emissiveIntensity: 0.6 }), 0, 0.0042, 0));
  ph.children[1].rotation.x = -Math.PI / 2;
  mover(ph, [[-0.22, D + 0.004, 0.31], [Math.PI, 0.9, 0]], [[0.67, D + 0.011, 0.21], [0, -0.15, 0]], 0.25);
}

// Crumpled paper balls and soda cans → bin
function makeBall() {
  const geo = new THREE.IcosahedronGeometry(0.032, 2);
  const pos = geo.attributes.position, v = new V3();
  for (let i = 0; i < pos.count; i++) { v.fromBufferAttribute(pos, i).multiplyScalar(0.75 + rand() * 0.45); pos.setXYZ(i, v.x, v.y, v.z); }
  geo.computeVertexNormals();
  return mesh(geo, M.ball);
}
[
  [0.16, D + 0.028, 0.3], [-0.2, D + 0.028, 0.27], [0.75, 0.028, 0.62], [-0.25, 0.028, 1.15], [0.45, 0.028, 0.85],
].forEach((p, i) => mover(makeBall(), [p, [rand() * 3, rand() * 3, 0]],
  [[BIN.x + (rand() - 0.5) * 0.08, 0.16, BIN.z + (rand() - 0.5) * 0.08], [rand() * 3, rand() * 3, 0]], 0.62 + i * 0.07, { vanish: true, lift: 0.35 }));
function makeCan() {
  return group(0, 0, 0,
    mesh(new THREE.CylinderGeometry(0.033, 0.033, 0.12, 28), mat(0xd7263d, 0.3, 0.7)),
    mesh(new THREE.CylinderGeometry(0.029, 0.033, 0.008, 28), M.alu, 0, 0.064, 0),
    mesh(new THREE.CylinderGeometry(0.033, 0.029, 0.008, 28), M.alu, 0, -0.064, 0));
}
mover(makeCan(), [[0.66, D + 0.064, 0.0], [0, 0, 0]], [[BIN.x, 0.16, BIN.z], [0.5, 0, 0.4]], 0.6, { vanish: true, lift: 0.4 });
mover(makeCan(), [[-0.02, D + 0.033, 0.33], [0, 0.8, Math.PI / 2]], [[BIN.x, 0.16, BIN.z], [0, 0, 1.2]], 0.68, { vanish: true, lift: 0.4 });

// Cardboard box on the floor → under the desk
{
  const box = group(0, 0, 0,
    mesh(rb(0.42, 0.3, 0.32, 0.008), M.cardboard, 0, 0.15, 0),
    mesh(new THREE.BoxGeometry(0.424, 0.002, 0.06), M.tape, 0, 0.301, 0));
  mover(box, [[-0.42, 0, 0.82], [0, 0.55, 0]], [[-0.4, 0, -0.08], [0, 0, 0]], 0.15, { lift: 0.08 });
}

// Chair: pushed away and turned → tucked in
mover(makeChair(), [[0.62, 0, 1.0], [0, 2.3, 0]], [[0.0, 0, 0.62], [0, 0, 0]], 0.05, { lift: 0 });

/* Shadows on everything except light-emitting surfaces and the walls (so the sun "comes through the window") */
scene.traverse(o => {
  if (!o.isMesh) return;
  const basic = o.material.isMeshBasicMaterial;
  o.castShadow = !basic && o !== backWall && o !== leftWall && o !== floor && o !== rug;
  o.receiveShadow = !basic;
});

/* ------------------------------------------------------------------ */
/* Lights                                                              */
/* ------------------------------------------------------------------ */
const hemi = new THREE.HemisphereLight(0xdfe8ff, 0x3a2e25, 0.4);
const sun = new THREE.DirectionalLight(0xffffff, 2);
sun.position.set(-3.2, 3.4, 1.4);
sun.target.position.set(0, 0.6, 0);
sun.castShadow = true;
sun.shadow.mapSize.set(2048, 2048);
Object.assign(sun.shadow.camera, { left: -2.2, right: 2.2, top: 2.2, bottom: -2.2, near: 0.5, far: 10 });
sun.shadow.bias = -0.0004;
sun.shadow.normalBias = 0.02;
sun.shadow.radius = 4;
const lamp = new THREE.SpotLight(0xffc684, 6, 3, 0.8, 0.7, 2);
lamp.position.copy(lampHead).add(new V3(0, -0.04, 0));
lamp.target.position.set(LAMP.x + 0.35, D, LAMP.z + 0.35);
lamp.castShadow = true;
lamp.shadow.mapSize.set(1024, 1024);
lamp.shadow.bias = -0.0008;
const screenGlow = new THREE.PointLight(0x9fb0ff, 0.6, 1.4, 2);
screenGlow.position.set(0, D + 0.35, MON_FRONT + 0.25);
scene.add(hemi, sun, sun.target, lamp, lamp.target, screenGlow);

/* ------------------------------------------------------------------ */
/* The monitor's desktop, drawn on a canvas                            */
/* ------------------------------------------------------------------ */
const wallpaper = document.createElement("canvas");
wallpaper.width = SW; wallpaper.height = SH;
{
  const g = wallpaper.getContext("2d");
  g.fillStyle = "#141632"; g.fillRect(0, 0, SW, SH);
  [[0.15, 0.1, "#4054ff"], [0.9, 0.95, "#c050ff"], [0.8, 0.2, "#00b3a4"]].forEach(([x, y, c]) => {
    const r = g.createRadialGradient(x * SW, y * SH, 0, x * SW, y * SH, SW * 0.6);
    r.addColorStop(0, c); r.addColorStop(1, "transparent");
    g.fillStyle = r; g.fillRect(0, 0, SW, SH);
  });
}
const WINS = [
  { k: "code", t: "RestoreEngine.swift", w: 628, h: 320, a: [-170, 90, 5, 0.9], b: [640, 40, 0, 1], d: 0 },
  { k: "browser", t: "", w: 616, h: 390, a: [380, 200, -7, 0.82], b: [12, 40, 0, 1], d: 0.1 },
  { k: "chat", t: "Messages", w: 308, h: 336, a: [80, 390, 6, 1.05], b: [640, 372, 0, 1], d: 0.18 },
  { k: "term", t: "zsh", w: 302, h: 266, a: [880, 440, 9, 1.1], b: [12, 442, 0, 1], d: 0.25 },
  { k: "notes", t: "Notes", w: 302, h: 266, a: [560, 10, -12, 1], b: [326, 442, 0, 1], d: 0.33 },
  { k: "music", t: "Music", w: 308, h: 336, a: [1030, 50, -5, 0.95], b: [960, 372, 0, 1], d: 0.4 },
];
const FONT = "-apple-system, BlinkMacSystemFont, 'SF Pro Text', system-ui, sans-serif";
function rr(g, x, y, w, h, r) { g.beginPath(); g.roundRect(x, y, w, h, r); }
function drawWin(g, W) {
  const { w, h } = W;
  g.shadowColor = "rgba(0,0,0,.5)"; g.shadowBlur = 40; g.shadowOffsetY = 14;
  rr(g, 0, 0, w, h, 14);
  g.fillStyle = W.k === "notes" ? "#ffd666" : W.k === "term" ? "#0b0d14" : W.k === "code" ? "#141626" : "#22253a";
  g.fill();
  g.shadowColor = "transparent";
  g.save(); rr(g, 0, 0, w, h, 14); g.clip();
  g.fillStyle = W.k === "notes" ? "rgba(0,0,0,.06)" : "rgba(255,255,255,.06)";
  g.fillRect(0, 0, w, 36);
  ["#ff5f57", "#febc2e", "#28c840"].forEach((c, i) => { g.fillStyle = c; g.beginPath(); g.arc(20 + i * 20, 18, 6.5, 0, 7); g.fill(); });
  g.fillStyle = W.k === "notes" ? "rgba(0,0,0,.5)" : "rgba(255,255,255,.6)";
  g.font = `500 15px ${FONT}`;
  g.fillText(W.t, 90, 23);
  const P = 16, top = 50;
  const line = (x, y, lw, c, lh = 10) => { g.fillStyle = c; rr(g, x, y, lw, lh, lh / 2); g.fill(); };
  if (W.k === "browser") {
    [0, 1, 2].forEach(i => { g.fillStyle = i ? "rgba(255,255,255,.1)" : "rgba(255,255,255,.22)"; rr(g, 90 + i * 96, 8, 88, 22, 7); g.fill(); });
    line(P, top, w - 2 * P, "rgba(255,255,255,.1)", 26);
    const gr = g.createLinearGradient(P, 0, w - P, 0);
    gr.addColorStop(0, "#ff8a5b"); gr.addColorStop(0.5, "#ff4f8b"); gr.addColorStop(1, "#7a5cff");
    g.fillStyle = gr; rr(g, P, top + 40, w - 2 * P, 130, 10); g.fill();
    for (let i = 0; i < 3; i++) { g.fillStyle = "rgba(255,255,255,.08)"; rr(g, P + i * ((w - 2 * P + 12) / 3), top + 184, (w - 2 * P - 24) / 3, h - top - 200, 10); g.fill(); }
  } else if (W.k === "code") {
    const cs = ["#c792ea", "#82aaff", "#c3e88d", "#f78c6c", "#89ddff"];
    [[0, 40], [1, 66], [1, 52], [2, 60], [2, 36], [1, 46], [0, 18], [0, 54], [1, 70], [1, 30]].forEach(([ind, pct], i) =>
      line(P + 22 + ind * 30, top + i * 25, (w - 80) * pct / 100, cs[i % 5]));
  } else if (W.k === "term") {
    g.font = `15px ui-monospace, Menlo, monospace`;
    [["$ make test", "#d6deeb"], ["✓ 48 passed", "#7fdb8a"], ["$ make install", "#d6deeb"], ["✓ DeskState.app", "#7fdb8a"], ["$ ▍", "#d6deeb"]]
      .forEach(([s, c], i) => { g.fillStyle = c; g.fillText(s, P, top + 20 + i * 24); });
  } else if (W.k === "notes") {
    line(P, top + 4, 120, "rgba(0,0,0,.4)", 14);
    [90, 75, 85, 60, 80, 50].forEach((pct, i) => line(P, top + 34 + i * 24, (w - 2 * P) * pct / 100, "rgba(0,0,0,.18)"));
  } else if (W.k === "chat") {
    g.font = `15px ${FONT}`;
    [["where's that tab?", 0], ["one sec…", 1], ["standup in 2", 0], ["found it 🙌", 1]].forEach(([s, me], i) => {
      const tw = g.measureText(s).width + 28, y = top + 6 + i * 52;
      g.fillStyle = me ? "#0a84ff" : "rgba(255,255,255,.14)";
      rr(g, me ? w - P - tw : P, y, tw, 36, 18); g.fill();
      g.fillStyle = "#fff"; g.fillText(s, (me ? w - P - tw : P) + 14, y + 23);
    });
  } else if (W.k === "music") {
    const cg = g.createConicGradient ? g.createConicGradient(0.7, w / 2, top + 80) : g.createLinearGradient(0, 0, w, 0);
    ["#ff5f6d", "#ffc371", "#47e5bc", "#4f7cff", "#ff5f6d"].forEach((c, i) => cg.addColorStop(i / 4, c));
    g.fillStyle = cg; rr(g, P, top, w - 2 * P, 170, 12); g.fill();
    line(P, top + 188, (w - 2 * P) * 0.7, "rgba(255,255,255,.7)", 12);
    line(P, top + 210, (w - 2 * P) * 0.45, "rgba(255,255,255,.3)", 10);
    line(P, top + 246, w - 2 * P, "rgba(255,255,255,.2)", 5);
    line(P, top + 246, (w - 2 * P) * 0.4, "#fff", 5);
  }
  g.restore();
  g.strokeStyle = "rgba(255,255,255,.14)"; g.lineWidth = 1.5; rr(g, 0.5, 0.5, w - 1, h - 1, 14); g.stroke();
}
const iconImg = new Image();
iconImg.src = "icon.png";
function drawScreen(p) {
  const g = screenCanvas.getContext("2d");
  g.drawImage(wallpaper, 0, 0);
  for (const W of WINS) {
    const t = snap(band(p, 0.2 + W.d * 0.38, 0.5 + W.d * 0.38));
    const x = lerp(W.a[0], W.b[0], t), y = lerp(W.a[1], W.b[1], t);
    const r = lerp(W.a[2], W.b[2], t) * Math.PI / 180, s = lerp(W.a[3], W.b[3], clamp(t));
    g.save();
    g.translate(x + W.w / 2, y + W.h / 2); g.rotate(r); g.scale(s, s); g.translate(-W.w / 2, -W.h / 2);
    drawWin(g, W);
    g.restore();
  }
  // menu bar
  g.fillStyle = "rgba(20,22,40,.55)"; g.fillRect(0, 0, SW, 28);
  g.fillStyle = "#fff"; g.font = `600 15px ${FONT}`;
  g.beginPath(); g.arc(22, 14, 6, 0, 7); g.fill();
  g.fillText("Finder", 42, 19); g.font = `400 15px ${FONT}`;
  ["File", "Edit", "View", "Window"].forEach((s, i) => g.fillText(s, 104 + i * 52, 19));
  g.fillText("9:41", SW - 52, 19);
  // DeskState menu bar icon (a little desk)
  g.strokeStyle = "#fff"; g.lineWidth = 2; g.lineCap = "round";
  g.strokeRect(SW - 92, 8, 22, 4);
  g.beginPath(); g.moveTo(SW - 90, 12); g.lineTo(SW - 90, 22); g.moveTo(SW - 78, 12); g.lineTo(SW - 78, 22); g.lineTo(SW - 72, 22); g.lineTo(SW - 72, 12); g.stroke();
  // notification
  const done = band(p, 0.78, 0.9);
  if (done > 0) {
    g.save();
    g.globalAlpha = done;
    g.translate(SW - 16, 40 + (1 - done) * -40);
    g.scale(1.7, 1.7);
    g.translate(-SW, -42);
    g.shadowColor = "rgba(0,0,0,.45)"; g.shadowBlur = 30;
    g.fillStyle = "rgba(40,42,64,.92)"; rr(g, SW - 372, 42, 356, 76, 20); g.fill();
    g.shadowColor = "transparent";
    if (iconImg.complete) g.drawImage(iconImg, SW - 358, 54, 52, 52);
    g.fillStyle = "#fff"; g.font = `600 17px ${FONT}`; g.fillText("Restored “Work”", SW - 294, 74);
    g.fillStyle = "rgba(255,255,255,.65)"; g.font = `400 15px ${FONT}`; g.fillText("6 windows · 14 tabs", SW - 294, 98);
    g.restore();
  }
  screenTex.needsUpdate = true;
}

/* ------------------------------------------------------------------ */
/* Camera path, mood, resize, render                                   */
/* ------------------------------------------------------------------ */
const CAM_A = { pos: new V3(1.6, 1.95, 2.55), look: new V3(0.05, 0.86, 0.15) };
const CAM_B = { pos: new V3(0.0, 1.52, 2.12), look: new V3(0.0, 0.97, -0.12) };
const camPos = new V3(), camLook = new V3();
const pointer = { x: 0, y: 0, tx: 0, ty: 0 };
if (matchMedia("(pointer: fine) and (prefers-reduced-motion: no-preference)").matches) {
  addEventListener("pointermove", e => { pointer.tx = e.clientX / innerWidth - 0.5; pointer.ty = e.clientY / innerHeight - 0.5; });
}
let fit = 1;
function resize() {
  const w = canvas.clientWidth, h = canvas.clientHeight;
  if (!w || !h) return;
  renderer.setSize(w, h, false);
  camera.aspect = w / h;
  fit = camera.aspect < 1.6 ? Math.pow(1.6 / camera.aspect, camera.aspect < 1 ? 0.7 : 0.85) : 1;
  camera.updateProjectionMatrix();
}
new ResizeObserver(resize).observe(canvas);
resize();

const SUN_A = new C(0xff9a5a), SUN_B = new C(0xfff1dc);
let lastP = -1, lastMood = -1;
function render(p) {
  // clutter
  for (const m of movers) {
    const t = band(p, 0.2 + m.d * 0.4, 0.48 + m.d * 0.4), e = ease(t);
    m.obj.position.lerpVectors(m.pa, m.pb, e);
    m.obj.position.y += Math.sin(Math.PI * e) * m.lift;
    m.obj.quaternion.slerpQuaternions(m.qa, m.qb, e);
    if (m.vanish) {
      const s = 1 - band(t, 0.8, 1);
      m.obj.scale.setScalar(m.s * s);
      m.obj.visible = s > 0.001;
    }
    m.onT?.(t);
  }
  // monitor content (only redraw when it changes)
  if (Math.abs(p - lastP) > 0.0004 || lastP < 0) { drawScreen(p); lastP = p; }

  // mood: dusk mess → bright morning
  const mood = band(p, 0.2, 0.9);
  sun.color.copy(SUN_A).lerp(SUN_B, mood);
  sun.intensity = lerp(1.3, 3.4, mood);
  hemi.intensity = lerp(0.22, 0.75, mood);
  lamp.intensity = lerp(7, 2.2, mood);
  renderer.toneMappingExposure = lerp(0.82, 1.02, mood);
  if (Math.abs(mood - lastMood) > 0.004) { drawSky(mood); lastMood = mood; }
  hourHand.rotation.z = -(Math.PI / 6) * (6 + p * 3);
  minHand.rotation.z = -p * Math.PI * 2 * 3;

  // camera
  pointer.x += (pointer.tx - pointer.x) * 0.06;
  pointer.y += (pointer.ty - pointer.y) * 0.06;
  const c = ease(band(p, 0.0, 0.92));
  camLook.lerpVectors(CAM_A.look, CAM_B.look, c);
  camPos.lerpVectors(CAM_A.pos, CAM_B.pos, c).sub(camLook).multiplyScalar(fit).add(camLook);
  camPos.x += pointer.x * 0.25;
  camPos.y -= pointer.y * 0.12;
  camera.position.copy(camPos);
  camera.lookAt(camLook);
  const dist = camPos.distanceTo(camLook);
  scene.fog.near = dist + 1.2;
  scene.fog.far = dist + 6;

  renderer.render(scene, camera);
}

window.officeRender = render;
render(window.deskProgress || 0);
document.documentElement.classList.add("has3d");
