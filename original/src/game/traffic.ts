import * as THREE from "three";
import { ROADS, type Road, type World } from "./world";
import { Human, randomLook, vehicleMesh, vehicleColor, VSPECS, type VType, type Pose } from "./models";
import { bairroAt, poi, geo, type V2 } from "./geo";

// ─────────────── Grafo viário (dados reais do OSM) ───────────────
export type Edge = { to: number; len: number; road: Road };
export type Node = V2 & { out: Edge[]; adj: Edge[]; light: boolean };
export const NODES: Node[] = [];
{
  const ids = new Map<string, number>();
  const id = (p: V2) => {
    const k = `${p.x},${p.z}`;
    let i = ids.get(k);
    if (i === undefined) {
      i = NODES.push({ x: p.x, z: p.z, out: [], adj: [], light: false }) - 1;
      ids.set(k, i);
    }
    return i;
  };
  for (const road of ROADS)
    for (let i = 1; i < road.pts.length; i++) {
      const a = id(road.pts[i - 1]), b = id(road.pts[i]);
      if (a === b) continue;
      const len = Math.hypot(NODES[a].x - NODES[b].x, NODES[a].z - NODES[b].z);
      NODES[a].out.push({ to: b, len, road });
      if (!road.oneway) NODES[b].out.push({ to: a, len, road });
      NODES[a].adj.push({ to: b, len, road }); // para GPS a pé / viatura
      NODES[b].adj.push({ to: a, len, road });
    }
  const lights: Node[] = [];
  for (const n of NODES)
    if (n.adj.length >= 3 && n.adj.filter((e) => e.road.cls <= 1).length >= 2 && !lights.some((l) => Math.hypot(l.x - n.x, l.z - n.z) < 75)) {
      n.light = true;
      lights.push(n);
    }
}
const nodeGrid = new Map<string, number[]>();
NODES.forEach((n, i) => {
  const k = `${Math.floor(n.x / 100)},${Math.floor(n.z / 100)}`;
  if (!nodeGrid.has(k)) nodeGrid.set(k, []);
  nodeGrid.get(k)!.push(i);
});
export function nodesNear(x: number, z: number, r: number) {
  const out: number[] = [];
  for (let i = Math.floor((x - r) / 100); i <= Math.floor((x + r) / 100); i++)
    for (let j = Math.floor((z - r) / 100); j <= Math.floor((z + r) / 100); j++)
      for (const n of nodeGrid.get(`${i},${j}`) || []) if (Math.hypot(NODES[n].x - x, NODES[n].z - z) <= r) out.push(n);
  return out;
}
export function nearestNode(x: number, z: number) {
  for (let r = 60; r < 6000; r *= 2) {
    let best = -1, d = 1e9;
    for (const n of nodesNear(x, z, r)) {
      const e = Math.hypot(NODES[n].x - x, NODES[n].z - z);
      if (e < d) (d = e), (best = n);
    }
    if (best >= 0) return best;
  }
  return 0;
}

/** A* para o GPS. */
export function route(from: V2, to: V2): V2[] {
  const s = nearestNode(from.x, from.z), t = nearestNode(to.x, to.z);
  const h = (i: number) => Math.hypot(NODES[i].x - NODES[t].x, NODES[i].z - NODES[t].z);
  const cost = new Map<number, number>([[s, 0]]), prev = new Map<number, number>();
  const heap: [number, number][] = [[h(s), s]];
  const push = (v: [number, number]) => {
    heap.push(v);
    for (let i = heap.length - 1; i > 0; ) {
      const p = (i - 1) >> 1;
      if (heap[p][0] <= heap[i][0]) break;
      [heap[p], heap[i]] = [heap[i], heap[p]];
      i = p;
    }
  };
  const pop = () => {
    const top = heap[0], last = heap.pop()!;
    if (heap.length) {
      heap[0] = last;
      for (let i = 0; ; ) {
        let m = i;
        for (const c of [i * 2 + 1, i * 2 + 2]) if (c < heap.length && heap[c][0] < heap[m][0]) m = c;
        if (m === i) break;
        [heap[m], heap[i]] = [heap[i], heap[m]];
        i = m;
      }
    }
    return top;
  };
  while (heap.length) {
    const [, n] = pop();
    if (n === t) break;
    for (const e of NODES[n].adj) {
      const c = cost.get(n)! + e.len * (e.road.cls === 2 ? 1.15 : 1);
      if (c < (cost.get(e.to) ?? 1e12)) {
        cost.set(e.to, c);
        prev.set(e.to, n);
        push([c + h(e.to), e.to]);
      }
    }
  }
  const path: V2[] = [to];
  for (let n: number | undefined = t; n !== undefined; n = prev.get(n)) path.push(NODES[n]);
  return path.reverse();
}

/** Semáforo: grupo 0 = aproximação leste-oeste, 1 = norte-sul. */
export function lightState(time: number, group: number): "g" | "y" | "r" {
  const t = (time + group * 12) % 24;
  return t < 9 ? "g" : t < 11 ? "y" : "r";
}

// ─────────────── Veículos ───────────────
export type AI = "parked" | "traffic" | "chase" | "none";
export type Car = {
  type: VType; color: number; x: number; z: number; y: number; h: number; speed: number; hp: number; fuel: number;
  mesh: THREE.Mesh; ai: AI; from: number; to: number; edge: Edge | null; t: number; driver: Human | null;
  stuck: number; keep?: boolean; owned?: boolean; honk: number; dead?: boolean;
};

export function makeCar(scene: THREE.Scene, type: VType, color: number, x: number, z: number, h = 0): Car {
  const mesh = vehicleMesh(type, color);
  mesh.position.set(x, 0, z);
  mesh.rotation.y = h;
  scene.add(mesh);
  return { type, color, x, z, y: 0, h, speed: 0, hp: VSPECS[type].hp, fuel: 100, mesh, ai: "parked", from: -1, to: -1, edge: null, t: 0, driver: null, stuck: 0, honk: 0 };
}
export function setDriver(c: Car, look = randomLook(Math.floor(Math.random() * 40))) {
  const h = new Human(VSPECS[c.type].moto ? { ...look, cap: c.type === "mototaxi" ? 0xfbc02d : 0x222222, vest: c.type === "mototaxi" ? 0xfbc02d : undefined, dress: false } : look);
  h.animate(VSPECS[c.type].moto ? "ride" : "sit", 1);
  c.driver = h;
  if (VSPECS[c.type].moto) {
    h.root.position.set(0, -0.08, -0.25);
    c.mesh.add(h.root);
  }
}
export function clearDriver(c: Car) {
  if (c.driver) c.mesh.remove(c.driver.root);
  c.driver = null;
}

export const PED_SPOTS: [number, number, number, number][] = (() => {
  const s: [number, number, number, number][] = [];
  const add = (p: V2, n: number, r: number) => s.push([p.x, p.z, n, r]);
  for (const id of ["pedro2", "potycabana", "troca", "encontro", "cidadania", "lagoas"]) add(poi(id), 7, 14);
  for (const id of ["lanche_dirceu", "lanche_leste", "lanche_centro", "mercado", "poty", "benedito", "tshopping"]) add(poi(id), 5, 8);
  add(geo(-5.1107, -42.7616), 10, 14); // feira do Dirceu
  return s;
})();

export type Ped = {
  x: number; z: number; h: number; human: Human; state: "walk" | "stand" | "flee" | "dead"; pose: Pose;
  from: number; to: number; off: number; timer: number; home?: V2; spot?: number; speed: number;
};

export class Traffic {
  cars: Car[] = [];
  peds: Ped[] = [];
  maxCars = 34;
  maxPeds = 34;
  private acc = 0;
  private serial = 0;
  constructor(private scene: THREE.Scene, private world: World) {}

  /** Fator de movimento conforme o horário (picos às 7h, 12h e 18h). */
  density(hour: number) {
    const peak = (h: number) => Math.max(0, 1 - Math.abs(hour - h) / 1.6);
    if (hour < 5 || hour > 23) return 0.3;
    return Math.min(1.3, 0.65 + Math.max(peak(7.3), peak(12.3), peak(18)) * 0.65) * (hour > 20 ? 0.7 : 1);
  }

  private pickEdge(node: number, prevNode: number): Edge | null {
    const n = NODES[node];
    let opts = n.out.filter((e) => e.to !== prevNode);
    if (!opts.length) opts = n.out;
    if (!opts.length) return null;
    const p = NODES[prevNode] || n;
    const inx = n.x - p.x, inz = n.z - p.z, il = Math.hypot(inx, inz) || 1;
    const weights = opts.map((e) => {
      const m = NODES[e.to];
      const dot = ((m.x - n.x) * inx + (m.z - n.z) * inz) / (il * (e.len || 1));
      return Math.max(0.02, (dot + 1) ** 3) * (e.road.cls === 0 ? 1.5 : 1);
    });
    let r = Math.random() * weights.reduce((a, b) => a + b, 0);
    for (let i = 0; i < opts.length; i++) if ((r -= weights[i]) <= 0) return opts[i];
    return opts[0];
  }

  private lanePoint(c: Car): V2 & { h: number } {
    const a = NODES[c.from], b = NODES[c.to], e = c.edge!;
    const dx = (b.x - a.x) / e.len, dz = (b.z - a.z) / e.len;
    const off = VSPECS[c.type].moto ? e.road.w * 0.09 + 0.4 : e.road.oneway ? e.road.w * 0.08 : e.road.w * 0.26;
    return { x: a.x + dx * c.t - dz * off, z: a.z + dz * c.t + dx * off, h: Math.atan2(dx, dz) };
  }

  spawnCar(px: number, pz: number, minR: number, maxR: number, forced?: VType) {
    const cand = nodesNear(px, pz, maxR).filter((i) => NODES[i].out.length && Math.hypot(NODES[i].x - px, NODES[i].z - pz) > minR);
    if (!cand.length) return null;
    const from = cand[Math.floor(Math.random() * cand.length)];
    const edge = this.pickEdge(from, -1)!;
    const style = bairroAt(NODES[from].x, NODES[from].z).style;
    const r = Math.random();
    const type: VType = forced ?? (r < 0.22 ? "hatch" : r < 0.35 ? "sedan" : r < 0.44 ? "picape" : r < (style === "centro" || style === "leste" ? 0.66 : 0.72) ? "moto" : r < 0.79 ? "mototaxi" : r < 0.87 ? "onibus" : r < 0.93 ? "taxi" : "caminhao");
    const c = makeCar(this.scene, type, vehicleColor(type, this.serial++), 0, 0);
    c.from = from;
    c.to = edge.to;
    c.edge = edge;
    c.t = Math.random() * edge.len;
    const p = this.lanePoint(c);
    if (this.cars.some((o) => Math.hypot(o.x - p.x, o.z - p.z) < 10)) {
      this.scene.remove(c.mesh);
      return null;
    }
    c.x = p.x;
    c.z = p.z;
    c.h = p.h;
    c.ai = "traffic";
    c.speed = 6;
    if (VSPECS[type].moto) setDriver(c);
    this.cars.push(c);
    return c;
  }

  remove(c: Car) {
    this.scene.remove(c.mesh);
    const i = this.cars.indexOf(c);
    if (i >= 0) this.cars.splice(i, 1);
  }

  private spawnPed(px: number, pz: number, minR: number) {
    const cand = nodesNear(px, pz, 90).filter((i) => Math.hypot(NODES[i].x - px, NODES[i].z - pz) > minR && NODES[i].adj.length);
    if (!cand.length) return;
    const from = cand[Math.floor(Math.random() * cand.length)];
    const e = NODES[from].adj[Math.floor(Math.random() * NODES[from].adj.length)];
    const off = (e.road.w / 2 + 1) * (Math.random() < 0.5 ? -1 : 1);
    const k = Math.random();
    const x = NODES[from].x + (NODES[e.to].x - NODES[from].x) * k, z = NODES[from].z + (NODES[e.to].z - NODES[from].z) * k;
    this.addPed(x, z, { from, to: e.to, off, state: "walk" });
  }
  addPed(x: number, z: number, o: Partial<Ped>) {
    const human = new Human(randomLook(Math.floor(Math.random() * 36)));
    human.root.position.set(x, 0, z);
    this.scene.add(human.root);
    const p: Ped = { x, z, h: Math.random() * 6.28, human, state: "stand", pose: Math.random() < 0.45 ? "talk" : "idle", from: 0, to: 0, off: 0, timer: 0, speed: 1.2 + Math.random() * 0.7, ...o };
    this.peds.push(p);
    return p;
  }
  removePed(p: Ped) {
    this.scene.remove(p.human.root);
    this.peds.splice(this.peds.indexOf(p), 1);
  }

  scare(x: number, z: number, r: number) {
    for (const p of this.peds)
      if (p.state !== "dead" && Math.hypot(p.x - x, p.z - z) < r) {
        p.state = "flee";
        p.timer = 7;
        p.h = Math.atan2(p.x - x, p.z - z) + (Math.random() - 0.5);
      }
  }

  update(dt: number, time: number, hour: number, player: V2 & { inCar: Car | null }, chaseTarget: V2, onHorn: (far: number) => void, rain: number) {
    const px = player.x, pz = player.z;
    const dens = this.density(hour);
    this.acc += dt;
    if (this.acc > 0.25) {
      this.acc = 0;
      const n = this.cars.filter((c) => c.ai === "traffic").length;
      for (let i = 0; i < 3 && n + i < this.maxCars * dens; i++) this.spawnCar(px, pz, n < 6 ? 25 : 90, 250);
      const walkers = this.peds.filter((p) => !p.home).length;
      for (let i = 0; i < 2 && walkers + i < this.maxPeds * Math.min(1, dens) * (rain > 0.3 ? 0.4 : 1); i++) this.spawnPed(px, pz, walkers < 8 ? 8 : 45);
      // aglomerações em praças, feiras e bares
      PED_SPOTS.forEach(([x, z, count, r], s) => {
        const near = Math.hypot(x - px, z - pz) < 110 && hour > 6 && hour < 23;
        if (near && !this.peds.some((p) => p.spot === s))
          for (let i = 0; i < count; i++) {
            const a = (i / count) * 6.28 + s, d = r * (0.35 + Math.random() * 0.6);
            const qx = x + Math.cos(a) * d, qz = z + Math.sin(a) * d;
            if (!this.world.blocked(qx, qz)) this.addPed(qx, qz, { spot: s, home: { x, z } });
          }
      });
      for (const p of [...this.peds]) if (Math.hypot(p.x - px, p.z - pz) > 140) this.removePed(p);
      for (const c of [...this.cars]) {
        const d = Math.hypot(c.x - px, c.z - pz);
        if (!c.keep && !c.owned && c !== player.inCar && (d > 290 || (c.stuck > 12 && d > 60))) this.remove(c);
      }
    }

    for (const c of this.cars) {
      if (c === player.inCar) continue;
      const S = VSPECS[c.type];
      c.honk -= dt;
      if (c.ai === "traffic" && c.edge) {
        const e = c.edge;
        const moto = !!S.moto;
        let target = (e.road.cls === 0 ? 14 : e.road.cls === 1 ? 11.5 : 8.5) * (moto ? 1.18 : 1) * (c.type === "onibus" || c.type === "caminhao" ? 0.75 : 1) * (rain > 0.3 ? 0.75 : 1);
        // semáforo
        const b = NODES[c.to];
        const remain = e.len - c.t;
        if (b.light && remain < 16 && remain > 4) {
          const a = NODES[c.from];
          const group = Math.abs(b.x - a.x) > Math.abs(b.z - a.z) ? 0 : 1;
          const st = lightState(time, group);
          if (st === "r" || (st === "y" && remain > 9)) target = Math.max(0, (remain - 6) * 1.2);
        }
        // veículo / pessoa à frente
        const fx = Math.sin(c.h), fz = Math.cos(c.h);
        const look = 4 + c.speed * 0.9 + S.len / 2;
        const ahead = (ox: number, oz: number, half: number, lat: number) => {
          const dx = ox - c.x, dz = oz - c.z;
          const f = dx * fx + dz * fz;
          if (f <= 0 || f > look + half || Math.abs(dx * fz - dz * fx) > lat) return -1;
          return f - half - S.len / 2;
        };
        for (const o of this.cars) {
          if (o === c) continue;
          const gap = ahead(o.x, o.z, VSPECS[o.type].len / 2, moto ? 0.9 : 1.7);
          if (gap === -1) continue;
          // evita travamento mútuo em cruzamentos
          if (Math.cos(o.h - c.h) < -0.3 && !o.speed) continue;
          if (c.stuck > 6 && Math.cos(o.h - c.h) < 0.6) continue;
          target = Math.min(target, Math.max(0, (gap - 1.2) * 1.3));
        }
        let human = false;
        for (const p of this.peds) if (p.state !== "dead" && ahead(p.x, p.z, 0.3, 1.4) !== -1) human = true;
        if (!player.inCar && ahead(px, pz, 0.4, 1.5) !== -1) human = true;
        if (human) {
          target = 0;
          if (c.honk <= 0 && c.speed > 1) {
            c.honk = 3;
            onHorn(Math.max(0, 1 - Math.hypot(c.x - px, c.z - pz) / 60));
          }
        }
        c.speed += Math.max(-22 * dt, Math.min(S.acc * 0.5 * dt, target - c.speed));
        c.speed = Math.max(0, c.speed);
        c.stuck = c.speed < 0.3 ? c.stuck + dt : 0;
        if (c.stuck > 5 && c.honk <= 0 && Math.random() < 0.01) {
          c.honk = 4;
          onHorn(Math.max(0, 1 - Math.hypot(c.x - px, c.z - pz) / 60));
        }
        c.t += c.speed * dt;
        while (c.edge && c.t > c.edge.len) {
          c.t -= c.edge.len;
          const prev = c.from;
          c.from = c.to;
          let next = this.pickEdge(c.from, prev);
          if (!next) next = { to: prev, len: c.edge.len, road: c.edge.road };
          c.edge = next;
          c.to = next.to;
        }
        const p = this.lanePoint(c);
        const k = Math.min(1, dt * 7);
        c.x += (p.x - c.x) * k;
        c.z += (p.z - c.z) * k;
        c.h += Math.atan2(Math.sin(p.h - c.h), Math.cos(p.h - c.h)) * Math.min(1, dt * 6);
      } else if (c.ai === "chase") {
        // viatura: segue o grafo até perto do alvo e então vai direto
        const d = Math.hypot(chaseTarget.x - c.x, chaseTarget.z - c.z);
        let tx = chaseTarget.x, tz = chaseTarget.z;
        if (d > 45) {
          if (c.to < 0) c.to = nearestNode(c.x, c.z);
          const n = NODES[c.to];
          if (Math.hypot(n.x - c.x, n.z - c.z) < 7) {
            let best = c.to, bd = 1e9;
            for (const e of n.adj) {
              const m = NODES[e.to];
              const score = Math.hypot(chaseTarget.x - m.x, chaseTarget.z - m.z) + (e.to === c.from ? 60 : 0) + Math.random() * 8;
              if (score < bd) (bd = score), (best = e.to);
            }
            c.from = c.to;
            c.to = best;
          }
          tx = NODES[c.to].x;
          tz = NODES[c.to].z;
        }
        const diff = Math.atan2(Math.sin(Math.atan2(tx - c.x, tz - c.z) - c.h), Math.cos(Math.atan2(tx - c.x, tz - c.z) - c.h));
        const want = d < 7 ? 0 : (Math.abs(diff) > 0.8 ? 8 : 24) * (c.hp > 0 ? 1 : 0);
        c.speed += Math.max(-24 * dt, Math.min(10 * dt, want - c.speed));
        c.h += Math.max(-3 * dt, Math.min(3 * dt, diff));
        c.x += Math.sin(c.h) * c.speed * dt;
        c.z += Math.cos(c.h) * c.speed * dt;
        if (this.world.collide(c, 1.1)) {
          c.speed *= 0.9;
          c.stuck += dt;
          if (c.stuck > 3) {
            const n = NODES[nearestNode(c.x, c.z)];
            c.x = n.x;
            c.z = n.z;
            c.stuck = 0;
          }
        }
      }
      c.mesh.position.set(c.x, c.y, c.z);
      c.mesh.rotation.y = c.h;
    }

    for (const p of this.peds) {
      let pose: Pose = p.pose;
      if (p.state === "walk") {
        const a = NODES[p.from], b = NODES[p.to];
        const dx = b.x - a.x, dz = b.z - a.z, l = Math.hypot(dx, dz) || 1;
        const tx = b.x - (dz / l) * p.off, tz = b.z + (dx / l) * p.off;
        const d = Math.hypot(tx - p.x, tz - p.z);
        if (d < 1.5) {
          const opts = NODES[p.to].adj.filter((e) => e.to !== p.from);
          const e = opts.length ? opts[Math.floor(Math.random() * opts.length)] : NODES[p.to].adj[0];
          p.from = p.to;
          p.to = e.to;
          p.off = Math.sign(p.off || 1) * (e.road.w / 2 + 1);
        } else {
          p.h = Math.atan2(tx - p.x, tz - p.z);
          p.x += Math.sin(p.h) * p.speed * dt;
          p.z += Math.cos(p.h) * p.speed * dt;
          this.world.collide(p, 0.35);
        }
        pose = "walk";
        if (Math.random() < dt * 0.015) {
          p.state = "stand";
          p.timer = 3 + Math.random() * 6;
        }
      } else if (p.state === "flee") {
        p.x += Math.sin(p.h) * 5 * dt;
        p.z += Math.cos(p.h) * 5 * dt;
        if (this.world.collide(p, 0.35)) p.h += 1.7;
        pose = "run";
        if ((p.timer -= dt) < 0) p.state = "stand";
      } else if (p.state === "stand") {
        if (!p.home && (p.timer -= dt) < 0 && p.to !== p.from) p.state = "walk";
      } else {
        pose = "dead";
        if ((p.timer -= dt) < 0) p.x += 9999;
      }
      p.human.root.position.set(p.x, 0, p.z);
      p.human.root.rotation.y = p.h;
      const d = Math.hypot(p.x - px, p.z - pz);
      p.human.root.visible = d < 110;
      if (d < 70) p.human.animate(pose, dt, p.speed);
    }
  }
}
