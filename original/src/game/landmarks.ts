import * as THREE from "three";
import { GB, TILE, SIGNS, textSprite } from "./gfx";
import { geo, poi, type V2 } from "./geo";
import { ROADS, rng, segDist, type World } from "./world";

type P3 = [number, number, number];

/** Trechos de uma ponte real do OSM, pela via e pela caixa geográfica. */
function bridgeLine(name: RegExp, lat: number, lon: number, radius: number) {
  const c = geo(lat, lon);
  const segs: [V2, V2, number][] = [];
  for (const r of ROADS)
    if (name.test(r.name))
      for (let i = 1; i < r.pts.length; i++) if (segDist(c.x, c.z, r.pts[i - 1], r.pts[i]) < radius) segs.push([r.pts[i - 1], r.pts[i], r.w]);
  return segs;
}

export function buildLandmarks(world: World) {
  const g = new GB();
  const R = rng(7);

  const label = (text: string, x: number, y: number, z: number) => {
    const s = textSprite(text);
    s.position.set(x, y, z);
    world.group.add(s);
    world.labels.push(s);
  };
  /** Posiciona no ponto real (ou no espaço livre mais próximo) e reserva o terreno. */
  const place = (id: string, w: number, d: number, h: number, solid = true) => {
    const p = poi(id);
    const s = world.findSpot(p, w, d);
    world.reserve(s.x, s.z, w + 2, d + 2);
    p.x = s.x;
    p.z = s.z + d / 2 + 3; // ponto de visita: em frente
    g.at(s.x, 0, s.z);
    label(p.name, s.x, h + 3, s.z);
    return { ...s, block: (dx = 0, dz = 0, bw = w, bd = d) => solid && world.addBox(s.x + dx, s.z + dz, bw, bd) };
  };

  // ───────── Ponte Estaiada João Isidoro França ─────────
  {
    const m = geo(-5.06985, -42.80222);
    const segs = bridgeLine(/Estaiada|Isidoro/, -5.0701, -42.803, 80);
    let deck: V2 = geo(-5.0701, -42.80295), best = 1e9;
    for (const [a, b] of segs) {
      const mid = { x: (a.x + b.x) / 2, z: (a.z + b.z) / 2 };
      const d = Math.hypot(mid.x - m.x, mid.z - m.z);
      if (d < best) (best = d), (deck = mid);
    }
    // mastro ao lado do tabuleiro, como no projeto real
    let nx = m.x - deck.x, nz = m.z - deck.z;
    const nl = Math.hypot(nx, nz) || 1;
    nx /= nl;
    nz /= nl;
    // ponto livre de pistas mais próximo da posição real do mirante
    const segsAll = ROADS.flatMap((r) => r.pts.slice(1).map((p, i) => ({ a: r.pts[i], b: p, half: r.w / 2 }))).filter((s) => Math.hypot(s.a.x - m.x, s.a.z - m.z) < 140);
    const clear = (x: number, z: number) => Math.min(...segsAll.map((s) => segDist(x, z, s.a, s.b) - s.half));
    let px = m.x, pz = m.z;
    search: for (let r = 0; r <= 45; r += 1)
      for (let a = 0; a < 48; a++) {
        const x = m.x + Math.cos((a / 48) * 6.283) * r, z = m.z + Math.sin((a / 48) * 6.283) * r;
        if (clear(x, z) >= 6) {
          (px = x), (pz = z);
          break search;
        }
      }
    const dl = Math.hypot(px - deck.x, pz - deck.z) || 1;
    nx = (px - deck.x) / dl;
    nz = (pz - deck.z) / dl;
    world.reserve(px, pz, 70, 70);
    world.addBox(px, pz, 7, 7);
    g.at(0, 0, 0);
    g.cyl(px, -6, pz, 6.5, 5.5, 8, 8, 0xb9b4aa);
    g.cyl(px, 2, pz, 4.2, 2.3, 68, 8, 0xd8d4ca);
    // mirante circular envidraçado
    g.cyl(px, 68, pz, 2.5, 8, 2.5, 20, 0xc8c4bb);
    g.cyl(px, 70.5, pz, 8, 8.6, 1, 20, 0xeeeeee);
    g.cyl(px, 71.5, pz, 7.6, 7.6, 4, 20, 0x8fd0e8, TILE.glass, false);
    g.cyl(px, 75.5, pz, 8.8, 8, 1, 20, 0xeeeeee);
    g.cyl(px, 76.5, pz, 6, 1.5, 2, 20, 0x8aa0ac);
    g.cyl(px, 78, pz, 0.25, 0.1, 7, 5, 0x999999);
    // tabuleiro: direção principal para os cabos
    let ux = -nz, uz = nx;
    const seg = segs[0];
    if (seg) {
      const l = Math.hypot(seg[1].x - seg[0].x, seg[1].z - seg[0].z) || 1;
      ux = (seg[1].x - seg[0].x) / l;
      uz = (seg[1].z - seg[0].z) / l;
    }
    for (const dir of [-1, 1])
      for (let i = 1; i <= 11; i++) {
        const along = dir * (8 + i * 6.2);
        let tx = deck.x + ux * along, tz = deck.z + uz * along, bd = 1e9;
        // prende o cabo no traçado real da ponte
        for (const [a, b] of segs) {
          const dx = b.x - a.x, dz = b.z - a.z;
          const t = Math.max(0, Math.min(1, ((tx - a.x) * dx + (tz - a.z) * dz) / (dx * dx + dz * dz || 1)));
          const d = Math.hypot(a.x + dx * t - tx, a.z + dz * t - tz);
          if (d < bd) (bd = d), (tx = a.x + dx * t), (tz = a.z + dz * t);
        }
        g.beam([px, 38 + i * 2.6, pz], [tx + nx * 4.6, 0.3, tz + nz * 4.6], 0.13, 0xf4f4f4);
      }
    for (let i = 0; i < 12; i++) {
      const a = (i / 12) * Math.PI * 2;
      g.box(px + Math.cos(a) * 8.7, 70.6, pz + Math.sin(a) * 8.7, 0.6, 0.6, 0.6, 0xffffff, TILE.lamp);
    }
    const p = poi("estaiada");
    p.x = deck.x;
    p.z = deck.z;
    const mi = poi("mirante");
    mi.x = px + nx * 7;
    mi.z = pz + nz * 7;
    for (let i = 0; i < 28; i++) {
      const a = (i / 28) * Math.PI * 2, b = ((i + 1) / 28) * Math.PI * 2;
      const at = (t: number, y: number): P3 => [px + Math.cos(t) * 8, y, pz + Math.sin(t) * 8];
      g.beam(at(a, 77.6), at(b, 77.6), 0.08, 0xffffff);
      g.beam(at(a, 76.5), at(a, 77.6), 0.06, 0xffffff);
    }
    label("Ponte Estaiada João Isidoro França", px, 90, pz);
  }

  // ───────── Ponte Metálica João Luís Ferreira (treliça) ─────────
  {
    const segs = bridgeLine(/João Luís Ferreira/, -5.0868, -42.8247, 75);
    g.at(0, 0, 0);
    let s = 0;
    for (const [a, b, w] of segs) {
      const len = Math.hypot(b.x - a.x, b.z - a.z);
      const nx = -(b.z - a.z) / len, nz = (b.x - a.x) / len;
      const n = Math.max(1, Math.round(len / 7));
      for (let i = 0; i < n; i++) {
        // corcovas sobre os pilares
        const hAt = (v: number) => 6 + 7 * Math.pow(Math.abs(Math.cos((v / 56) * Math.PI)), 3);
        const at = (t: number, side: number, y: number): P3 => [
          a.x + ((b.x - a.x) * t) / n + nx * side * (w / 2 + 2.3), y, a.z + ((b.z - a.z) * t) / n + nz * side * (w / 2 + 2.3),
        ];
        const h0 = hAt(s), h1 = hAt(s + len / n);
        for (const side of [-1, 1]) {
          const c = 0xc9c4bc;
          g.beam(at(i, side, h0), at(i + 1, side, h1), 0.28, c);
          g.beam(at(i, side, 0), at(i, side, h0), 0.2, c);
          g.beam(at(i, side, 0), at(i + 1, side, h1), 0.16, c);
          g.beam(at(i, side, 0), at(i + 1, side, 0), 0.3, c);
        }
        g.beam(at(i, -1, h0), at(i, 1, h0), 0.16, 0xc9c4bc);
        s += len / n;
      }
    }
    label("Ponte Metálica João Luís Ferreira", poi("metalica").x, 18, poi("metalica").z);
  }

  // ───────── Igreja São Benedito ─────────
  {
    const s = place("benedito", 22, 34, 26);
    const cream = 0xf0dfb8, white = 0xfaf6ec;
    for (let i = 0; i < 4; i++) g.box(0, i * 0.35, 4 - i * 0.6, 21 - i, 0.36, 26 - i, 0xeae6dc);
    g.box(0, 1.4, -5, 12, 11, 20, cream);
    g.hip(0, 12.4, -5, 12.5, 20.5, 4, 0xb3502e);
    g.box(0, 1.4, 6.5, 13, 13, 3, cream);
    g.tri([-4, 14.4, 8.05], [4, 14.4, 8.05], [0, 19, 8.05], white);
    g.box(0, 14.4, 7.5, 5, 3, 0.8, cream);
    g.box(0, 19, 7.8, 0.25, 2.4, 0.25, white);
    g.box(0, 20.4, 7.8, 1.3, 0.25, 0.25, white);
    for (const x of [-5.4, 5.4]) {
      g.box(x, 1.4, 6.6, 4.2, 17, 4, cream);
      g.box(x, 18.4, 6.6, 4.6, 0.5, 4.4, white);
      g.box(x, 14.6, 8.65, 1.2, 2.6, 0.1, 0x3a2e24);
      g.cyl(x, 18.9, 6.6, 2.4, 0, 6.5, 8, white);
      g.box(x, 25.4, 6.6, 0.2, 1.6, 0.2, white);
      g.box(x, 26.2, 6.6, 0.9, 0.2, 0.2, white);
    }
    for (const x of [-6.3, -3.2, 3.2, 6.3]) g.box(x, 1.4, 8.1, 0.6, 9, 0.4, white);
    g.box(0, 10.4, 8.1, 13.4, 0.6, 0.5, white);
    g.box(0, 1.4, 8.1, 3, 5, 0.2, 0x2e5d46);
    g.cyl(0, 11.6, 7.7, 0.01, 1.1, 0.01, 12, 0x34495e);
    g.box(9, 0, 14, 0.3, 7, 0.3, white);
    g.box(9, 5.2, 14, 2.6, 0.3, 0.3, white);
    s.block(0, -2, 15, 22);
  }

  // ───────── Palácio de Karnak ─────────
  {
    const s = place("karnak", 40, 24, 13);
    const w = 0xf6f5f0;
    g.box(0, 0, -5, 36, 9, 12, w);
    g.box(0, 9, -5, 37, 0.8, 13, 0xe0ded6);
    for (const x of [-14, -10, 10, 14]) g.box(x, 1.8, 1.1, 2.2, 4.4, 0.15, 0x3d4a57);
    for (let i = 0; i < 3; i++) g.box(0, i * 0.3, 3.5 - i * 0.4, 17 - i, 0.3, 8 - i, 0xe7e4dc);
    for (const x of [-6.5, -2.4, 2.4, 6.5]) {
      g.cyl(x, 0.9, 5.4, 0.62, 0.52, 7.4, 10, w);
      g.box(x, 8.3, 5.4, 1.5, 0.45, 1.4, w);
    }
    g.box(0, 8.75, 2.5, 15.5, 1.4, 7.4, w);
    g.tri([-7.8, 10.15, 6.2], [7.8, 10.15, 6.2], [0, 13, 6.2], w);
    g.quad([-7.8, 10.15, 6.2], [0, 13, 6.2], [0, 13, -1], [-7.8, 10.15, -1], 0xdedcd4);
    g.quad([0, 13, 6.2], [7.8, 10.15, 6.2], [7.8, 10.15, -1], [0, 13, -1], 0xdedcd4);
    for (const x of [-18, -14, 14, 18]) world.addTree(s.x + x, s.z + 10, true, 1.1);
    s.block(0, -4, 36, 14);
  }

  // ───────── Theatro 4 de Setembro ─────────
  {
    const s = place("theatro", 24, 24, 14);
    const y = 0xeed9a2, w = 0xfdf8ea;
    g.box(0, 0, 0, 22, 10, 20, y);
    g.hip(0, 10, -1, 22, 20, 3, 0xa84b2c);
    for (let f = 0; f < 2; f++)
      for (const x of [-8, -4, 0, 4, 8]) {
        g.box(x, 0.3 + f * 5, 10.05, 2.3, 3.2, 0.1, w);
        g.box(x, 0.3 + f * 5, 10.12, 1.7, 3, 0.1, 0x6f7d77);
        g.tri([x - 1.15, 3.5 + f * 5, 10.18], [x + 1.15, 3.5 + f * 5, 10.18], [x, 4.8 + f * 5, 10.18], w);
        g.tri([x - 0.8, 3.3 + f * 5, 10.22], [x + 0.8, 3.3 + f * 5, 10.22], [x, 4.3 + f * 5, 10.22], 0x6f7d77);
      }
    for (const x of [-10.8, -6, 6, 10.8]) g.box(x, 0, 10.1, 0.7, 10, 0.4, w);
    g.box(0, 9.8, 10.2, 23, 0.5, 0.6, w);
    g.tri([-11, 10.3, 10.2], [11, 10.3, 10.2], [0, 14.5, 10.2], y);
    g.beam([-11, 10.4, 10.3], [0, 14.6, 10.3], 0.25, w);
    g.beam([0, 14.6, 10.3], [11, 10.4, 10.3], 0.25, w);
    g.cyl(0, 14.5, 10.2, 0.4, 0, 1.2, 6, w);
    label("THEATRO 4 DE SETEMBRO", s.x, 11.6, s.z + 11);
    s.block(0, 0, 22, 20);
  }

  const park = (id: string, w: number, d: number, kind: "praca" | "parque" | "mata" | "lagoa") => {
    const s = place(id, w, d, 9, false);
    const hw = w / 2, hd = d / 2;
    g.box(0, -0.2, 0, w, 0.27, d, kind === "praca" ? 0xc7b9a0 : 0x5f9440);
    g.box(0, -0.1, 0, w, 0.2, 3.5, 0xcfc6b4);
    g.box(0, -0.1, 0, 3.5, 0.21, d, 0xcfc6b4);
    if (kind === "lagoa") g.cyl(-w / 4, 0, -d / 4, Math.min(w, d) / 5, Math.min(w, d) / 5, 0.12, 18, 0x3f6f78);
    const trees = kind === "mata" ? 110 : kind === "praca" ? 14 : 45;
    for (let i = 0; i < trees; i++) {
      const x = (R() - 0.5) * w, z = (R() - 0.5) * d;
      if (Math.abs(x) > 4 && Math.abs(z) > 4) world.addTree(s.x + x, s.z + z, R() < 0.3, 0.8 + R() * 0.6);
    }
    for (const x of [-hw / 3, hw / 3])
      for (const z of [-3, 3]) {
        g.box(x, 0.4, z, 2.4, 0.15, 0.7, 0x8d5a2b);
        g.box(x, 0.8, z + (z > 0 ? 0.3 : -0.3), 2.4, 0.5, 0.1, 0x8d5a2b);
      }
    if (kind === "parque")
      for (const [x, z] of [[-hw, -hd], [hw, -hd], [hw, hd], [-hw, hd]]) g.box(x, 0, z, 1, 3, 1, 0xd9b38c);
    p_(s, id);
    return s;
  };
  // o ponto de visita de parques fica no centro
  function p_(s: V2, id: string) {
    const p = poi(id);
    p.x = s.x;
    p.z = s.z;
  }

  {
    const s = park("pedro2", 30, 24, "praca");
    g.at(s.x, 0, s.z);
    g.cyl(0, 0, 0, 4, 4, 0.8, 16, 0xd8d2c4);
    g.cyl(0, 0.8, 0, 0.7, 0.5, 2.4, 8, 0xd8d2c4);
    g.cyl(0, 2.6, 0, 1.8, 2, 0.3, 12, 0x6fc3d8);
  }
  {
    const s = park("potycabana", 66, 46, "parque");
    g.at(s.x, 0, s.z);
    g.box(16, 0, -11, 22, 0.2, 14, 0xd98c5f); // quadra
    for (const x of [6, 26]) g.box(x, 0, -11, 0.2, 3, 4, 0xffffff);
    g.box(-18, 0, 12, 18, 0.15, 14, 0x777777); // pista de skate
    g.cyl(-22, 0.1, 12, 3, 1.5, 1, 12, 0x9e9e9e);
    label("POTYCABANA", s.x, 5, s.z + 20);
  }
  park("cidadania", 40, 34, "parque");
  park("lagoas", 56, 60, "lagoa");
  park("zoo", 80, 70, "mata");

  // ───────── Encontro dos Rios + Cabeça de Cuia ─────────
  {
    const s = park("encontro", 30, 30, "parque");
    g.at(s.x, 0, s.z);
    // deque e mirante de madeira
    g.box(0, 0, 0, 12, 0.6, 12, 0x8d6e4a);
    for (const [x, z] of [[-5, -5], [5, -5], [5, 5], [-5, 5]]) g.box(x, 0.6, z, 0.4, 4, 0.4, 0x6d4c33);
    g.hip(0, 4.6, 0, 12.5, 12.5, 3, 0xc9a44c);
    // estátua do Cabeça de Cuia
    g.cyl(9, 0, 8, 2.2, 1.8, 1.4, 8, 0x8a8378);
    g.cyl(9, 1.4, 8, 0.9, 0.6, 2.4, 8, 0x8a5a3a);
    g.cyl(9, 3.8, 8, 1.1, 2.3, 1.6, 12, 0xa4683f);
    g.cyl(9, 5.4, 8, 2.3, 1.2, 1.7, 12, 0xa4683f);
    g.box(8.2, 5, 10.2, 0.6, 0.4, 0.2, 0x111111);
    g.box(9.8, 5, 10.2, 0.6, 0.4, 0.2, 0x111111);
    g.beam([7, 1.6, 8], [11, 4.6, 8], 0.2, 0x8a5a3a);
    label("Lenda do Cabeça de Cuia", s.x + 9, 9, s.z + 8);
    label("Encontro dos Rios Poti e Parnaíba", s.x, 13, s.z);
  }

  // ───────── Polo Cerâmico do Poty Velho ─────────
  {
    const s = place("poty", 34, 18, 8);
    for (let k = 0; k < 4; k++) {
      const x = -12.6 + k * 8.4;
      g.box(x, 0, -3, 7.6, 3.6, 8, [0xffab91, 0xffe082, 0x80cbc4, 0xf48fb1][k]);
      g.hip(x, 3.6, -3, 8.2, 9, 1.8, 0xb34a2a);
      g.quad([x - 3.8, 0, 1.05], [x + 3.8, 0, 1.05], [x + 3.8, 3.5, 1.05], [x - 3.8, 3.5, 1.05], 0xffffff, TILE.sign + 14);
      for (let i = 0; i < 6; i++) {
        const px = x - 3 + i * 1.2, pz = 3 + R() * 4, r = 0.35 + R() * 0.45;
        g.cyl(px, 0, pz, r * 0.5, r, r, 9, 0xb5562f);
        g.cyl(px, r, pz, r, r * 0.35, r * 1.2, 9, 0xc9673a);
      }
    }
    s.block(0, -3, 34, 8);
  }

  // ───────── Mercado Central e Troca-Troca ─────────
  {
    const s = place("mercado", 36, 22, 10);
    g.box(0, 0, -2, 34, 6, 16, 0xe8c27a);
    g.hip(0, 6, -2, 35, 17, 3.5, 0xa84b2c);
    for (let i = 0; i < 7; i++) {
      const x = -14.4 + i * 4.8;
      g.quad([x - 2.4, 0, 6.05], [x + 2.4, 0, 6.05], [x + 2.4, 4, 6.05], [x - 2.4, 4, 6.05], 0xffffff, TILE.market);
    }
    label("MERCADO CENTRAL SÃO JOSÉ", s.x, 6.6, s.z + 8);
    s.block(0, -2, 34, 16);
  }
  {
    const s = place("troca", 24, 14, 6, false);
    for (let i = 0; i < 8; i++) {
      const x = -9 + (i % 4) * 6, z = i < 4 ? -3.5 : 3.5;
      g.box(x, 0, z, 3.4, 0.9, 1.8, 0x8d6e63);
      for (let k = 0; k < 5; k++) g.box(x - 1.2 + k * 0.6, 0.9, z, 0.4, 0.2 + R() * 0.4, 0.5, [0x333333, 0xd32f2f, 0x1976d2, 0xfbc02d][k % 4]);
      g.cyl(x, 0, z - 1, 0.06, 0.06, 2.8, 4, 0x555555);
      g.cyl(x, 2.6, z - 0.4, 2.2, 0.05, 0.7, 8, i % 2 ? 0x1565c0 : 0xef6c00);
    }
    label("TROCA-TROCA", s.x, 4.5, s.z);
  }

  // ───────── Estação Ferroviária ─────────
  {
    const s = place("estacao", 30, 14, 11);
    g.box(0, 0, 0, 26, 5, 9, 0xf0c987);
    g.hip(0, 5, 0, 28, 11, 2.6, 0x9a4327);
    g.box(0, 5, 1.5, 6, 3.5, 6.2, 0xf0c987);
    g.tri([-3.4, 8.5, 4.65], [3.4, 8.5, 4.65], [0, 10.8, 4.65], 0xfdf8ea);
    g.cyl(0, 6.2, 4.7, 0.01, 1, 0.01, 12, 0xffffff);
    for (let i = -5; i <= 5; i++) g.box(i * 2.3, 0.2, 4.55, 1.2, 3, 0.1, 0x4a6b5a);
    s.block(0, 0, 26, 9);
  }

  // ───────── Albertão ─────────
  {
    const s = place("albertao", 74, 60, 18, false);
    g.box(0, -0.1, 0, 38, 0.2, 26, 0x3f9b46);
    g.box(0, 0.11, 0, 0.25, 0.02, 24, 0xffffff);
    g.cyl(0, 0.1, 0, 3.6, 3.6, 0.03, 20, 0xffffff, 0, false);
    for (let i = 0; i < 40; i++) {
      const a = (i / 40) * Math.PI * 2;
      if (i === 10 || i === 30) continue; // portões
      const x = Math.cos(a) * 31, z = Math.sin(a) * 25;
      const yaw = Math.atan2(Math.cos(a) * 25, -Math.sin(a) * 31);
      g.at(s.x + x, 0, s.z + z, yaw);
      for (let t = 0; t < 4; t++) g.box(0, 0, -t * 1.4, 5.4, 8.5 - t * 2, 1.4, t % 2 ? 0xd8d4cc : 0xc62828);
      g.box(0, 0, 1.2, 5.4, 10, 0.8, 0xbdb8ae);
      world.addBox(s.x + x, s.z + z, 5, 5, yaw);
    }
    g.at(s.x, 0, s.z);
    for (const [x, z] of [[-30, -25], [30, -25], [30, 25], [-30, 25]]) {
      g.cyl(x, 0, z, 0.6, 0.4, 20, 6, 0x999999);
      g.box(x, 20, z, 4, 2.4, 1, 0xffffff, TILE.lamp);
    }
    label("ESTÁDIO ALBERTÃO", s.x, 16, s.z + 26);
  }

  // ───────── Shoppings ─────────
  const mall = (id: string, w: number, d: number, color: number, name: string) => {
    const s = place(id, w, d, 14);
    g.box(0, 0, 0, w - 4, 11, d - 6, color, 0);
    g.box(0, 0, (d - 6) / 2, 12, 12, 1.5, 0xffffff, TILE.glass, 3, 3);
    g.box(0, 11, 0, w - 3, 0.8, d - 5, 0xd0d0d0);
    for (let i = 0; i < 5; i++) g.box(-w / 3 + i * (w / 6), 11.8, -3, 3, 1.4, 3, 0x9e9e9e);
    label(name, s.x, 9.5, s.z + d / 2 - 1.5);
    s.block(0, 0, w - 4, d - 6);
  };
  mall("tshopping", 46, 32, 0xf1e3cf, "TERESINA SHOPPING");
  mall("riverside", 38, 28, 0xdfe6ea, "RIVERSIDE SHOPPING");

  // ───────── UFPI ─────────
  {
    const s = place("ufpi", 70, 50, 9, false);
    g.box(0, -0.15, 0, 70, 0.2, 50, 0x6d9448);
    for (let i = -1; i <= 1; i++)
      for (let j = -1; j <= 1; j += 2) {
        g.box(i * 22, 0, j * 14, 18, 4.5, 9, 0xffffff, TILE.brick, 6, 4.5);
        g.hip(i * 22, 4.5, j * 14, 19.5, 11, 2, 0xa84b2c);
        world.addBox(s.x + i * 22, s.z + j * 14, 18, 9);
      }
    for (let i = 0; i < 16; i++) world.addTree(s.x - 32 + i * 4.3, s.z + (i % 2 ? 2 : -3), i % 3 === 0, 0.9);
    label("UNIVERSIDADE FEDERAL DO PIAUÍ", s.x, 8, s.z);
  }

  // ───────── Aeroporto ─────────
  {
    const s = place("aero", 36, 18, 14);
    g.box(0, 0, 0, 30, 6, 12, 0xeceff1, TILE.glass, 5, 3);
    g.cyl(13, 6, 0, 2, 2, 7, 8, 0xeeeeee);
    g.cyl(13, 13, 0, 3, 3.4, 2.4, 10, 0x90caf9);
    label("AEROPORTO PETRÔNIO PORTELLA", s.x, 8, s.z + 7);
    s.block(0, 0, 30, 12);
  }

  // ───────── Estabelecimentos de interação ─────────
  g.at(0, 0, 0);
  const placeShop = (p: { x: number; z: number; name: string; kind: string }) => {
    const s = world.findSpot({ x: p.x, z: p.z - 9 }, 12, 9, 60);
    world.reserve(s.x, s.z, 13, 14);
    g.at(s.x, 0, s.z);
    const col: Record<string, number> = { home: 0x80cbc4, food: 0xffcc80, guns: 0x90a4ae, clothes: 0xf48fb1, garage: 0xb0bec5, fuel: 0xffffff, property: 0xfff59d };
    if (p.kind === "fuel") {
      for (const x of [-4.5, 4.5]) g.cyl(x, 0, 2, 0.25, 0.25, 4.6, 6, 0xdddddd);
      g.box(0, 4.6, 2, 12, 0.9, 7, 0xf9a825);
      g.box(0, 4.7, 2, 12.1, 0.25, 7.1, 0x2e7d32);
      for (const x of [-2, 2]) g.box(x, 0, 2, 0.9, 1.7, 0.6, 0xd32f2f);
      g.box(0, 0, -4, 9, 3.2, 3, 0xffffff);
      world.addBox(s.x, s.z - 4, 9, 3);
      world.addBox(s.x - 2, s.z + 2, 1, 0.8);
      world.addBox(s.x + 2, s.z + 2, 1, 0.8);
      p.x = s.x + 6;
      p.z = s.z + 5;
    } else {
      g.box(0, 0, 0, 11, 4.6, 8, col[p.kind]);
      if (p.kind === "home" || p.kind === "property") {
        g.hip(0, 4.6, 0, 12, 9, 2.2, 0xb34a2a);
        g.quad([-5.5, 0, 4.05], [5.5, 0, 4.05], [5.5, 4, 4.05], [-5.5, 4, 4.05], col[p.kind], TILE.house);
      } else {
        const t = p.kind === "garage" ? 2 : p.kind === "clothes" ? 6 : p.kind === "food" ? 3 : 1;
        g.quad([-5.5, 0, 4.05], [5.5, 0, 4.05], [5.5, 4.4, 4.05], [-5.5, 4.4, 4.05], 0xffffff, TILE.sign + (t % SIGNS.length));
      }
      world.addBox(s.x, s.z, 11, 8);
      p.x = s.x;
      p.z = s.z + 7;
    }
    label(p.name, s.x, 8, s.z);
  };
  for (const id of ["casa", "lanche_dirceu", "lanche_centro", "lanche_leste", "lanche_timon", "armas_centro", "armas_sul", "roupa_centro", "roupa_shop", "oficina_dirceu", "oficina_norte", "oficina_sul", "oficina_leste", "posto_frei", "posto_dirceu", "posto_norte", "posto_sul", "posto_timon", "ap_joquei", "box_mercado", "bar_raul", "loja_poty"])
    placeShop(poi(id));

  // feira do Dirceu: barracas e toldos
  {
    const c = geo(-5.1107, -42.7616);
    const s = world.findSpot(c, 30, 20);
    world.reserve(s.x, s.z, 32, 22);
    g.at(s.x, 0, s.z);
    g.box(0, -0.15, 0, 30, 0.2, 20, 0xb9aa90);
    for (let i = 0; i < 12; i++) {
      const x = -11 + (i % 4) * 7.3, z = -6 + Math.floor(i / 4) * 6;
      g.box(x, 0, z, 3.6, 1, 1.6, 0x8d6e63);
      for (let k = 0; k < 8; k++) g.cyl(x - 1.4 + k * 0.4, 1, z + (k % 2) * 0.5 - 0.25, 0.22, 0.1, 0.3, 6, [0xfdd835, 0xe53935, 0x43a047, 0xfb8c00][k % 4]);
      for (const px of [-1.8, 1.8]) g.cyl(x + px, 0, z - 0.9, 0.06, 0.06, 2.7, 4, 0x666666);
      g.hip(x, 2.7, z, 4.4, 3, 0.7, [0xd32f2f, 0x1976d2, 0xfbc02d, 0x388e3c][i % 4]);
    }
    label("FEIRA DO DIRCEU", s.x, 5.5, s.z);
  }

  world.group.add(new THREE.Group().add(g.mesh()));
}
