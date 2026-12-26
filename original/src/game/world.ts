import * as THREE from "three";
import { mergeGeometries } from "three/examples/jsm/utils/BufferGeometryUtils.js";
import data from "./mapdata.json";
import { GB, TILE, SIGNS, textSprite } from "./gfx";
import { BAIRROS, BOUNDS, POIS, bairroAt, type Style, type V2 } from "./geo";
import { buildLandmarks } from "./landmarks";

export type Road = { name: string; cls: number; oneway: boolean; pts: V2[]; w: number };
export type Box = { x: number; z: number; hw: number; hd: number; c: number; s: number };
type Building = { x: number; z: number; w: number; d: number; yaw: number; style: Style; seed: number };
type Tree = { x: number; z: number; palm: boolean; s: number };

const CH = 220; // tamanho do bloco
const key = (i: number, j: number) => i * 1000 + j;
export const rng = (seed: number) => () => {
  seed = (seed * 16807) % 2147483647;
  return (seed - 1) / 2147483646;
};

export function segDist(px: number, pz: number, a: V2, b: V2) {
  const dx = b.x - a.x, dz = b.z - a.z;
  const t = Math.max(0, Math.min(1, ((px - a.x) * dx + (pz - a.z) * dz) / (dx * dx + dz * dz || 1)));
  return Math.hypot(px - a.x - dx * t, pz - a.z - dz * t);
}

const flat = (a: number[]) => {
  const r: V2[] = [];
  for (let i = 0; i < a.length; i += 2) r.push({ x: a[i], z: a[i + 1] });
  return r;
};

// Trechos longos são subdivididos para o streaming e a detecção de asfalto.
function densify(pts: V2[], max = 40) {
  const out = [pts[0]];
  for (let i = 1; i < pts.length; i++) {
    const a = pts[i - 1], b = pts[i];
    const n = Math.ceil(Math.hypot(b.x - a.x, b.z - a.z) / max);
    for (let k = 1; k < n; k++) out.push({ x: a.x + ((b.x - a.x) * k) / n, z: a.z + ((b.z - a.z) * k) / n });
    out.push(b);
  }
  return out;
}

export const RIVERS = (data.rivers as [number, number[]][]).map(([poti, p]) => ({
  poti: !!poti,
  half: poti ? 22 : 36,
  pts: flat(p),
}));
export const ROADS: Road[] = (data.roads as [number, number, number, number[]][]).map(([n, cls, ow, p]) => ({
  name: data.names[n],
  cls,
  oneway: !!ow,
  pts: densify(flat(p)),
  w: cls === 0 ? (ow ? 8 : 11) : cls === 1 ? (ow ? 7 : 9.5) : ow ? 5.5 : 7.5,
}));

// Índices espaciais de rios
const riverGrid = new Map<number, { a: V2; b: V2; half: number }[]>();
for (const r of RIVERS)
  for (let i = 1; i < r.pts.length; i++) {
    const a = r.pts[i - 1], b = r.pts[i], pad = r.half + 12;
    for (let x = Math.floor((Math.min(a.x, b.x) - pad) / 100); x <= Math.floor((Math.max(a.x, b.x) + pad) / 100); x++)
      for (let z = Math.floor((Math.min(a.z, b.z) - pad) / 100); z <= Math.floor((Math.max(a.z, b.z) + pad) / 100); z++) {
        const k = key(x, z);
        if (!riverGrid.has(k)) riverGrid.set(k, []);
        riverGrid.get(k)!.push({ a, b, half: r.half });
      }
  }
/** Distância até a margem (negativa = dentro do rio). */
export function riverDist(x: number, z: number) {
  let best = 1e9;
  for (const s of riverGrid.get(key(Math.floor(x / 100), Math.floor(z / 100))) || [])
    best = Math.min(best, segDist(x, z, s.a, s.b) - s.half);
  return best;
}

// Grade de ocupação (3 m) usada para posicionar construções sem invadir ruas/rios.
const OC = 3;
const OW = Math.ceil((BOUNDS.maxX - BOUNDS.minX) / OC);
const OH = Math.ceil((BOUNDS.maxZ - BOUNDS.minZ) / OC);

export class World {
  group = new THREE.Group();
  occ = new Uint8Array(OW * OH); // 1 via, 2 rio, 3 construção/área reservada
  private boxes = new Map<number, Box[]>();
  private buildings = new Map<number, Building[]>();
  private trees = new Map<number, Tree[]>();
  private lamps = new Map<number, { x: number; z: number; yaw: number }[]>();
  private roadSegs = new Map<number, { r: Road; i: number }[]>();
  private chunks = new Map<number, THREE.Group>();
  private queue: [number, number][] = [];
  signs: THREE.Sprite[] = [];
  labels: THREE.Sprite[] = [];
  buildingCount = 0;

  constructor() {
    this.markBase();
    buildLandmarks(this);
    this.placeBuildings();
    this.buildGround();
    for (const b of BAIRROS) {
      const s = textSprite(b.name.toUpperCase(), "#ffe082", "rgba(20,20,20,.55)", 2.2);
      s.position.set(b.x, 48, b.z);
      this.signs.push(s);
      this.group.add(s);
    }
  }

  private idx(x: number, z: number) {
    const i = Math.floor((x - BOUNDS.minX) / OC), j = Math.floor((z - BOUNDS.minZ) / OC);
    return i < 0 || j < 0 || i >= OW || j >= OH ? -1 : j * OW + i;
  }
  private rect(x: number, z: number, w: number, d: number, yaw: number, fn: (i: number) => boolean | void) {
    const c = Math.cos(yaw), s = Math.sin(yaw);
    const nx = Math.ceil(w / OC) + 1, nz = Math.ceil(d / OC) + 1;
    for (let a = 0; a <= nx; a++)
      for (let b = 0; b <= nz; b++) {
        const lx = (a / nx - 0.5) * w, lz = (b / nz - 0.5) * d;
        const i = this.idx(x + lx * c + lz * s, z - lx * s + lz * c);
        if (fn(i) === false) return false;
      }
    return true;
  }
  isFree(x: number, z: number, w: number, d: number, yaw = 0) {
    return this.rect(x, z, w, d, yaw, (i) => i >= 0 && this.occ[i] === 0);
  }
  reserve(x: number, z: number, w: number, d: number, yaw = 0) {
    this.rect(x, z, w, d, yaw, (i) => {
      if (i >= 0 && !this.occ[i]) this.occ[i] = 3;
    });
  }
  /** Acha o espaço livre mais próximo da coordenada real (sem bloquear ruas). */
  findSpot(p: V2, w: number, d: number, max = 90): V2 {
    for (let r = 0; r <= max; r += 3)
      for (let a = 0; a < Math.max(1, r); a += 2) {
        const t = (a / Math.max(1, r)) * Math.PI * 2;
        const x = p.x + Math.cos(t) * r, z = p.z + Math.sin(t) * r;
        if (this.isFree(x, z, w, d)) return { x, z };
      }
    return { x: p.x, z: p.z };
  }
  addBox(x: number, z: number, w: number, d: number, yaw = 0) {
    const b: Box = { x, z, hw: w / 2, hd: d / 2, c: Math.cos(yaw), s: Math.sin(yaw) };
    const r = Math.hypot(b.hw, b.hd);
    for (let i = Math.floor((x - r) / 24); i <= Math.floor((x + r) / 24); i++)
      for (let j = Math.floor((z - r) / 24); j <= Math.floor((z + r) / 24); j++) {
        const k = key(i, j);
        if (!this.boxes.has(k)) this.boxes.set(k, []);
        this.boxes.get(k)!.push(b);
      }
  }
  addTree(x: number, z: number, palm: boolean, s = 1) {
    const k = key(Math.floor(x / CH), Math.floor(z / CH));
    if (!this.trees.has(k)) this.trees.set(k, []);
    this.trees.get(k)!.push({ x, z, palm, s });
  }

  private markBase() {
    for (let j = 0; j < OH; j++)
      for (let i = 0; i < OW; i++) {
        const x = BOUNDS.minX + (i + 0.5) * OC, z = BOUNDS.minZ + (j + 0.5) * OC;
        if (riverDist(x, z) < 7) this.occ[j * OW + i] = 2;
      }
    for (const r of ROADS)
      for (let i = 1; i < r.pts.length; i++) {
        const a = r.pts[i - 1], b = r.pts[i];
        const len = Math.hypot(b.x - a.x, b.z - a.z);
        const pad = r.w / 2 + 2.6;
        for (let t = 0; t <= len; t += OC * 0.7) {
          const x = a.x + ((b.x - a.x) * t) / (len || 1), z = a.z + ((b.z - a.z) * t) / (len || 1);
          for (let ox = -pad; ox <= pad; ox += OC)
            for (let oz = -pad; oz <= pad; oz += OC) {
              if (ox * ox + oz * oz > pad * pad) continue;
              const k = this.idx(x + ox, z + oz);
              if (k >= 0) this.occ[k] = 1;
            }
        }
        const k = key(Math.floor((a.x + b.x) / 2 / CH), Math.floor((a.z + b.z) / 2 / CH));
        if (!this.roadSegs.has(k)) this.roadSegs.set(k, []);
        this.roadSegs.get(k)!.push({ r, i });
      }
    // pontos de interação ficam desobstruídos
    for (const p of POIS) if (p.kind !== "landmark" && p.kind !== "mirante") this.reserve(p.x, p.z, 10, 10);
  }

  private placeBuildings() {
    const R = rng(91);
    const add = (x: number, z: number, w: number, d: number, yaw: number, style: Style) => {
      if (!this.isFree(x, z, w + 1, d + 1, yaw)) return;
      this.rect(x, z, w, d, yaw, (i) => {
        if (i >= 0) this.occ[i] = 3;
      });
      const k = key(Math.floor(x / CH), Math.floor(z / CH));
      if (!this.buildings.has(k)) this.buildings.set(k, []);
      this.buildings.get(k)!.push({ x, z, w, d, yaw, style, seed: 1 + Math.floor(R() * 1e6) });
      this.addBox(x, z, w, d, yaw);
      this.buildingCount++;
    };
    // Três fileiras ao longo das vias reais (frente, fundos, miolo).
    for (const [row, list] of [[0, ROADS], [1, ROADS], [2, ROADS]] as const)
      for (const r of list)
        for (let i = 1; i < r.pts.length; i++) {
          const a = r.pts[i - 1], b = r.pts[i];
          const len = Math.hypot(b.x - a.x, b.z - a.z);
          if (len < 4) continue;
          const ux = (b.x - a.x) / len, uz = (b.z - a.z) / len;
          const yaw = Math.atan2(-uz, ux);
          for (let t = 4; t < len - 2; t += 10.5 + R() * 3) {
            for (const side of [-1, 1]) {
              const style = bairroAt(a.x + ux * t, a.z + uz * t).style;
              const w = 7 + R() * 3, d = style === "centro" ? 9 : 7 + R() * 3;
              const off = r.w / 2 + 3.6 + d / 2 + row * 13.5 + (row ? R() * 3 : 0);
              const x = a.x + ux * t - uz * off * side, z = a.z + uz * t + ux * off * side;
              if (row === 2 && R() < 0.25) this.addTree(x, z, R() < 0.35, 0.8 + R() * 0.6);
              else add(x, z, w, d, yaw + (side > 0 ? Math.PI : 0), style);
            }
          }
          // arborização de calçada
          if (row === 0)
            for (let t = 9; t < len; t += 26) {
              const side = R() < 0.5 ? -1 : 1, off = r.w / 2 + 1.8;
              const x = a.x + ux * t - uz * off * side, z = a.z + uz * t + ux * off * side;
              if (riverDist(x, z) < 4) continue;
              if (R() < 0.45) this.addTree(x, z, r.cls === 0 && R() < 0.5, 0.75 + R() * 0.3);
              else if (r.cls < 2) {
                const k = key(Math.floor(x / CH), Math.floor(z / CH));
                if (!this.lamps.has(k)) this.lamps.set(k, []);
                this.lamps.get(k)!.push({ x, z, yaw: yaw + (side > 0 ? 0 : Math.PI) });
              }
            }
        }
    // vegetação ciliar e mata
    for (const r of RIVERS)
      for (let i = 1; i < r.pts.length; i++) {
        const a = r.pts[i - 1], b = r.pts[i];
        const len = Math.hypot(b.x - a.x, b.z - a.z);
        for (let t = 0; t < len; t += 4.5) {
          const side = R() < 0.5 ? -1 : 1, off = r.half + 4 + R() * 24;
          const x = a.x + ((b.x - a.x) * t) / len - ((b.z - a.z) / len) * off * side;
          const z = a.z + ((b.z - a.z) * t) / len + ((b.x - a.x) / len) * off * side;
          const k = this.idx(x, z);
          if (k >= 0 && this.occ[k] !== 1 && this.occ[k] !== 3 && riverDist(x, z) > 2) this.addTree(x, z, R() < 0.3, 0.9 + R() * 0.8);
        }
      }
    for (let n = 0; n < 9000; n++) {
      const x = BOUNDS.minX + R() * (BOUNDS.maxX - BOUNDS.minX), z = BOUNDS.minZ + R() * (BOUNDS.maxZ - BOUNDS.minZ);
      if (this.isFree(x, z, 4, 4)) this.addTree(x, z, R() < 0.25, 0.8 + R() * 0.8);
    }
  }

  private buildGround() {
    const size = 100;
    const green = new THREE.MeshLambertMaterial({ vertexColors: true });
    // agrupa os ladrilhos em blocos de 600 m para reduzir chamadas de desenho
    const blocks = new Map<string, THREE.BufferGeometry[]>();
    for (let gx = Math.floor(BOUNDS.minX / size) - 4; gx < Math.ceil(BOUNDS.maxX / size) + 4; gx++)
      for (let gz = Math.floor(BOUNDS.minZ / size) - 4; gz < Math.ceil(BOUNDS.maxZ / size) + 4; gz++) {
        const wet = riverGrid.has(key(gx, gz));
        const n = wet ? 16 : 2;
        const geom = new THREE.PlaneGeometry(size, size, n, n);
        geom.rotateX(-Math.PI / 2);
        const p = geom.attributes.position;
        const col = new Float32Array(p.count * 3);
        const c = new THREE.Color();
        for (let i = 0; i < p.count; i++) {
          const x = p.getX(i) + (gx + 0.5) * size, z = p.getZ(i) + (gz + 0.5) * size;
          const d = wet ? riverDist(x, z) : 1e9;
          let y = -0.05;
          const st = bairroAt(x, z).style;
          c.setHex(st === "centro" ? 0xa39b8c : st === "leste" ? 0x8f9a6a : st === "timon" ? 0xb08a63 : st === "norte" || st === "poty" ? 0x8a9457 : 0xb3946a);
          c.offsetHSL(0, 0, Math.sin(x * 0.13) * Math.cos(z * 0.17) * 0.035);
          if (d < 10) c.setHex(d < 1 ? 0x8c7a55 : 0x5f8a3c);
          if (d < 1) y = Math.max(-5, -0.05 + (d - 1) * 0.6);
          p.setXYZ(i, x, y, z);
          col.set([c.r, c.g, c.b], i * 3);
        }
        geom.setAttribute("color", new THREE.BufferAttribute(col, 3));
        geom.computeVertexNormals();
        geom.deleteAttribute("uv");
        const k = `${Math.floor(gx / 6)},${Math.floor(gz / 6)}`;
        if (!blocks.has(k)) blocks.set(k, []);
        blocks.get(k)!.push(geom);
      }
    for (const list of blocks.values()) {
      const m = new THREE.Mesh(mergeGeometries(list), green);
      m.receiveShadow = true;
      this.group.add(m);
      list.forEach((g) => g.dispose());
    }
    const water = new THREE.Mesh(
      new THREE.PlaneGeometry(9000, 9000).rotateX(-Math.PI / 2),
      new THREE.MeshPhongMaterial({ color: 0x467a80, shininess: 90, specular: 0x99aa99 }),
    );
    water.position.y = -1.6;
    this.group.add(water);
  }

  private roadGeometry(g: GB, segs: { r: Road; i: number }[]) {
    for (const { r, i } of segs) {
      const a = r.pts[i - 1], b = r.pts[i];
      const dx = b.x - a.x, dz = b.z - a.z, len = Math.hypot(dx, dz);
      if (len < 0.1) continue;
      const ux = dx / len, uz = dz / len;
      // eixo local: x ao longo da via, z lateral
      g.at(a.x, 0, a.z, Math.atan2(-uz, ux));
      const strip = (x0: number, x1: number, z: number, w: number, y: number, c: number) =>
        g.quad([x0, y, z + w / 2], [x1, y, z + w / 2], [x1, y, z - w / 2], [x0, y, z - w / 2], c);
      const h = r.w / 2;
      const y = 0.03 + (2 - r.cls) * 0.012 + (i % 3) * 0.002;
      strip(-h * 0.45, len + h * 0.45, 0, r.w, y, r.cls === 2 ? 0x55555a : 0x404046);
      if (r.oneway) for (let t = 3; t < len - 2; t += 8) strip(t, t + 3, 0, 0.18, y + 0.02, 0xdddddd);
      else for (let t = 2; t < len - 2; t += r.cls === 0 ? 4 : 7) strip(t, t + (r.cls === 0 ? 4 : 2.5), 0, 0.22, y + 0.02, 0xe8b923);
      // calçadas e pontes
      const steps = Math.ceil(len / 8);
      for (let s = 0; s < steps; s++) {
        const t0 = (len * s) / steps, t1 = (len * (s + 1)) / steps, tm = (t0 + t1) / 2;
        const rd = riverDist(a.x + ux * tm, a.z + uz * tm);
        for (const side of [-1, 1]) {
          if (rd < 8) {
            g.box(tm, -0.9, side * (h + 1.1), t1 - t0, 0.95, 2.2, 0xbdbdbd);
            g.box(tm, 0.9, side * (h + 2.1), t1 - t0, 0.18, 0.18, 0xeeeeee);
            g.box(t0, 0, side * (h + 2.1), 0.2, 1, 0.2, 0xdddddd);
          } else {
            const px = a.x + ux * tm - uz * side * (h + 1), pz = a.z + uz * tm + ux * side * (h + 1);
            const k = this.idx(px, pz);
            if (k >= 0 && t0 > 2 && t1 < len - 2) strip(t0, t1, side * (h + 0.9), 1.7, 0.02, 0xa9a49a);
          }
        }
        if (rd < 2) {
          g.box(tm, -0.9, 0, t1 - t0, 0.9, r.w, 0x9e9e9e, 0, 0, 0, false);
          if (s % 3 === 1) g.cyl(tm, -6, 0, 1.3, 1.3, 5.2, 8, 0xa8a49c);
        }
      }
    }
  }

  private building(g: GB, signs: GB, b: Building) {
    const R = rng(b.seed);
    const pick = <T,>(a: T[]) => a[Math.floor(R() * a.length)];
    const { w, d, style } = b;
    g.at(b.x, 0, b.z, b.yaw);
    const front = (h: number, tile: number, color = 0xffffff, bay = 0) => {
      const n = bay ? Math.max(1, Math.round(w / bay)) : 1;
      for (let i = 0; i < n; i++) {
        const x0 = -w / 2 + (w * i) / n, x1 = -w / 2 + (w * (i + 1)) / n;
        g.quad([x0, 0, d / 2 + 0.04], [x1, 0, d / 2 + 0.04], [x1, h, d / 2 + 0.04], [x0, h, d / 2 + 0.04], color, tile);
      }
    };
    const shop = () => {
      const t = TILE.sign + Math.floor(R() * SIGNS.length);
      front(3.8, style === "poty" && R() < 0.7 ? TILE.sign + 14 : t);
      g.box(0, 3.1, d / 2 + 0.7, w * 0.96, 0.14, 1.4, pick([0xc62828, 0x1e88e5, 0xfbc02d, 0x2e7d32, 0x757575]));
    };
    const roll = R();
    const commerce = { centro: 0.75, sudeste: 0.55, leste: 0.25, norte: 0.25, sul: 0.3, poty: 0.5, timon: 0.35 }[style];
    const tower = style === "leste" ? 0.14 : style === "centro" ? 0.05 : 0;
    if (roll < tower) {
      const h = 18 + Math.floor(R() * 6) * 4;
      const glass = R() < 0.3;
      g.box(0, 0, 0, w, h, d, glass ? 0xffffff : pick([0xf5f0e6, 0xd7ccc8, 0xcfd8dc, 0xffe0b2, 0xbcaaa4]), glass ? TILE.glass : TILE.apt, 7, 3.6);
      g.box(0, h, 0, w * 0.4, 2, d * 0.4, 0xb0bec5);
    } else if (roll < tower + commerce) {
      if (style === "centro") {
        const h = R() < 0.5 ? 4.2 : 7.6;
        const c = pick([0xffcc80, 0xef9a9a, 0x90caf9, 0xfff59d, 0xa5d6a7, 0xf8bbd0, 0xeeeeee]);
        g.box(0, 0, 0, w, h, d, c, TILE.colonial, 8, 3.8);
        if (h > 5) {
          for (let i = 0; i < 2; i++) g.quad([-w / 2 + (w * i) / 2, 3.9, d / 2 + 0.05], [-w / 2 + (w * (i + 1)) / 2, 3.9, d / 2 + 0.05], [-w / 2 + (w * (i + 1)) / 2, h, d / 2 + 0.05], [-w / 2 + (w * i) / 2, h, d / 2 + 0.05], c, TILE.colonial);
        }
        shop();
        g.box(0, h, d / 2 - 0.2, w, 0.8, 0.4, c);
      } else {
        const h = R() < 0.25 ? 7 : 4.2;
        g.box(0, 0, 0, w, h, d, pick([0xfff8e1, 0xffe0b2, 0xb3e5fc, 0xdcedc8, 0xffccbc, 0xeeeeee]), h > 5 ? TILE.apt : TILE.house2, 8, 3.5);
        shop();
      }
    } else {
      // casa brasileira: muro/fachada colorida e telhado cerâmico
      const h = style === "leste" && R() < 0.4 ? 6.4 : 3.4;
      const c = pick([0xfff3e0, 0xffe082, 0x80cbc4, 0xffab91, 0xb39ddb, 0xc5e1a5, 0x81d4fa, 0xfafafa, 0xe6b8a2]);
      const hw = w * 0.92, hd = d * 0.72;
      const walled = (style === "sul" || style === "leste" || R() < 0.3) && d > 7.5;
      const brick = (style === "sul" || style === "timon" || style === "norte") && R() < 0.12;
      g.box(0, 0, -(d - hd) / 2, hw, h, hd, brick ? 0xffffff : c, brick ? TILE.brick : TILE.house2, 7, 3.3);
      const z = -(d - hd) / 2 + hd / 2 + 0.04;
      if (!brick) g.quad([-hw / 2, 0, z], [hw / 2, 0, z], [hw / 2, 3.3, z], [-hw / 2, 3.3, z], c, R() < 0.5 ? TILE.house : TILE.house2);
      g.hip(0, h, -(d - hd) / 2, hw + 0.7, hd + 0.7, 1.6, pick([0xc1532f, 0xb34a2a, 0xd0704a, 0x9e4a32]));
      if (walled) {
        g.quad([-w / 2, 0, d / 2], [w / 2, 0, d / 2], [w / 2, 2.3, d / 2], [-w / 2, 2.3, d / 2], c, TILE.wall);
        g.box(0, 0, d / 2 - 0.15, w, 2.3, 0.2, c, 0, 0, 0, true);
        front(2.3, TILE.wall, c);
      }
      if (R() < 0.35) g.cyl(hw * 0.25, h + 0.6, -(d - hd) / 2 - 1, 0.7, 0.8, 1.2, 8, 0x1e6fd0); // caixa d'água
    }
    if (style === "poty" && R() < 0.6)
      for (let i = 0; i < 3; i++) {
        const x = -w / 3 + (i * w) / 3;
        signs.at(b.x, 0, b.z, b.yaw);
        signs.cyl(x, 0, d / 2 + 0.9, 0.25, 0.5, 0.5, 8, 0xb5562f);
        signs.cyl(x, 0.5, d / 2 + 0.9, 0.5, 0.18, 0.6, 8, 0xc9673a);
      }
  }

  private tree(g: GB, t: Tree) {
    const s = t.s;
    g.at(t.x, 0, t.z, (t.x * 7 + t.z) % 6);
    if (t.palm) {
      // carnaúba / babaçu
      g.cyl(0, 0, 0, 0.3 * s, 0.2 * s, 7 * s, 6, 0x8d7b64, 0, false);
      for (let i = 0; i < 7; i++) {
        const a = (i / 7) * Math.PI * 2;
        const top: [number, number, number] = [0, 7 * s, 0];
        const mid: [number, number, number] = [Math.cos(a) * 1.9 * s, 7.7 * s, Math.sin(a) * 1.9 * s];
        const tip: [number, number, number] = [Math.cos(a) * 3.4 * s, 6.3 * s, Math.sin(a) * 3.4 * s];
        const l: [number, number, number] = [mid[0] - Math.sin(a) * 0.6, mid[1], mid[2] + Math.cos(a) * 0.6];
        const r: [number, number, number] = [mid[0] + Math.sin(a) * 0.6, mid[1], mid[2] - Math.cos(a) * 0.6];
        for (const [p, q, u] of [[top, l, r], [l, tip, r]] as const) {
          g.tri(p, q, u, 0x4f8f34);
          g.tri(p, u, q, 0x3f7a2a);
        }
      }
    } else {
      g.cyl(0, 0, 0, 0.3 * s, 0.22 * s, 2.6 * s, 5, 0x6d4c33, 0, false);
      const c = [0x3f7d2c, 0x55892f, 0x2f6b2a, 0x668f38][Math.abs(Math.floor(t.x + t.z)) % 4];
      g.cyl(0, 2 * s, 0, 1.2 * s, 2.5 * s, 1.4 * s, 7, c, 0, false);
      g.cyl(0, 3.4 * s, 0, 2.5 * s, 1.5 * s, 1.4 * s, 7, c, 0, false);
      g.cyl(0, 4.8 * s, 0, 1.5 * s, 0, 0.8 * s, 7, c, 0, false);
    }
  }

  private makeChunk(i: number, j: number) {
    const k = key(i, j);
    const group = new THREE.Group();
    const main = new GB(), detail = new GB(), roads = new GB();
    this.roadGeometry(roads, this.roadSegs.get(k) || []);
    for (const b of this.buildings.get(k) || []) this.building(main, detail, b);
    for (const t of this.trees.get(k) || []) this.tree(main, t);
    for (const l of this.lamps.get(k) || []) {
      detail.at(l.x, 0, l.z, l.yaw);
      detail.cyl(0, 0, 0, 0.14, 0.1, 6, 5, 0x777777);
      detail.box(0, 6, -0.6, 0.15, 0.12, 1.4, 0x777777);
      detail.box(0, 5.8, -1.2, 0.45, 0.22, 0.7, 0xfff6cc, TILE.lamp);
    }
    for (const g of [main, detail]) if (!g.empty) group.add(g.mesh());
    if (!roads.empty) group.add(roads.mesh(false));
    this.group.add(group);
    this.chunks.set(k, group);
  }

  /** Carrega/descarrega blocos ao redor do ponto. */
  update(x: number, z: number, radius: number, max = 2) {
    const ci = Math.floor(x / CH), cj = Math.floor(z / CH), n = Math.ceil(radius / CH);
    const want = new Set<number>();
    this.queue = [];
    for (let i = ci - n; i <= ci + n; i++)
      for (let j = cj - n; j <= cj + n; j++) {
        if (Math.hypot((i + 0.5) * CH - x, (j + 0.5) * CH - z) > radius + CH * 0.7) continue;
        want.add(key(i, j));
        if (!this.chunks.has(key(i, j))) this.queue.push([i, j]);
      }
    this.queue.sort((a, b) => Math.hypot(a[0] - ci, a[1] - cj) - Math.hypot(b[0] - ci, b[1] - cj));
    for (const [i, j] of this.queue.slice(0, max)) this.makeChunk(i, j);
    for (const [k, g] of this.chunks)
      if (!want.has(k)) {
        g.traverse((o) => (o as THREE.Mesh).geometry?.dispose());
        this.group.remove(g);
        this.chunks.delete(k);
      }
  }

  /** Empurra um círculo para fora das construções. Retorna o vetor de correção. */
  collide(p: { x: number; z: number }, r: number) {
    let hx = 0, hz = 0;
    for (const b of this.boxes.get(key(Math.floor(p.x / 24), Math.floor(p.z / 24))) || []) {
      const dx = p.x - b.x, dz = p.z - b.z;
      let lx = dx * b.c - dz * b.s, lz = dx * b.s + dz * b.c;
      if (Math.abs(lx) >= b.hw + r || Math.abs(lz) >= b.hd + r) continue;
      const ox = b.hw + r - Math.abs(lx), oz = b.hd + r - Math.abs(lz);
      let px = 0, pz = 0;
      if (ox < oz) px = lx < 0 ? -ox : ox;
      else pz = lz < 0 ? -oz : oz;
      const wx = px * b.c + pz * b.s, wz = -px * b.s + pz * b.c;
      p.x += wx;
      p.z += wz;
      hx += wx;
      hz += wz;
    }
    return hx || hz ? { x: hx, z: hz } : null;
  }
  blocked(x: number, z: number) {
    return !!this.collide({ x, z }, 0.2);
  }
  /** Está sobre uma via (asfalto/ponte)? */
  onRoad(x: number, z: number) {
    const ci = Math.floor(x / CH), cj = Math.floor(z / CH);
    for (let i = ci - 1; i <= ci + 1; i++)
      for (let j = cj - 1; j <= cj + 1; j++)
        for (const { r, i: s } of this.roadSegs.get(key(i, j)) || []) if (segDist(x, z, r.pts[s - 1], r.pts[s]) < r.w / 2 + 2) return r;
    return null;
  }
  /** Água sem ponte. */
  inWater(x: number, z: number) {
    return riverDist(x, z) < -1 && !this.onRoad(x, z);
  }
}
