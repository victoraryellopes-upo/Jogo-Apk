import * as THREE from "three";
import { GB, TILE, cityMaterial } from "./gfx";

// ───────────────────────── Personagens (SkinnedMesh) ─────────────────────────
export type Look = { skin: number; shirt: number; pants: number; hair: number; shoes?: number; cap?: number; dress?: boolean; vest?: number };
export type Pose = "idle" | "walk" | "run" | "punch" | "aim" | "sit" | "ride" | "dead" | "talk";

// índices dos ossos
const HIPS = 0, SPINE = 1, HEAD = 2, ARM_L = 3, FORE_L = 4, ARM_R = 5, FORE_R = 6, LEG_L = 7, SHIN_L = 8, LEG_R = 9, SHIN_R = 10;
const BONES: [number, number, number, number][] = [
  // pai, x, y, z (posição absoluta na pose base)
  [-1, 0, 0.98, 0], [HIPS, 0, 1.08, 0], [SPINE, 0, 1.6, 0],
  [SPINE, -0.25, 1.48, 0], [ARM_L, -0.29, 1.17, 0], [SPINE, 0.25, 1.48, 0], [ARM_R, 0.29, 1.17, 0],
  [HIPS, -0.11, 0.95, 0], [LEG_L, -0.11, 0.52, 0], [HIPS, 0.11, 0.95, 0], [LEG_R, 0.11, 0.52, 0],
];

const geoCache = new Map<string, THREE.BufferGeometry>();
function bodyGeometry(l: Look) {
  const id = JSON.stringify(l);
  let geom = geoCache.get(id);
  if (geom) return geom;
  const g = new GB();
  const skin: number[] = [];
  const part = (bone: number, draw: () => void) => {
    const n = g.pos.length / 3;
    draw();
    for (let i = n; i < g.pos.length / 3; i++) skin.push(bone);
  };
  // membro afunilado com juntas arredondadas
  const limb = (x: number, y0: number, y1: number, r0: number, r1: number, c: number) => {
    g.cyl(x, y0, 0, r0, r1, y1 - y0, 8, c, 0, false);
    ball(x, y0, 0, r0, r0, r0, c);
    ball(x, y1, 0, r1, r1, r1, c);
  };
  const ball = (x: number, y: number, z: number, rx: number, ry: number, rz: number, c: number) => {
    const s = 9, t = 6;
    const p = (i: number, j: number): [number, number, number] => {
      const a = (i / s) * Math.PI * 2, b = (j / t) * Math.PI - Math.PI / 2;
      return [x + Math.sin(a) * Math.cos(b) * rx, y + Math.sin(b) * ry, z + Math.cos(a) * Math.cos(b) * rz];
    };
    for (let i = 0; i < s; i++)
      for (let j = 0; j < t; j++) g.quad(p(i, j), p(i + 1, j), p(i + 1, j + 1), p(i, j + 1), c);
  };
  const torso = l.vest ?? l.shirt;
  part(HIPS, () => {
    ball(0, 0.99, 0, 0.19, 0.13, 0.13, l.dress ? l.shirt : l.pants);
    if (l.dress) g.cyl(0, 0.6, 0, 0.27, 0.17, 0.42, 10, l.shirt, 0, false);
  });
  part(SPINE, () => {
    g.cyl(0, 1.02, 0, 0.17, 0.2, 0.3, 10, torso, 0, false);
    ball(0, 1.36, 0, 0.23, 0.2, 0.135, torso);
    g.cyl(0, 1.5, 0, 0.065, 0.06, 0.12, 8, l.skin, 0, false);
  });
  part(HEAD, () => {
    ball(0, 1.74, 0, 0.135, 0.165, 0.145, l.skin);
    ball(0, 1.8, -0.02, 0.15, 0.125, 0.155, l.cap ?? l.hair);
    if (l.dress) ball(0, 1.68, -0.08, 0.15, 0.2, 0.09, l.hair);
    if (l.cap !== undefined) g.box(0, 1.8, 0.16, 0.16, 0.025, 0.12, l.cap);
    for (const x of [-0.048, 0.048]) ball(x, 1.755, 0.135, 0.019, 0.014, 0.012, 0x1c1410);
    ball(0, 1.718, 0.147, 0.022, 0.03, 0.022, l.skin);
    g.box(0, 1.66, 0.13, 0.065, 0.014, 0.012, 0x7a3b32);
  });
  for (const [arm, fore, x] of [[ARM_L, FORE_L, -1], [ARM_R, FORE_R, 1]] as const) {
    part(arm, () => {
      limb(x * 0.245, 1.34, 1.45, 0.058, 0.06, l.shirt);
      limb(x * 0.275, 1.17, 1.34, 0.046, 0.055, l.skin);
    });
    part(fore, () => {
      limb(x * 0.3, 0.9, 1.17, 0.038, 0.052, l.skin);
      ball(x * 0.305, 0.84, 0.005, 0.042, 0.075, 0.055, l.skin);
    });
  }
  for (const [leg, shin, x] of [[LEG_L, SHIN_L, -0.105], [LEG_R, SHIN_R, 0.105]] as const) {
    part(leg, () => limb(x, 0.52, 0.95, 0.068, 0.095, l.dress ? l.skin : l.pants));
    part(shin, () => {
      limb(x, 0.1, 0.52, 0.048, 0.067, l.dress ? l.skin : l.pants);
      ball(x, 0.065, 0.055, 0.072, 0.065, 0.14, l.shoes ?? 0x2b2b2b);
    });
  }
  geom = g.geometry();
  const n = geom.attributes.position.count;
  const si = new Uint16Array(n * 4), sw = new Float32Array(n * 4);
  for (let i = 0; i < n; i++) {
    si[i * 4] = skin[i];
    sw[i * 4] = 1;
  }
  geom.setAttribute("skinIndex", new THREE.BufferAttribute(si, 4));
  geom.setAttribute("skinWeight", new THREE.BufferAttribute(sw, 4));
  geoCache.set(id, geom);
  return geom;
}

export class Human {
  root = new THREE.Group();
  private bones: THREE.Bone[] = [];
  private mesh!: THREE.SkinnedMesh;
  private t = Math.random() * 10;
  constructor(look: Look) {
    BONES.forEach(([parent, x, y, z]) => {
      const b = new THREE.Bone();
      const pp = parent >= 0 ? BONES[parent] : [0, 0, 0, 0];
      b.position.set(x - pp[1], y - pp[2], z - pp[3]);
      if (parent >= 0) this.bones[parent].add(b);
      this.bones.push(b);
    });
    this.build(look);
  }
  build(look: Look) {
    if (this.mesh) {
      this.mesh.geometry = bodyGeometry(look);
      return;
    }
    this.mesh = new THREE.SkinnedMesh(bodyGeometry(look), cityMaterial());
    this.mesh.add(this.bones[0]);
    this.root.add(this.mesh);
    this.mesh.updateMatrixWorld(true);
    this.mesh.bind(new THREE.Skeleton(this.bones));
    this.mesh.castShadow = true;
    this.mesh.frustumCulled = false;
  }
  animate(pose: Pose, dt: number, speed = 1) {
    const b = this.bones;
    this.t += dt * (pose === "run" ? 10.5 : pose === "walk" ? 4.2 * Math.max(0.7, speed / 1.6) : pose === "punch" ? 14 : 2);
    const t = this.t, s = Math.sin(t);
    const k = Math.min(1, dt * 14);
    const set = (i: number, x: number, z = 0, y = 0) => {
      const r = b[i].rotation;
      r.x += (x - r.x) * k;
      r.y += (y - r.y) * k;
      r.z += (z - r.z) * k;
    };
    let hipY = 0.98, lean = 0;
    let aL = 0, aR = 0, fL = -0.12, fR = -0.12, lL = 0, lR = 0, sL = 0, sR = 0, zL = -0.04, zR = 0.04, head = 0, twist = 0;
    if (pose === "walk" || pose === "run") {
      const run = pose === "run";
      const A = run ? 0.95 : 0.52;
      lL = -s * A;
      lR = s * A;
      sL = Math.max(0, Math.cos(t)) * (run ? 1.5 : 0.8);
      sR = Math.max(0, -Math.cos(t)) * (run ? 1.5 : 0.8);
      aL = s * A * 0.8;
      aR = -s * A * 0.8;
      fL = fR = run ? -1.4 : -0.3;
      lean = run ? 0.22 : 0.05;
      hipY += Math.abs(Math.cos(t)) * (run ? 0.07 : 0.035) - 0.03;
      twist = s * 0.1;
    } else if (pose === "punch") {
      const p = Math.max(0, s);
      aR = -0.6 - p * 1.1;
      fR = -1.9 + p * 1.8;
      aL = -0.8;
      fL = -1.9;
      twist = -p * 0.4;
      lL = -0.25;
      lR = 0.2;
    } else if (pose === "aim") {
      aR = -1.55;
      fR = -0.05;
      aL = -1.3;
      fL = -0.5;
      zL = 0.45;
    } else if (pose === "sit" || pose === "ride") {
      hipY = pose === "ride" ? 0.9 : 0.6;
      lL = lR = pose === "ride" ? -1.15 : -1.5;
      sL = sR = 1.35;
      aL = aR = -1.0;
      fL = fR = -0.45;
      lean = pose === "ride" ? 0.3 : -0.05;
    } else if (pose === "talk") {
      aR = -0.4 + Math.sin(t * 1.3) * 0.25;
      fR = -1.2 + s * 0.4;
      head = Math.sin(t * 0.7) * 0.1;
    } else if (pose === "idle") {
      hipY += Math.sin(t) * 0.006;
      head = Math.sin(t * 0.23) * 0.25;
    }
    b[HIPS].position.y += (hipY - b[HIPS].position.y) * k;
    set(HIPS, pose === "dead" ? 0 : 0, 0, twist);
    set(SPINE, lean, 0, -twist * 1.6);
    set(HEAD, -lean * 0.6, 0, head);
    set(ARM_L, aL, zL);
    set(ARM_R, aR, zR);
    set(FORE_L, fL);
    set(FORE_R, fR);
    set(LEG_L, lL);
    set(LEG_R, lR);
    set(SHIN_L, sL);
    set(SHIN_R, sR);
    // queda
    const m = this.mesh;
    const fall = pose === "dead" ? -Math.PI / 2 : 0;
    m.rotation.x += (fall - m.rotation.x) * Math.min(1, dt * 7);
    m.position.y = (-m.rotation.x / (Math.PI / 2)) * 0.2;
  }
}

const SKINS = [0x8d5a3b, 0xb97a56, 0xd39b76, 0x6e442d, 0xa86f4b, 0xe0ac87];
const SHIRTS = [0xd32f2f, 0x1976d2, 0xfbc02d, 0x388e3c, 0xffffff, 0x8e24aa, 0xf06292, 0x26a69a, 0xff7043, 0x546e7a];
const PANTS = [0x263e66, 0x37474f, 0x795548, 0x212121, 0x8d8570, 0x1565c0];
export function randomLook(i: number): Look {
  const h = (n: number) => Math.abs(Math.floor(Math.sin(i * 12.9898 + n * 78.233) * 43758.5453));
  return {
    skin: SKINS[h(1) % SKINS.length], shirt: SHIRTS[h(2) % SHIRTS.length], pants: PANTS[h(3) % PANTS.length],
    hair: [0x1a120c, 0x2e1b10, 0x0d0d0d, 0x5a3a22, 0x9e9e9e][h(4) % 5], dress: h(5) % 4 === 0,
    cap: h(6) % 6 === 0 ? SHIRTS[h(7) % SHIRTS.length] : undefined, shoes: [0x2b2b2b, 0x6d4c41, 0xeeeeee, 0x1565c0][h(8) % 4],
  };
}

// ───────────────────────── Veículos ─────────────────────────
export type VType = "hatch" | "sedan" | "picape" | "moto" | "onibus" | "taxi" | "mototaxi" | "caminhao" | "viatura";
export type VSpec = { name: string; len: number; wid: number; max: number; acc: number; turn: number; hp: number; moto?: boolean };
export const VSPECS: Record<VType, VSpec> = {
  hatch: { name: "Hatch 1.0", len: 3.9, wid: 1.75, max: 34, acc: 11, turn: 2.1, hp: 100 },
  sedan: { name: "Sedan 1.6", len: 4.4, wid: 1.8, max: 39, acc: 12, turn: 1.9, hp: 110 },
  picape: { name: "Picape", len: 4.5, wid: 1.8, max: 35, acc: 11, turn: 1.8, hp: 130 },
  moto: { name: "Moto 160", len: 2.0, wid: 0.75, max: 37, acc: 16, turn: 2.6, hp: 60, moto: true },
  mototaxi: { name: "Moto de mototáxi", len: 2.0, wid: 0.75, max: 34, acc: 14, turn: 2.6, hp: 60, moto: true },
  onibus: { name: "Ônibus urbano", len: 10, wid: 2.5, max: 22, acc: 5, turn: 1.0, hp: 320 },
  taxi: { name: "Táxi", len: 4.4, wid: 1.8, max: 36, acc: 11, turn: 1.9, hp: 110 },
  caminhao: { name: "Caminhão", len: 7.4, wid: 2.4, max: 24, acc: 6, turn: 1.1, hp: 260 },
  viatura: { name: "Viatura PM", len: 4.5, wid: 1.85, max: 38, acc: 13, turn: 2.0, hp: 160 },
};
export const PAINTS = [0xffffff, 0xc62828, 0x1e1e1e, 0x9e9e9e, 0x1565c0, 0x757575, 0xb71c1c, 0x2e7d32, 0xf9a825];

const vcache = new Map<string, THREE.BufferGeometry>();
function vehicleGeometry(type: VType, color: number) {
  const id = type + color;
  let geom = vcache.get(id);
  if (geom) return geom;
  const g = new GB();
  const S = VSPECS[type];
  const L = S.len, W = S.wid;
  const glass = 0x2c4a63, tire = 0x17171a;
  const wheel = (x: number, z: number, r: number, w: number) => {
    const seg = 10;
    for (let i = 0; i < seg; i++) {
      const a = (i / seg) * Math.PI * 2, b = ((i + 1) / seg) * Math.PI * 2;
      const p = (t: number, dx: number, rr = r): [number, number, number] => [x + dx, r + Math.cos(t) * rr, z + Math.sin(t) * rr];
      g.quad(p(a, -w / 2), p(b, -w / 2), p(b, w / 2), p(a, w / 2), tire);
      for (const s of [-1, 1]) {
        const c: [number, number, number] = [x + (s * w) / 2, r, z];
        const hub = (t: number) => p(t, (s * w) / 2, r * 0.55);
        const q = [p(a, (s * w) / 2), p(b, (s * w) / 2), hub(b), hub(a)];
        if (s > 0) {
          g.quad(q[0], q[3], q[2], q[1], tire);
          g.tri(c, hub(b), hub(a), 0xc9cdd1);
        } else {
          g.quad(q[0], q[1], q[2], q[3], tire);
          g.tri(c, hub(a), hub(b), 0xc9cdd1);
        }
      }
    }
  };
  // tronco de pirâmide no eixo z (cabine com vidros inclinados)
  const cabin = (z0: number, z1: number, t0: number, t1: number, y0: number, y1: number, w: number, roof: number) => {
    const a = w / 2, b = w / 2 - 0.14;
    g.quad([-a, y0, z1], [a, y0, z1], [b, y1, t1], [-b, y1, t1], glass);
    g.quad([a, y0, z0], [-a, y0, z0], [-b, y1, t0], [b, y1, t0], glass);
    g.quad([a, y0, z1], [a, y0, z0], [b, y1, t0], [b, y1, t1], glass);
    g.quad([-a, y0, z0], [-a, y0, z1], [-b, y1, t1], [-b, y1, t0], glass);
    g.quad([-b, y1, t1], [b, y1, t1], [b, y1, t0], [-b, y1, t0], roof);
    const zm = (t0 + t1) / 2;
    for (const s of [-1, 1]) g.beam([s * a, y0, (z0 + z1) / 2], [s * b, y1, zm], 0.05, roof);
  };
  const lights = () => {
    for (const x of [-W * 0.34, W * 0.34]) {
      g.box(x, 0.66, L / 2, 0.34, 0.14, 0.06, 0xfff6d0, TILE.lamp);
      g.box(x, 0.7, -L / 2, 0.3, 0.16, 0.06, 0xff1f1f);
    }
    g.box(0, 0.44, L / 2 + 0.02, 0.5, 0.15, 0.03, 0xeeeeee);
    g.box(0, 0.5, -L / 2 - 0.02, 0.5, 0.15, 0.03, 0xeeeeee);
  };
  if (S.moto) {
    wheel(0, 0.68, 0.33, 0.14);
    wheel(0, -0.66, 0.33, 0.17);
    g.box(0, 0.4, 0, 0.28, 0.3, 0.7, 0x555a60); // motor
    g.box(0, 0.68, 0.18, 0.34, 0.26, 0.55, color); // tanque
    g.box(0, 0.73, -0.38, 0.28, 0.12, 0.7, 0x151515); // banco
    g.box(0, 0.62, -0.75, 0.24, 0.16, 0.35, color);
    g.beam([0, 0.33, 0.68], [0, 1.02, 0.42], 0.06, 0xb0b5ba);
    g.box(0, 1.02, 0.4, 0.72, 0.05, 0.05, 0x222222);
    g.box(0, 0.86, 0.52, 0.24, 0.2, 0.14, color);
    g.box(0, 0.9, 0.6, 0.16, 0.12, 0.03, 0xfff6d0, TILE.lamp);
    g.box(0, 0.72, -0.94, 0.12, 0.08, 0.05, 0xff1f1f);
    g.beam([0.17, 0.35, 0], [0.17, 0.45, -0.85], 0.045, 0x9a9a9a);
    if (type === "mototaxi") g.box(0, 0.82, -0.86, 0.4, 0.06, 0.2, 0xfbc02d);
  } else if (type === "onibus") {
    for (const x of [-1.1, 1.1]) for (const z of [-3.2, 3.2]) wheel(x, z, 0.52, 0.34);
    g.box(0, 0.45, 0, W, 1.05, L, color);
    g.box(0, 1.5, 0, W - 0.04, 0.95, L - 0.1, glass);
    g.box(0, 2.45, 0, W, 0.5, L, 0xf5f5f5);
    for (let z = -L / 2 + 0.2; z < L / 2; z += 1.6) g.box(0, 1.5, z, W, 0.95, 0.12, 0xf5f5f5);
    g.box(0, 0.95, 0, W + 0.02, 0.25, L + 0.02, 0x2e7d32);
    g.box(0, 2.55, L / 2 + 0.02, 1.6, 0.3, 0.02, 0xffc107, TILE.lamp);
    lights();
  } else if (type === "caminhao") {
    for (const x of [-1.05, 1.05]) for (const z of [-2.7, -1.5, 2.5]) wheel(x, z, 0.52, 0.34);
    g.box(0, 0.6, 0, W * 0.8, 0.4, L - 0.4, 0x333333);
    g.box(0, 0.8, 2.6, W, 1.0, 2.1, color);
    cabin(1.55, 3.65, 1.65, 3.4, 1.8, 2.8, W, color);
    g.box(0, 1.05, -1.2, W, 1.9, 4.8, 0xe8e2d0);
    for (let z = -3.4; z < 1.1; z += 0.9) g.box(0, 1.05, z, W + 0.05, 1.9, 0.1, 0xbcaf8f);
    lights();
  } else {
    for (const x of [-W / 2 + 0.12, W / 2 - 0.12]) for (const z of [-L * 0.31, L * 0.32]) wheel(x, z, 0.35, 0.24);
    g.box(0, 0.33, 0, W, 0.5, L * 0.99, color);
    g.box(0, 0.28, L / 2 - 0.1, W + 0.04, 0.22, 0.25, 0x303030);
    g.box(0, 0.28, -L / 2 + 0.1, W + 0.04, 0.22, 0.25, 0x303030);
    g.quad([-W / 2, 0.83, L / 2], [W / 2, 0.83, L / 2], [W / 2, 0.98, L * 0.18], [-W / 2, 0.98, L * 0.18], color);
    for (const s of [-1, 1]) {
      const x = (s * W) / 2;
      const a: [number, number, number] = [x, 0.83, L / 2], b: [number, number, number] = [x, 0.98, L * 0.18], c: [number, number, number] = [x, 0.83, L * 0.18];
      if (s > 0) g.tri(a, c, b, color);
      else g.tri(a, b, c, color);
    }
    if (type === "picape") {
      g.box(0, 0.83, -0.02, W, 0.15, L * 0.4, color);
      cabin(-L * 0.18, L * 0.2, -L * 0.14, L * 0.07, 0.98, 1.62, W - 0.04, color);
      for (const s of [-1, 1]) g.box((s * (W - 0.12)) / 2, 0.83, -L * 0.34, 0.12, 0.35, L * 0.31, color);
      g.box(0, 0.83, -L / 2 + 0.06, W, 0.35, 0.12, color);
    } else {
      const sedan = type !== "hatch";
      g.box(0, 0.83, sedan ? -L * 0.16 : -L * 0.16, W, 0.15, sedan ? L * 0.68 : L * 0.68, color);
      cabin(sedan ? -L * 0.3 : -L * 0.48, L * 0.2, sedan ? -L * 0.19 : -L * 0.43, L * 0.04, 0.98, 1.52, W - 0.04, color);
    }
    lights();
    if (type === "taxi") {
      g.box(0, 1.53, -0.2, 0.6, 0.2, 0.3, 0xffd54f, TILE.lamp);
      g.box(0, 0.6, 0, W + 0.02, 0.14, L * 0.6, 0x1565c0);
    }
    if (type === "viatura") {
      g.box(-0.35, 1.53, -0.2, 0.6, 0.18, 0.3, 0x2962ff, TILE.lamp);
      g.box(0.35, 1.53, -0.2, 0.6, 0.18, 0.3, 0xff1744, TILE.lamp);
      g.box(0, 0.55, 0, W + 0.02, 0.22, L * 0.75, 0x1a3a7a);
    }
  }
  geom = g.geometry();
  vcache.set(id, geom);
  return geom;
}

export function vehicleMesh(type: VType, color: number) {
  const m = new THREE.Mesh(vehicleGeometry(type, color), cityMaterial());
  m.castShadow = true;
  return m;
}
export function vehicleColor(type: VType, i: number) {
  if (type === "taxi" || type === "viatura") return 0xffffff;
  if (type === "onibus") return [0x2e7d32, 0x1565c0, 0xf57c00, 0xc62828][i % 4];
  return PAINTS[i % PAINTS.length];
}
