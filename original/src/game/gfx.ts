import * as THREE from "three";

// Atlas único 8x8 (128px): um só material para cidade, veículos e personagens.
const N = 8;
const T = 128;

export const SIGNS = [
  "MERCADINHO", "FARMÁCIA", "OFICINA", "LANCHONETE", "PANELADA", "CAJUÍNA", "MODAS", "CONSTRUÇÃO",
  "AÇOUGUE", "ARMARINHO", "MOTOPEÇAS", "PADARIA", "SORVETERIA", "CELULARES", "ARTESANATO", "ACADEMIA",
  "BAR E ESPETO", "FRUTARIA", "ÓTICA", "PIZZARIA",
];
const SIGN_BG = ["#c62828", "#1565c0", "#ef6c00", "#2e7d32", "#6a1b9a", "#f9a825", "#ad1457", "#00695c"];

export const TILE = {
  white: 0, house: 1, apt: 2, colonial: 3, roof: 4, wall: 5, glass: 6, lamp: 7, house2: 8, market: 9, gate: 10, brick: 11,
  sign: 16, // 16..35
};

function makeCanvas(draw: (g: CanvasRenderingContext2D, tile: (i: number, f: () => void) => void) => void) {
  const c = document.createElement("canvas");
  c.width = c.height = N * T;
  const g = c.getContext("2d")!;
  const tile = (i: number, f: () => void) => {
    g.save();
    g.translate((i % N) * T, Math.floor(i / N) * T);
    g.beginPath();
    g.rect(0, 0, T, T);
    g.clip();
    f();
    g.restore();
  };
  draw(g, tile);
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.SRGBColorSpace;
  t.anisotropy = 4;
  return t;
}

function atlas(night: boolean) {
  return makeCanvas((g, tile) => {
    const R = (x: number, y: number, w: number, h: number, c: string) => {
      g.fillStyle = c;
      g.fillRect(x, y, w, h);
    };
    R(0, 0, N * T, N * T, night ? "#000" : "#fff");
    const win = (x: number, y: number, w: number, h: number, lit: boolean) => {
      if (night) {
        if (lit) R(x, y, w, h, "#ffd98a");
        return;
      }
      R(x - 3, y - 3, w + 6, h + 6, "#e8e4da");
      R(x, y, w, h, "#3d5a73");
      R(x, y, w / 2 - 1, h, "#557a96");
      R(x + w / 2 - 1, y, 2, h, "#e8e4da");
    };
    const grime = () => {
      if (night) return;
      for (let i = 0; i < 220; i++) R((i * 53) % T, (i * 97) % T, 2, 2, "rgba(0,0,0,0.07)");
      R(0, T - 10, T, 10, "rgba(120,60,30,0.25)");
    };
    tile(TILE.house, () => {
      grime();
      win(14, 46, 40, 40, true);
      if (!night) {
        R(76, 40, 34, 88, "#6d4c41");
        R(80, 46, 26, 30, "#8d6e63");
        for (let x = 14; x < 56; x += 8) R(x, 43, 2, 46, "#333");
      }
    });
    tile(TILE.house2, () => {
      grime();
      win(12, 40, 30, 46, false);
      win(86, 40, 30, 46, true);
      if (!night) {
        R(50, 36, 28, 92, "#37474f");
        for (let y = 44; y < 128; y += 10) R(50, y, 28, 2, "#546e7a");
      }
    });
    tile(TILE.apt, () => {
      if (!night) R(0, 0, T, 12, "#bbb");
      for (let i = 0; i < 3; i++) {
        win(10 + i * 40, 36, 28, 46, i !== 1);
        if (!night) R(6 + i * 40, 90, 36, 6, "#999");
      }
    });
    tile(TILE.colonial, () => {
      grime();
      for (let i = 0; i < 3; i++) {
        const x = 14 + i * 38;
        if (night) {
          if (i === 1) R(x, 38, 24, 70, "#ffc766");
          continue;
        }
        g.fillStyle = "#f5f1e6";
        g.beginPath();
        g.arc(x + 12, 40, 17, Math.PI, 0);
        g.fill();
        R(x - 5, 40, 34, 74, "#f5f1e6");
        g.fillStyle = "#39585e";
        g.beginPath();
        g.arc(x + 12, 40, 12, Math.PI, 0);
        g.fill();
        R(x, 40, 24, 70, "#39585e");
        R(x + 11, 40, 2, 70, "#f5f1e6");
      }
      if (!night) R(0, 6, T, 8, "#f5f1e6");
    });
    tile(TILE.roof, () => {
      if (night) return;
      for (let y = 0; y < T; y += 16) {
        R(0, y, T, 3, "rgba(0,0,0,0.28)");
        for (let x = 0; x < T; x += 12) R(x, y + 3, 4, 13, "rgba(0,0,0,0.12)");
      }
    });
    tile(TILE.wall, () => {
      grime();
      if (!night) {
        R(0, 0, T, 9, "#b9b2a6");
        R(44, 40, 40, 88, "#455a64");
        for (let x = 48; x < 84; x += 8) R(x, 40, 2, 88, "#263238");
      }
    });
    tile(TILE.glass, () => {
      for (let x = 0; x < 4; x++)
        for (let y = 0; y < 4; y++) {
          if (night) {
            if ((x * 7 + y * 3) % 5 < 2) R(x * 32 + 2, y * 32 + 2, 28, 28, "#cfe6ff");
          } else R(x * 32 + 2, y * 32 + 2, 28, 28, (x + y) % 2 ? "#6f9fc4" : "#84b2d3");
        }
    });
    tile(TILE.lamp, () => R(0, 0, T, T, night ? "#ffe9b0" : "#eeeeee"));
    tile(TILE.market, () => {
      if (night) return;
      for (let x = 0; x < T; x += 32) {
        R(x, 0, 16, 34, "#c62828");
        R(x + 16, 0, 16, 34, "#eee");
      }
      R(8, 48, 112, 80, "#3e2723");
      const fruit = ["#fdd835", "#e53935", "#43a047", "#fb8c00"];
      for (let i = 0; i < 40; i++) R(14 + (i % 10) * 10, 90 + Math.floor(i / 10) * 9, 8, 8, fruit[(i + Math.floor(i / 10)) % 4]);
    });
    tile(TILE.gate, () => {
      if (night) return;
      for (let x = 6; x < T; x += 14) R(x, 0, 4, T, "#37474f");
      R(0, 24, T, 5, "#263238");
    });
    tile(TILE.brick, () => {
      if (night) {
        R(20, 50, 34, 40, "#ffd98a");
        return;
      }
      R(0, 0, T, T, "#d9a58a");
      for (let y = 0; y < T; y += 12) R(0, y, T, 2, "#f1d9cc");
      win(20, 50, 34, 40, true);
      win(76, 50, 34, 40, false);
    });
    SIGNS.forEach((s, i) =>
      tile(TILE.sign + i, () => {
        if (!night) {
          grime();
          R(0, 6, T, 36, SIGN_BG[i % SIGN_BG.length]);
          R(10, 52, 108, 76, "#2b2b2b");
          for (let y = 56; y < 80; y += 6) R(10, y, 108, 2, "#666");
          for (let k = 0; k < 18; k++) R(16 + (k % 6) * 17, 88 + Math.floor(k / 6) * 13, 13, 10, SIGN_BG[(k + i) % 8]);
        } else {
          R(10, 80, 108, 48, "#8a6a30");
          R(0, 6, T, 36, "#444");
        }
        g.fillStyle = night ? "#fff2c4" : "#fff";
        g.font = "bold 22px Arial";
        g.textAlign = "center";
        g.textBaseline = "middle";
        g.fillText(s, T / 2, 25, T - 6);
      }),
    );
  });
}

let mat: THREE.MeshLambertMaterial | null = null;
export function cityMaterial() {
  if (!mat)
    mat = new THREE.MeshLambertMaterial({
      map: atlas(false),
      emissiveMap: atlas(true),
      emissive: new THREE.Color(1, 1, 1),
      emissiveIntensity: 0,
      vertexColors: true,
    });
  return mat;
}

export function textSprite(text: string, color = "#fff", bg = "rgba(0,0,0,.65)", scale = 1) {
  const c = document.createElement("canvas");
  c.width = 512;
  c.height = 80;
  const g = c.getContext("2d")!;
  g.font = "bold 38px Arial";
  const w = Math.min(500, g.measureText(text).width + 28);
  g.fillStyle = bg;
  g.fillRect(256 - w / 2, 10, w, 60);
  g.fillStyle = color;
  g.textAlign = "center";
  g.textBaseline = "middle";
  g.fillText(text, 256, 42, 480);
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.SRGBColorSpace;
  const s = new THREE.Sprite(new THREE.SpriteMaterial({ map: t, depthWrite: false }));
  s.scale.set(12.8 * scale, 2 * scale, 1);
  return s;
}

const tmpColor = new THREE.Color();
type P3 = [number, number, number];

/** Construtor de geometria mesclada (posição, normal, uv, cor). */
export class GB {
  pos: number[] = [];
  nor: number[] = [];
  uv: number[] = [];
  col: number[] = [];
  ox = 0;
  oy = 0;
  oz = 0;
  private cos = 1;
  private sin = 0;

  /** Define origem e rotação (yaw) para as próximas primitivas. */
  at(x: number, y: number, z: number, yaw = 0) {
    this.ox = x;
    this.oy = y;
    this.oz = z;
    this.cos = Math.cos(yaw);
    this.sin = Math.sin(yaw);
    return this;
  }
  private w(p: P3): P3 {
    return [this.ox + p[0] * this.cos + p[2] * this.sin, this.oy + p[1], this.oz - p[0] * this.sin + p[2] * this.cos];
  }
  private vert(p: P3, n: P3, u: number, v: number) {
    this.pos.push(...p);
    this.nor.push(...n);
    this.uv.push(u, v);
    this.col.push(tmpColor.r, tmpColor.g, tmpColor.b);
  }
  tri(a: P3, b: P3, c: P3, color: number, tileIdx = 0) {
    const A = this.w(a), B = this.w(b), C = this.w(c);
    const ux = B[0] - A[0], uy = B[1] - A[1], uz = B[2] - A[2];
    const vx = C[0] - A[0], vy = C[1] - A[1], vz = C[2] - A[2];
    let nx = uy * vz - uz * vy, ny = uz * vx - ux * vz, nz = ux * vy - uy * vx;
    const l = Math.hypot(nx, ny, nz) || 1;
    nx /= l; ny /= l; nz /= l;
    tmpColor.setHex(color);
    const u = ((tileIdx % N) + 0.5) / N, v = 1 - (Math.floor(tileIdx / N) + 0.5) / N;
    this.vert(A, [nx, ny, nz], u, v);
    this.vert(B, [nx, ny, nz], u, v);
    this.vert(C, [nx, ny, nz], u, v);
  }
  /** a,b,c,d em sentido anti-horário visto de fora: inf-esq, inf-dir, sup-dir, sup-esq. */
  quad(a: P3, b: P3, c: P3, d: P3, color: number, tileIdx = 0) {
    const A = this.w(a), B = this.w(b), C = this.w(c), D = this.w(d);
    const ux = B[0] - A[0], uy = B[1] - A[1], uz = B[2] - A[2];
    const vx = D[0] - A[0], vy = D[1] - A[1], vz = D[2] - A[2];
    let nx = uy * vz - uz * vy, ny = uz * vx - ux * vz, nz = ux * vy - uy * vx;
    const l = Math.hypot(nx, ny, nz) || 1;
    const n: P3 = [nx / l, ny / l, nz / l];
    tmpColor.setHex(color);
    const e = 1.5 / (N * T);
    const u0 = (tileIdx % N) / N + e, u1 = (tileIdx % N + 1) / N - e;
    const v1 = 1 - Math.floor(tileIdx / N) / N - e, v0 = 1 - (Math.floor(tileIdx / N) + 1) / N + e;
    this.vert(A, n, u0, v0);
    this.vert(B, n, u1, v0);
    this.vert(C, n, u1, v1);
    this.vert(A, n, u0, v0);
    this.vert(C, n, u1, v1);
    this.vert(D, n, u0, v1);
  }
  /** Caixa com base em y. Laterais podem repetir um ladrilho (bay x floor). */
  box(x: number, y: number, z: number, w: number, h: number, d: number, color: number, side = 0, bay = 0, floor = 0, top = true) {
    const x0 = x - w / 2, x1 = x + w / 2, z0 = z - d / 2, z1 = z + d / 2;
    const face = (ax: number, az: number, bx: number, bz: number) => {
      const len = Math.hypot(bx - ax, bz - az);
      const nx = bay ? Math.max(1, Math.round(len / bay)) : 1;
      const ny = floor ? Math.max(1, Math.round(h / floor)) : 1;
      for (let i = 0; i < nx; i++)
        for (let j = 0; j < ny; j++) {
          const p = (k: number, m: number): P3 => [ax + ((bx - ax) * k) / nx, y + (h * m) / ny, az + ((bz - az) * k) / nx];
          this.quad(p(i, j), p(i + 1, j), p(i + 1, j + 1), p(i, j + 1), color, side);
        }
    };
    face(x0, z1, x1, z1);
    face(x1, z1, x1, z0);
    face(x1, z0, x0, z0);
    face(x0, z0, x0, z1);
    if (top) this.quad([x0, y + h, z1], [x1, y + h, z1], [x1, y + h, z0], [x0, y + h, z0], color);
  }
  /** Telhado colonial de quatro águas. */
  hip(x: number, y: number, z: number, w: number, d: number, h: number, color: number) {
    const x0 = x - w / 2, x1 = x + w / 2, z0 = z - d / 2, z1 = z + d / 2;
    const r = Math.max(0, (w - d) / 2);
    const a: P3 = [x - r, y + h, z], b: P3 = [x + r, y + h, z];
    this.quad([x0, y, z1], [x1, y, z1], b, a, color, TILE.roof);
    this.quad([x1, y, z0], [x0, y, z0], a, b, color, TILE.roof);
    this.tri([x1, y, z1], [x1, y, z0], b, color, TILE.roof);
    this.tri([x0, y, z0], [x0, y, z1], a, color, TILE.roof);
  }
  /** Prisma/cilindro/cone vertical. */
  cyl(x: number, y: number, z: number, r0: number, r1: number, h: number, seg: number, color: number, tileIdx = 0, cap = true) {
    for (let i = 0; i < seg; i++) {
      const a = (i / seg) * Math.PI * 2, b = ((i + 1) / seg) * Math.PI * 2;
      const p = (t: number, r: number, yy: number): P3 => [x + Math.sin(t) * r, yy, z + Math.cos(t) * r];
      this.quad(p(a, r0, y), p(b, r0, y), p(b, r1, y + h), p(a, r1, y + h), color, tileIdx);
      if (cap && r1 > 0.01) this.tri(p(a, r1, y + h), p(b, r1, y + h), [x, y + h, z], color);
    }
  }
  /** Barra entre dois pontos (cabos, treliças). */
  beam(a: P3, b: P3, t: number, color: number) {
    const dx = b[0] - a[0], dz = b[2] - a[2];
    const l = Math.hypot(dx, dz);
    const sx = l > 0.01 ? (-dz / l) * t : t, sz = l > 0.01 ? (dx / l) * t : 0;
    const q = (p: P3, i: number, j: number): P3 => [p[0] + sx * i, p[1] + t * j, p[2] + sz * i];
    const ring: [number, number][] = [[1, 0], [0, 1], [-1, 0], [0, -1]];
    for (let k = 0; k < 4; k++) {
      const [i0, j0] = ring[k], [i1, j1] = ring[(k + 1) % 4];
      this.quad(q(a, i0, j0), q(a, i1, j1), q(b, i1, j1), q(b, i0, j0), color);
      this.quad(q(a, i1, j1), q(a, i0, j0), q(b, i0, j0), q(b, i1, j1), color);
    }
  }
  get empty() {
    return this.pos.length === 0;
  }
  geometry() {
    const g = new THREE.BufferGeometry();
    g.setAttribute("position", new THREE.Float32BufferAttribute(this.pos, 3));
    g.setAttribute("normal", new THREE.Float32BufferAttribute(this.nor, 3));
    g.setAttribute("uv", new THREE.Float32BufferAttribute(this.uv, 2));
    g.setAttribute("color", new THREE.Float32BufferAttribute(this.col, 3));
    g.computeBoundingSphere();
    return g;
  }
  mesh(shadow = true) {
    const m = new THREE.Mesh(this.geometry(), cityMaterial());
    m.castShadow = shadow;
    m.receiveShadow = true;
    return m;
  }
}
