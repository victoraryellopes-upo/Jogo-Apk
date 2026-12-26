import * as THREE from "three";
import { World, ROADS, RIVERS, riverDist } from "./world";
import { Traffic, makeCar, setDriver, clearDriver, route, nearestNode, NODES, type Car, type Ped } from "./traffic";
import { Human, VSPECS, PAINTS, vehicleColor, vehicleMesh, type Look, type Pose, type VType } from "./models";
import { BAIRROS, BOUNDS, POIS, bairroAt, poi, type Poi, type V2 } from "./geo";
import { STORY, JOB_SPOTS, TERRITORIES, type Line, type Step } from "./missions";
import { cityMaterial } from "./gfx";
import { Audio } from "./audio";

export type MenuItem = { label: string; detail?: string; disabled?: boolean; run: () => void };
export type Hud = {
  money: number; health: number; stars: number; weapon: string; ammo: number | null; clock: string; bairro: string;
  speed: number | null; fuel: number | null; carName: string; carHp: number; prompt: string; toast: string;
  objective: string; timer: number | null; dist: number | null; dialog: { who: string; text: string; options?: string[] } | null;
  menu: { title: string; items: MenuItem[] } | null; rep: number; inCar: boolean; onMirante: boolean; raining: boolean; ready: boolean;
};

export type Save = {
  money: number; health: number; x: number; z: number; hour: number; weapons: { pistola: number; smg: number }; hasGun: string[];
  food: number; outfit: Look; owned: string[]; garage: { type: VType; color: number }[]; mission: number; choice: string; rep: number; territories: string[]; day: number;
};

const SAVE_KEY = "gta-teresina-save-v1";
const DEFAULT_SAVE = (): Save => ({
  money: 120, health: 100, x: poi("casa").x, z: poi("casa").z, hour: 8, weapons: { pistola: 0, smg: 0 }, hasGun: [], food: 1,
  outfit: { skin: 0xb97a56, shirt: 0x1565c0, pants: 0x263e66, hair: 0x1a120c, shoes: 0xeeeeee },
  owned: [], garage: [], mission: 0, choice: "", rep: 0, territories: [], day: 1,
});
const loadSave = (): Save => {
  try {
    const s = localStorage.getItem(SAVE_KEY);
    if (s) return { ...DEFAULT_SAVE(), ...JSON.parse(s) };
  } catch {
    /* armazenamento indisponível */
  }
  return DEFAULT_SAVE();
};
export const hasSave = () => {
  try {
    return !!localStorage.getItem(SAVE_KEY);
  } catch {
    return false;
  }
};

type Fighter = { x: number; z: number; h: number; hp: number; armed: boolean; kind: "gang" | "cop"; human: Human; cd: number; dead: number; territory?: string; mission?: boolean; hostile: boolean };

export type Quality = 0 | 1 | 2;
const QUALITY = [
  { pr: 0.85, shadow: 0, radius: 260, cars: 20, peds: 18 },
  { pr: 1.2, shadow: 1024, radius: 360, cars: 30, peds: 30 },
  { pr: 1.75, shadow: 2048, radius: 520, cars: 42, peds: 44 },
];

const angDiff = (a: number, b: number) => Math.atan2(Math.sin(a - b), Math.cos(a - b));
const dist = (a: V2, b: V2) => Math.hypot(a.x - b.x, a.z - b.z);

export class Game {
  renderer: THREE.WebGLRenderer;
  scene = new THREE.Scene();
  camera = new THREE.PerspectiveCamera(65, 1, 0.3, 2500);
  world: World;
  traffic: Traffic;
  audio = new Audio();
  input = { mx: 0, my: 0, run: false, gas: false, brake: false, hand: false, fire: false };
  private keys = new Set<string>();
  s: Save;
  player: { x: number; z: number; y: number; h: number; inCar: Car | null; human: Human } ;
  private camYaw = 0;
  private camPitch = 0.3;
  private camIdle = 9;
  private sun = new THREE.DirectionalLight(0xffffff, 2);
  private hemi = new THREE.HemisphereLight(0xbfd9ff, 0x8a7a5a, 1.2);
  private rainMesh: THREE.LineSegments;
  private rain = 0;
  private rainTarget = 0;
  private weatherT = 90;
  private time = 0;
  private last = 0;
  private raf = 0;
  private hudT = 0;
  private saveT = 0;
  paused = true;
  private listeners = new Set<(h: Hud) => void>();
  private toastMsg = "";
  private toastT = 0;
  private menu: Hud["menu"] = null;
  private dialog: Line[] = [];
  private choice: { who: string; text: string; options: [string, "lia" | "valdir"][] } | null = null;
  private dialogDone: (() => void) | null = null;
  private lights: { m: THREE.MeshBasicMaterial; group: number }[][] = [[], [], []];

  // missões
  private step = -1;
  private steps: Step[] = [];
  private timer: number | null = null;
  private missionCar: Car | null = null;
  private marker: THREE.Group;
  private giverMarker: THREE.Group;
  private job: { kind: "mototaxi" | "entrega"; stage: number; at: V2; name: string; pay: number; t: number } | null = null;
  private conquering: string | null = null;

  // polícia e combate
  private heat = 0;
  stars = 0;
  private evade = 0;
  private bustT = 0;
  private cops: Car[] = [];
  private fighters: Fighter[] = [];
  private attackCd = 0;
  weapon: "punho" | "pistola" | "smg" = "punho";
  private punchT = 0;
  private aimT = 0;
  private tracers: { l: THREE.Line; t: number }[] = [];
  private hurtT = 0;
  onMirante = false;
  private safe: V2;

  waypoint: V2 | null = null;
  gps: V2[] = [];
  private gpsLine: THREE.Mesh | null = null;
  private gpsT = 0;
  mapCanvas: HTMLCanvasElement;
  minimap: HTMLCanvasElement | null = null;
  quality: Quality = 1;

  constructor(private canvas: HTMLCanvasElement, fresh: boolean, quality: Quality) {
    this.renderer = new THREE.WebGLRenderer({ canvas, antialias: quality > 0, powerPreference: "high-performance" });
    this.renderer.shadowMap.type = THREE.PCFShadowMap;
    this.world = new World();
    this.s = fresh ? DEFAULT_SAVE() : loadSave();
    this.scene.add(this.world.group);
    this.traffic = new Traffic(this.scene, this.world);
    this.scene.add(this.sun, this.sun.target, this.hemi);
    this.scene.background = new THREE.Color(0x8ec9f5);
    this.scene.fog = new THREE.Fog(0x8ec9f5, 180, 600);

    const human = new Human(this.s.outfit);
    this.scene.add(human.root);
    this.player = { x: this.s.x, z: this.s.z, y: 0, h: Math.PI, inCar: null, human };
    this.safe = { x: this.s.x, z: this.s.z };

    // chuva
    const rp = new Float32Array(900 * 6);
    for (let i = 0; i < 900; i++) {
      const x = (Math.random() - 0.5) * 60, y = Math.random() * 30, z = (Math.random() - 0.5) * 60;
      rp.set([x, y, z, x, y + 0.9, z], i * 6);
    }
    const rg = new THREE.BufferGeometry();
    rg.setAttribute("position", new THREE.BufferAttribute(rp, 3));
    this.rainMesh = new THREE.LineSegments(rg, new THREE.LineBasicMaterial({ color: 0xbcd3e8, transparent: true, opacity: 0.55 }));
    this.rainMesh.visible = false;
    this.rainMesh.frustumCulled = false;
    this.scene.add(this.rainMesh);

    this.marker = this.makeMarker(0xffd600);
    this.giverMarker = this.makeMarker(0x29b6f6);
    this.makeTrafficLights();
    this.spawnParked();
    this.mapCanvas = this.drawMap();
    this.setQuality(quality);
    this.bindKeys();
    this.resize();
    this.world.update(this.player.x, this.player.z, QUALITY[quality].radius, 99);
    this.last = performance.now();
    this.raf = requestAnimationFrame(this.loop);
  }

  // ─────────────── infraestrutura ───────────────
  setQuality(q: Quality) {
    this.quality = q;
    const c = QUALITY[q];
    this.renderer.setPixelRatio(Math.min(devicePixelRatio, c.pr));
    this.renderer.shadowMap.enabled = c.shadow > 0;
    this.sun.castShadow = c.shadow > 0;
    if (c.shadow) {
      this.sun.shadow.mapSize.set(c.shadow, c.shadow);
      this.sun.shadow.map?.dispose();
      this.sun.shadow.map = null;
      const sc = this.sun.shadow.camera;
      sc.left = sc.bottom = -55;
      sc.right = sc.top = 55;
      sc.near = 1;
      sc.far = 260;
      sc.updateProjectionMatrix();
      this.sun.shadow.bias = -0.0008;
      this.sun.shadow.normalBias = 0.5;
    }
    this.traffic.maxCars = c.cars;
    this.traffic.maxPeds = c.peds;
    cityMaterial().needsUpdate = true;
    this.resize();
  }
  resize = () => {
    const w = this.canvas.clientWidth || innerWidth, h = this.canvas.clientHeight || innerHeight;
    this.renderer.setSize(w, h, false);
    this.camera.aspect = w / h;
    this.camera.fov = w < h ? 80 : 62;
    this.camera.updateProjectionMatrix();
  };
  private onKey = (e: KeyboardEvent) => {
    const k = e.key.toLowerCase();
    if (e.type === "keydown") {
      if (k === " " || k.startsWith("arrow")) e.preventDefault();
      if (!e.repeat) {
        if (k === "f") this.enterExit();
        if (k === "e") this.action();
        if (k === "q") this.cycleWeapon();
        if (k === "h") this.horn();
        if (k === "j") this.attack();
        if (k === " " && !this.player.inCar) this.jump();
        if (k === "enter" && this.dialog.length) this.advance();
      }
      this.keys.add(k);
    } else this.keys.delete(k);
  };
  private onBlur = () => this.keys.clear();
  private bindKeys() {
    addEventListener("keydown", this.onKey);
    addEventListener("keyup", this.onKey);
    addEventListener("blur", this.onBlur);
    addEventListener("resize", this.resize);
  }
  dispose() {
    cancelAnimationFrame(this.raf);
    this.persist();
    removeEventListener("keydown", this.onKey);
    removeEventListener("keyup", this.onKey);
    removeEventListener("blur", this.onBlur);
    removeEventListener("resize", this.resize);
    this.audio.suspend();
    this.renderer.dispose();
  }
  subscribe(f: (h: Hud) => void) {
    this.listeners.add(f);
    return () => {
      this.listeners.delete(f);
    };
  }
  persist() {
    this.s.x = this.safe.x;
    this.s.z = this.safe.z;
    try {
      localStorage.setItem(SAVE_KEY, JSON.stringify(this.s));
    } catch {
      /* sem armazenamento */
    }
  }
  toast(m: string, t = 3.5) {
    this.toastMsg = m;
    this.toastT = t;
  }
  look(dx: number, dy: number) {
    this.camYaw -= dx * 0.006;
    this.camPitch = Math.max(-0.1, Math.min(1.2, this.camPitch + dy * 0.004));
    this.camIdle = 0;
  }

  private makeMarker(color: number) {
    const g = new THREE.Group();
    const m = new THREE.MeshBasicMaterial({ color, transparent: true, opacity: 0.45, side: THREE.DoubleSide, depthWrite: false });
    const c = new THREE.Mesh(new THREE.CylinderGeometry(2.2, 2.2, 3, 20, 1, true), m);
    c.position.y = 1.5;
    const beam = new THREE.Mesh(new THREE.CylinderGeometry(0.25, 0.25, 60, 8, 1, true), m);
    beam.position.y = 30;
    g.add(c, beam);
    this.scene.add(g);
    return g;
  }
  private makeTrafficLights() {
    const mats = [0, 1].map(() => new THREE.MeshBasicMaterial({ color: 0x00ff00 }));
    this.lights = [[{ m: mats[0], group: 0 }, { m: mats[1], group: 1 }]];
    const pole = new THREE.CylinderGeometry(0.1, 0.1, 4.4, 5).translate(0, 2.2, 0);
    const head = new THREE.BoxGeometry(0.45, 0.7, 0.45).translate(0, 4.6, 0);
    const list: { m: THREE.Matrix4; group: number }[] = [];
    for (const n of NODES) {
      if (!n.light) continue;
      for (const e of n.adj.slice(0, 4)) {
        const o = NODES[e.to];
        const dx = (o.x - n.x) / e.len, dz = (o.z - n.z) / e.len;
        const d = Math.min(e.len, 7);
        const x = n.x + dx * d - dz * (e.road.w / 2 + 1), z = n.z + dz * d + dx * (e.road.w / 2 + 1);
        list.push({ m: new THREE.Matrix4().setPosition(x, 0, z), group: Math.abs(dx) > Math.abs(dz) ? 0 : 1 });
      }
    }
    const inst = (g: THREE.BufferGeometry, m: THREE.Material, items: typeof list) => {
      const im = new THREE.InstancedMesh(g, m, items.length);
      items.forEach((it, i) => im.setMatrixAt(i, it.m));
      im.computeBoundingSphere();
      this.scene.add(im);
    };
    inst(pole, new THREE.MeshLambertMaterial({ color: 0x333333 }), list);
    for (const g of [0, 1]) inst(head, mats[g], list.filter((l) => l.group === g));
  }
  private addCar(type: VType, color: number, p: V2, h = 0) {
    const c = makeCar(this.scene, type, color, p.x, p.z, h);
    c.keep = true;
    this.traffic.cars.push(c);
    return c;
  }
  /** Veículos estacionados junto à calçada mais próxima de um ponto. */
  private curbSpot(p: V2): V2 & { h: number } {
    const n = NODES[nearestNode(p.x, p.z)];
    const e = n.adj[0];
    const o = NODES[e.to];
    const dx = (o.x - n.x) / e.len, dz = (o.z - n.z) / e.len;
    const off = e.road.w / 2 - 0.8, d = Math.min(e.len / 2, 6);
    return { x: n.x + dx * d - dz * off, z: n.z + dz * d + dx * off, h: Math.atan2(dx, dz) };
  }
  private spawnParked() {
    const park = (id: string, type: VType, i: number) => {
      const p = poi(id);
      const x = { x: p.x + 6, z: p.z + 1.5 };
      const pos = this.world.blocked(x.x, x.z) ? this.curbSpot(p) : x;
      this.addCar(type, vehicleColor(type, i), pos, Math.PI / 2);
    };
    park("casa", "moto", 1);
    park("oficina_dirceu", "mototaxi", 4);
    park("lanche_dirceu", "hatch", 0);
    park("ap_joquei", "sedan", 2);
    park("tshopping", "picape", 3);
    park("karnak", "taxi", 0);
    park("posto_sul", "hatch", 6);
    park("poty", "moto", 5);
    park("posto_timon", "picape", 1);
    park("armas_sul", "moto", 2);
    park("potycabana", "sedan", 4);
    this.s.garage.forEach((v, i) => {
      const home = poi(this.s.owned[0] || "casa");
      const c = this.addCar(v.type, v.color, { x: home.x - 8 - i * 3.2, z: home.z + 1 }, 0);
      c.owned = true;
    });
  }

  // ─────────────── mapa ───────────────
  static MAP = 2048;
  toMap(p: V2) {
    const k = Game.MAP / (BOUNDS.maxX - BOUNDS.minX);
    return [(p.x - BOUNDS.minX) * k, (p.z - BOUNDS.minZ) * k] as const;
  }
  fromMap(mx: number, my: number): V2 {
    const k = Game.MAP / (BOUNDS.maxX - BOUNDS.minX);
    return { x: mx / k + BOUNDS.minX, z: my / k + BOUNDS.minZ };
  }
  private drawMap() {
    const c = document.createElement("canvas");
    c.width = c.height = Game.MAP;
    const g = c.getContext("2d")!;
    g.fillStyle = "#3b4236";
    g.fillRect(0, 0, c.width, c.height);
    const k = Game.MAP / (BOUNDS.maxX - BOUNDS.minX);
    const line = (pts: V2[], w: number, color: string) => {
      g.beginPath();
      pts.forEach((p, i) => (i ? g.lineTo(...this.toMap(p)) : g.moveTo(...this.toMap(p))));
      g.lineWidth = w;
      g.strokeStyle = color;
      g.lineCap = g.lineJoin = "round";
      g.stroke();
    };
    for (const r of RIVERS) line(r.pts, r.half * 2 * k, "#3f7fb5");
    for (const cls of [2, 1, 0])
      for (const r of ROADS) if (r.cls === cls) line(r.pts, cls === 0 ? 5 : cls === 1 ? 4 : 2, cls === 0 ? "#ffd166" : cls === 1 ? "#e9e4d4" : "#9a9d92");
    return c;
  }
  private drawMinimap() {
    const c = this.minimap;
    if (!c) return;
    const g = c.getContext("2d")!;
    const size = c.width, p = this.player;
    const view = p.inCar ? 190 : 120;
    const k = Game.MAP / (BOUNDS.maxX - BOUNDS.minX);
    const scale = size / (view * 2);
    g.save();
    g.clearRect(0, 0, size, size);
    g.beginPath();
    g.arc(size / 2, size / 2, size / 2, 0, 7);
    g.clip();
    g.fillStyle = "#3b4236";
    g.fillRect(0, 0, size, size);
    g.translate(size / 2, size / 2);
    g.rotate(this.camYaw);
    const [mx, my] = this.toMap(p);
    g.drawImage(this.mapCanvas, mx - view * k * 1.5, my - view * k * 1.5, view * k * 3, view * k * 3, -view * scale * 1.5, -view * scale * 1.5, view * scale * 3, view * scale * 3);
    const dot = (q: V2, color: string, r = 4, edge = false) => {
      let x = (q.x - p.x) * scale, y = (q.z - p.z) * scale;
      const d = Math.hypot(x, y), max = size / 2 - 6;
      if (d > max) {
        if (!edge) return;
        x *= max / d;
        y *= max / d;
      }
      g.fillStyle = color;
      g.strokeStyle = "#000";
      g.lineWidth = 1.5;
      g.beginPath();
      g.arc(x, y, r, 0, 7);
      g.fill();
      g.stroke();
    };
    if (this.gps.length > 1) {
      g.beginPath();
      this.gps.forEach((q, i) => (i ? g.lineTo((q.x - p.x) * scale, (q.z - p.z) * scale) : g.moveTo((q.x - p.x) * scale, (q.z - p.z) * scale)));
      g.strokeStyle = "#d500f9";
      g.lineWidth = 3;
      g.stroke();
    }
    for (const q of POIS) if (q.kind !== "landmark" && q.kind !== "mirante") dot(q, this.poiColor(q), 3);
    const t = this.target();
    if (t) dot(t, "#ffd600", 6, true);
    else if (this.nextMission()) dot(this.nextMission()!.at(), "#29b6f6", 6, true);
    for (const f of this.fighters) if (!f.dead) dot(f, f.kind === "cop" ? "#2979ff" : "#ff1744", 3.5);
    for (const v of this.cops) dot(v, Math.floor(this.time * 4) % 2 ? "#2979ff" : "#ff1744", 4.5);
    g.restore();
    g.save();
    g.translate(size / 2, size / 2);
    g.rotate(this.camYaw + Math.PI - (p.inCar ? p.inCar.h : p.h));
    g.fillStyle = "#fff";
    g.strokeStyle = "#000";
    g.beginPath();
    g.moveTo(0, -8);
    g.lineTo(6, 7);
    g.lineTo(0, 3);
    g.lineTo(-6, 7);
    g.closePath();
    g.fill();
    g.stroke();
    g.restore();
  }
  poiColor(p: Poi) {
    return { home: "#00e676", food: "#ff9100", guns: "#b0bec5", clothes: "#f06292", garage: "#8d6e63", fuel: "#ffee58", property: this.s.owned.includes(p.id) ? "#00e676" : "#ce93d8", landmark: "#80deea", mirante: "#80deea" }[p.kind];
  }
  setWaypoint(p: V2 | null) {
    this.waypoint = p;
    this.gpsT = 0;
    if (!p) this.gps = [];
    this.toast(p ? "Rota marcada no GPS" : "Rota removida", 2);
  }
  private updateGps() {
    const t = this.waypoint ?? this.target() ?? this.nextMission()?.at() ?? null;
    if (this.waypoint && dist(this.player, this.waypoint) < 12) this.waypoint = null;
    this.gps = t && dist(this.player, t) > 30 ? route(this.player, t) : [];
    if (this.gpsLine) {
      this.scene.remove(this.gpsLine);
      this.gpsLine.geometry.dispose();
      this.gpsLine = null;
    }
    if (this.gps.length < 2) return;
    const pos: number[] = [];
    let total = 0;
    for (let i = 1; i < this.gps.length && total < 260; i++) {
      const a = this.gps[i - 1], b = this.gps[i];
      const l = dist(a, b) || 1;
      total += l;
      const nx = (-(b.z - a.z) / l) * 0.35, nz = ((b.x - a.x) / l) * 0.35;
      pos.push(a.x + nx, 0.12, a.z + nz, b.x + nx, 0.12, b.z + nz, b.x - nx, 0.12, b.z - nz, a.x + nx, 0.12, a.z + nz, b.x - nx, 0.12, b.z - nz, a.x - nx, 0.12, a.z - nz);
    }
    const g = new THREE.BufferGeometry();
    g.setAttribute("position", new THREE.Float32BufferAttribute(pos, 3));
    this.gpsLine = new THREE.Mesh(g, new THREE.MeshBasicMaterial({ color: 0xd500f9, side: THREE.DoubleSide, transparent: true, opacity: 0.7 }));
    this.scene.add(this.gpsLine);
  }

  // ─────────────── ações do jogador ───────────────
  private jumpV = 0;
  jump() {
    if (!this.player.inCar && this.player.y === 0 && !this.onMirante) this.jumpV = 5;
  }
  horn() {
    if (this.player.inCar) {
      this.audio.horn();
      this.traffic.scare(this.player.x + Math.sin(this.player.h) * 5, this.player.z + Math.cos(this.player.h) * 5, 4);
    }
  }
  private nearestCar(max: number) {
    let best: Car | null = null, d = max;
    for (const c of this.traffic.cars.concat(this.cops)) {
      const e = dist(c, this.player) - VSPECS[c.type].len / 2;
      if (e < d) (d = e), (best = c);
    }
    return best;
  }
  enterExit() {
    if (this.paused || this.dialog.length || this.onMirante) return;
    const p = this.player;
    if (p.inCar) {
      const c = p.inCar;
      if (Math.abs(c.speed) > 6) return this.toast("Reduza a velocidade para descer", 2);
      let spot: V2 | null = null;
      for (const side of [1, -1, 2, -2]) {
        const q = { x: c.x + Math.cos(c.h) * side * 1.8, z: c.z - Math.sin(c.h) * side * 1.8 };
        if (!this.world.blocked(q.x, q.z) && !this.world.inWater(q.x, q.z)) {
          spot = q;
          break;
        }
      }
      if (!spot) spot = { x: c.x, z: c.z };
      p.x = spot.x;
      p.z = spot.z;
      p.inCar = null;
      c.speed = 0;
      c.ai = "parked";
      if (VSPECS[c.type].moto) clearDriver(c);
      this.scene.add(p.human.root);
      p.human.root.position.set(p.x, 0, p.z);
      return;
    }
    const c = this.nearestCar(2.8);
    if (!c) return this.toast("Nenhum veículo por perto", 1.5);
    if (c.hp <= 0) return this.toast("Esse veículo está destruído", 2);
    if (c.driver || c.ai === "traffic" || c.ai === "chase") {
      // roubo: motorista é expulso
      const cop = c.type === "viatura";
      const ped = this.traffic.addPed(c.x + Math.cos(c.h) * 2, c.z - Math.sin(c.h) * 2, { state: "flee", timer: 8, h: c.h + 1.6 });
      ped.from = ped.to = nearestNode(ped.x, ped.z);
      const witness = this.traffic.peds.some((q) => q !== ped && q.state !== "dead" && dist(q, c) < 30);
      this.crime(cop ? 100 : witness || this.cops.length ? 40 : 25);
      this.toast(cop ? "Você tomou uma viatura!" : "Veículo roubado!");
      if (cop) this.cops.splice(this.cops.indexOf(c), 1), this.traffic.cars.push(c);
    }
    clearDriver(c);
    c.ai = "none";
    c.keep = false;
    c.stuck = 0;
    p.inCar = c;
    this.scene.remove(p.human.root);
    if (VSPECS[c.type].moto) {
      setDriver(c, this.s.outfit);
    }
    this.toast(VSPECS[c.type].name + (c.type === "mototaxi" ? " — toque AÇÃO para fazer corridas" : ""), 2.5);
  }
  cycleWeapon() {
    const list: ("punho" | "pistola" | "smg")[] = ["punho", ...(["pistola", "smg"] as const).filter((w) => this.s.hasGun.includes(w))];
    this.weapon = list[(list.indexOf(this.weapon) + 1) % list.length];
    if (list.length === 1) this.toast("Você só tem os punhos. Armas são vendidas no Troca-Troca e no Saci.", 3);
  }
  openInventory() {
    const items: MenuItem[] = [
      { label: `Comer marmita (+40 vida)`, detail: `${this.s.food} no inventário`, disabled: !this.s.food || this.s.health >= 100, run: () => { this.s.food--; this.s.health = Math.min(100, this.s.health + 40); this.openInventory(); } },
      { label: "Pistola", detail: this.s.hasGun.includes("pistola") ? `${this.s.weapons.pistola} balas` : "não possui", disabled: !this.s.hasGun.includes("pistola"), run: () => { this.weapon = "pistola"; this.menu = null; } },
      { label: "Submetralhadora", detail: this.s.hasGun.includes("smg") ? `${this.s.weapons.smg} balas` : "não possui", disabled: !this.s.hasGun.includes("smg"), run: () => { this.weapon = "smg"; this.menu = null; } },
      { label: `Reputação: ${this.s.rep}`, detail: this.rank(), disabled: true, run: () => {} },
      { label: `Propriedades: ${this.s.owned.length} · Territórios: ${this.s.territories.length}/${TERRITORIES.length}`, detail: `Dia ${this.s.day}`, disabled: true, run: () => {} },
    ];
    this.menu = { title: "Inventário do Davi", items };
  }
  rank() {
    const r = this.s.rep;
    return r < 10 ? "Liso" : r < 30 ? "Conhecido no bairro" : r < 60 ? "Respeitado" : r < 100 ? "Nome forte" : "Lenda de Teresina";
  }
  closeMenu() {
    this.menu = null;
  }

  private nearPoi() {
    const p = this.player;
    return POIS.find((q) => q.kind !== "landmark" && dist(q, p) < (q.kind === "mirante" ? 6 : q.kind === "fuel" ? 8 : 5));
  }
  private territoryNear() {
    return TERRITORIES.find((t) => !this.s.territories.includes(t.id) && dist(t, this.player) < 22);
  }
  private promptText() {
    const p = this.player;
    if (this.onMirante) return "AÇÃO: descer do mirante";
    const q = this.nearPoi();
    if (q) {
      if (q.kind === "mirante") return p.inCar ? "Desça do veículo para subir ao mirante" : "AÇÃO: subir ao mirante";
      return `AÇÃO: ${q.name}`;
    }
    if (p.inCar) return p.inCar.type === "mototaxi" || p.inCar.type === "taxi" ? (this.job ? "AÇÃO: encerrar serviço" : "AÇÃO: fazer corridas") : "";
    if (this.territoryNear() && !this.conquering) return "AÇÃO: desafiar a gangue local";
    const c = this.nearestCar(2.8);
    return c ? `ENTRAR: ${c.driver || c.ai === "traffic" ? "roubar " : ""}${VSPECS[c.type].name}` : "";
  }

  action() {
    if (this.paused) return;
    if (this.dialog.length) return this.advance();
    const p = this.player;
    if (this.onMirante) {
      this.onMirante = false;
      const m = poi("mirante");
      p.x = m.x;
      p.z = m.z;
      p.y = 0;
      return;
    }
    const q = this.nearPoi();
    if (q) return this.useShop(q);
    if (p.inCar && (p.inCar.type === "mototaxi" || p.inCar.type === "taxi")) {
      if (this.job) {
        this.job = null;
        this.toast("Serviço encerrado");
      } else this.startJob("mototaxi");
      return;
    }
    const t = this.territoryNear();
    if (t && !p.inCar && !this.conquering) {
      this.conquering = t.id;
      for (let i = 0; i < t.n; i++) this.spawnFighter({ x: t.x + Math.cos(i * 1.9) * 9, z: t.z + Math.sin(i * 1.9) * 9 }, "gang", i % 2 === 0, { territory: t.id, hostile: true });
      this.toast(`Guerra de território: ${t.name}`);
    }
  }

  private pay(v: number) {
    if (this.s.money < v) {
      this.toast(`Faltam R$ ${v - this.s.money}`);
      return false;
    }
    this.s.money -= v;
    this.audio.coin();
    return true;
  }

  private useShop(q: Poi) {
    const s = this.s, p = this.player;
    const open = (title: string, items: MenuItem[]) => (this.menu = { title, items });
    const again = () => this.useShop(q);
    const item = (label: string, price: number, run: () => void, detail?: string, disabled = false): MenuItem => ({
      label, detail: detail ?? `R$ ${price}`, disabled: disabled || s.money < price,
      run: () => { if (this.pay(price)) { run(); this.persist(); again(); } },
    });
    if (q.kind === "mirante") {
      if (p.inCar) return this.toast("Desça do veículo primeiro");
      this.onMirante = true;
      p.y = 76.5;
      p.x = q.x;
      p.z = q.z;
      this.camPitch = 0.25;
      return this.toast("Mirante da Ponte Estaiada: Teresina inteira aos seus pés. Arraste para olhar.", 5);
    }
    if (q.kind === "food") {
      const eat = (n: string, price: number, hp: number) => item(n, price, () => { s.health = Math.min(100, s.health + hp); this.toast(`${n}: que delícia!`); });
      open(q.name, [
        eat("Maria Isabel com paçoca", 18, 60),
        eat("Panelada", 22, 80),
        eat("Cajuína gelada", 6, 15),
        item("Marmita para viagem", 20, () => s.food++, `R$ 20 · você tem ${s.food}`),
        { label: "Fazer entregas de comida", detail: "serviço pago", disabled: !!this.job, run: () => { this.menu = null; this.startJob("entrega"); } },
      ]);
    } else if (q.kind === "guns") {
      open(q.name, [
        item("Pistola + 48 balas", 450, () => { s.hasGun.push("pistola"); s.weapons.pistola += 48; this.weapon = "pistola"; }, undefined, s.hasGun.includes("pistola")),
        item("Munição de pistola (24)", 80, () => (s.weapons.pistola += 24), undefined, !s.hasGun.includes("pistola")),
        item("Submetralhadora + 120 balas", 2200, () => { s.hasGun.push("smg"); s.weapons.smg += 120; this.weapon = "smg"; }, undefined, s.hasGun.includes("smg")),
        item("Munição de SMG (60)", 220, () => (s.weapons.smg += 60), undefined, !s.hasGun.includes("smg")),
      ]);
    } else if (q.kind === "clothes") {
      const wear = (label: string, patch: Partial<Look>) => item(label, 45, () => { s.outfit = { ...s.outfit, ...patch }; p.human.build(s.outfit); });
      open(q.name, [
        wear("Camisa vermelha", { shirt: 0xc62828 }),
        wear("Camisa amarela", { shirt: 0xfbc02d }),
        wear("Camisa branca", { shirt: 0xf5f5f5 }),
        wear("Camisa preta", { shirt: 0x1d1d1d }),
        wear("Calça jeans escura", { pants: 0x1a2744 }),
        wear("Bermuda cáqui", { pants: 0x9c8a62 }),
        wear("Boné verde", { cap: 0x2e7d32 }),
        wear("Sem boné", { cap: undefined }),
        wear("Cabelo descolorido", { hair: 0xe8cf7a }),
        wear("Cabelo preto", { hair: 0x0d0d0d }),
      ]);
    } else if (q.kind === "fuel") {
      const c = p.inCar;
      const cost = c ? Math.ceil((100 - c.fuel) * 0.8) : 0;
      open(q.name, [
        c ? item("Encher o tanque", cost, () => (c.fuel = 100), `R$ ${cost} · tanque ${Math.round(c.fuel)}%`, c.fuel > 99) : { label: "Encher o tanque", detail: "venha com um veículo", disabled: true, run: () => {} },
        item("Água mineral", 4, () => (s.health = Math.min(100, s.health + 8))),
      ]);
    } else if (q.kind === "garage") {
      const c = p.inCar;
      const items: MenuItem[] = [];
      if (c) {
        items.push(item("Consertar veículo", 90, () => (c.hp = VSPECS[c.type].hp)));
        items.push(item("Pintura nova (despista a polícia)", 150, () => {
          c.color = PAINTS[(PAINTS.indexOf(c.color) + 1) % PAINTS.length];
          const m = vehicleMesh(c.type, c.color);
          c.mesh.geometry = m.geometry;
          this.clearWanted();
        }, this.stars > 2 ? "polícia perto demais (3+ estrelas)" : "R$ 150", this.stars > 2));
      } else items.push({ label: "Traga um veículo para consertar ou pintar", disabled: true, run: () => {} });
      open(q.name, items);
    } else {
      const owned = q.kind === "home" || s.owned.includes(q.id);
      if (!owned) {
        open(q.name, [item("Comprar imóvel", q.price!, () => s.owned.push(q.id), `R$ ${q.price} · rende R$ ${q.income}/dia`)]);
        return;
      }
      const c = p.inCar;
      open(q.name, [
        { label: "Dormir até de manhã (salva o jogo)", detail: "recupera a vida", disabled: this.stars > 0, run: () => { if (s.hour >= 6) this.newDay(); s.hour = 7; s.health = 100; this.persist(); this.menu = null; this.toast("Jogo salvo. Bom dia, Teresina!"); } },
        { label: "Salvar agora", run: () => { this.persist(); this.menu = null; this.toast("Jogo salvo"); } },
        { label: c?.owned ? "Este veículo já está na sua garagem" : "Guardar este veículo na garagem", detail: `${s.garage.length}/4 vagas`, disabled: !c || c.owned || s.garage.length >= 4, run: () => { s.garage.push({ type: c!.type, color: c!.color }); c!.owned = true; this.persist(); this.toast("Veículo guardado: ele será seu mesmo após fechar o jogo"); this.menu = null; } },
        ...s.garage.map((v, i): MenuItem => ({ label: `Retirar: ${VSPECS[v.type].name}`, detail: "traz para a porta", disabled: this.stars > 0 || !!p.inCar, run: () => {
          for (const old of this.traffic.cars.filter((o) => o.owned && o.type === v.type && o.color === v.color)) { this.traffic.remove(old); break; }
          const car = this.addCar(v.type, v.color, { x: p.x + 4, z: p.z + 1 }, Math.PI / 2);
          car.owned = true;
          this.menu = null;
          this.toast(`Veículo ${i + 1} na porta`);
        } })),
      ]);
    }
  }

  private newDay() {
    this.s.day++;
    const income = this.s.owned.reduce((a, id) => a + (poi(id).income || 0), 0) + this.s.territories.length * 180;
    if (income) {
      this.s.money += income;
      this.toast(`Renda do dia: R$ ${income}`, 4);
      this.audio.coin();
    }
  }

  // ─────────────── serviços (mototáxi / entrega) ───────────────
  private startJob(kind: "mototaxi" | "entrega") {
    const pick = () => {
      const options = JOB_SPOTS.map(([name, lat, lon]) => ({ name, ...this.geoOf(lat, lon) })).filter((o) => dist(o, this.player) > 120 && dist(o, this.player) < 1200);
      return options[Math.floor(Math.random() * options.length)];
    };
    const o = pick();
    const at = this.curbSpot(o);
    const d = dist(this.player, at);
    this.job = { kind, stage: kind === "entrega" ? 1 : 0, at, name: o.name, pay: Math.round(20 + d * (kind === "entrega" ? 0.09 : 0.06)), t: 30 + d / 6 };
    this.toast(kind === "entrega" ? `Entrega para ${o.name}` : `Passageiro chamando: ${o.name}`);
  }
  private geoOf(lat: number, lon: number): V2 {
    return { x: (lon + 42.782) * 110900 * 0.3, z: -(lat + 5.09) * 110570 * 0.3 };
  }
  private updateJob(dt: number) {
    const j = this.job;
    if (!j) return;
    const p = this.player;
    if (j.stage === 1 && (j.t -= dt) < 0) {
      this.job = null;
      return this.toast("Tempo esgotado. Serviço perdido.");
    }
    if (dist(p, j.at) < 7 && (!p.inCar || Math.abs(p.inCar.speed) < 6)) {
      if (j.stage === 0) {
        const from = j.at;
        this.startJob("mototaxi");
        this.job!.stage = 1;
        this.job!.pay = Math.round(15 + dist(from, this.job!.at) * 0.08);
        this.toast(`Passageiro a bordo! Destino: ${this.job!.name}`);
      } else {
        this.s.money += j.pay;
        this.s.rep += 1;
        this.audio.coin();
        this.job = null;
        this.toast(`Serviço concluído: + R$ ${j.pay}`);
        if (p.inCar && (p.inCar.type === "mototaxi" || p.inCar.type === "taxi") && j.kind === "mototaxi") this.startJob("mototaxi");
      }
    }
  }

  // ─────────────── missões ───────────────
  private nextMission() {
    return this.step < 0 ? STORY[this.s.mission] : undefined;
  }
  private target(): V2 | null {
    const st = this.steps[this.step];
    if (st) {
      if (st.t === "go") return st.at();
      if (st.t === "steal") return this.player.inCar === this.missionCar ? null : (this.missionCar ?? st.at());
      if (st.t === "bring") return this.missionCar && this.player.inCar !== this.missionCar ? this.missionCar : st.to();
      if (st.t === "fight") return this.fighters.find((f) => f.mission && !f.dead) ?? st.at();
    }
    return this.job?.at ?? null;
  }
  private startMission() {
    const m = STORY[this.s.mission];
    this.steps = typeof m.steps === "function" ? m.steps(this.s.choice) : m.steps;
    this.step = -1;
    this.job = null;
    this.toast(`Missão: ${m.title}`, 4);
    this.nextStep();
  }
  private nextStep() {
    this.step++;
    this.timer = null;
    const st = this.steps[this.step];
    if (!st) return this.finishMission();
    if (st.t === "say") this.say(st.lines, () => this.nextStep());
    else if (st.t === "choice") this.choice = st, (this.dialog = [[st.who, st.text]]);
    else if (st.t === "go") this.timer = st.time ?? null;
    else if (st.t === "fight") {
      const c = st.at();
      for (let i = 0; i < st.n; i++) {
        let q = { x: c.x + Math.cos(i * 2.4) * (5 + i), z: c.z + Math.sin(i * 2.4) * (5 + i) };
        if (this.world.blocked(q.x, q.z)) q = this.curbSpot(q);
        this.spawnFighter(q, "gang", !!st.armed && i % 2 === 0, { mission: true });
      }
    } else if (st.t === "steal") {
      const spot = this.curbSpot(st.at());
      this.missionCar = this.addCar(st.car, 0x6d1b1b, spot, spot.h);
    } else if (st.t === "escape") {
      this.heat = st.stars * 40;
      this.stars = st.stars;
      this.evade = 0;
      if (this.onMirante) this.toast("Desça do mirante e fuja!");
    }
  }
  private finishMission() {
    const m = STORY[this.s.mission];
    this.s.money += m.reward;
    this.s.rep += m.rep;
    this.s.mission++;
    this.step = -1;
    this.steps = [];
    this.missionCar = null;
    this.audio.coin();
    this.toast(`MISSÃO CUMPRIDA! + R$ ${m.reward} · reputação +${m.rep}`, 5);
    this.persist();
  }
  private failMission(reason: string) {
    if (this.step < 0) return;
    this.step = -1;
    this.steps = [];
    this.timer = null;
    for (const f of this.fighters.filter((f) => f.mission)) this.removeFighter(f);
    if (this.missionCar && this.player.inCar !== this.missionCar) this.traffic.remove(this.missionCar);
    this.missionCar = null;
    this.toast(`MISSÃO FRACASSADA: ${reason}. Volte ao marcador azul.`, 5);
  }
  private updateMission(dt: number) {
    const p = this.player;
    if (this.step < 0) {
      const m = this.nextMission();
      if (m && !this.dialog.length && dist(p, m.at()) < 4.5 && !this.stars && this.startArmed && !this.onMirante) {
        this.startArmed = false;
        this.startMission();
      }
      if (m && dist(p, m.at()) > 9) this.startArmed = true;
      return;
    }
    const st = this.steps[this.step];
    if (this.timer !== null && (this.timer -= dt) <= 0) return this.failMission("tempo esgotado");
    if (this.missionCar && this.missionCar.hp <= 0) return this.failMission("o veículo foi destruído");
    if (st.t === "go") {
      const t = st.at();
      const ok = st.need === "moto" ? p.inCar && VSPECS[p.inCar.type].moto : st.need === "car" ? !!p.inCar : st.foot ? !p.inCar : true;
      if (ok && dist(p, t) < (st.r ?? 8) && (!st.foot || st.r === undefined || this.onMirante)) this.nextStep();
    } else if (st.t === "fight") {
      if (!this.fighters.some((f) => f.mission && !f.dead)) this.nextStep();
    } else if (st.t === "steal") {
      if (p.inCar && p.inCar === this.missionCar) this.nextStep();
    } else if (st.t === "bring") {
      if (p.inCar === this.missionCar && dist(p, st.to()) < 12 && Math.abs(p.inCar!.speed) < 5) this.nextStep();
    } else if (st.t === "escape") {
      if (this.stars === 0 && !this.onMirante) this.nextStep();
    }
  }
  private startArmed = true;

  private say(lines: Line[], done: () => void) {
    this.dialog = [...lines];
    this.dialogDone = done;
  }
  advance() {
    if (this.choice) return;
    this.dialog.shift();
    if (!this.dialog.length) {
      const d = this.dialogDone;
      this.dialogDone = null;
      d?.();
    }
  }
  choose(i: number) {
    if (!this.choice) return;
    this.s.choice = this.choice.options[i][1];
    if (this.s.choice === "valdir") this.s.money += 20000;
    else this.s.rep += 10;
    this.choice = null;
    this.dialog = [];
    this.nextStep();
  }

  // ─────────────── combate e polícia ───────────────
  private spawnFighter(p: V2, kind: "gang" | "cop", armed: boolean, extra: Partial<Fighter> = {}) {
    const i = this.fighters.length;
    const look: Look = kind === "cop"
      ? { skin: 0xa86f4b, shirt: 0x6d6552, pants: 0x4a4536, hair: 0x111111, cap: 0x2b2a22, shoes: 0x111111 }
      : { skin: [0x8d5a3b, 0xb97a56, 0x6e442d][i % 3], shirt: [0x7b1010, 0x161616][i % 2], pants: 0x2b2b2b, hair: 0x111111, cap: i % 2 ? 0x7b1010 : undefined };
    const human = new Human(look);
    this.scene.add(human.root);
    human.root.position.set(p.x, 0, p.z);
    this.fighters.push({ x: p.x, z: p.z, h: 0, hp: kind === "cop" ? 80 : 60, armed, kind, human, cd: 1 + Math.random(), dead: 0, hostile: kind === "cop", ...extra });
  }
  private removeFighter(f: Fighter) {
    this.scene.remove(f.human.root);
    this.fighters.splice(this.fighters.indexOf(f), 1);
  }

  crime(points: number) {
    this.heat = Math.min(200, this.heat + points);
    const stars = this.heat < 20 ? 0 : Math.min(5, 1 + Math.floor((this.heat - 20) / 40));
    if (stars > this.stars) {
      this.stars = stars;
      this.toast("A polícia está atrás de você!", 2);
    }
    this.evade = 0;
  }
  private clearWanted() {
    this.heat = 0;
    this.stars = 0;
    this.evade = 0;
    for (const c of this.cops) this.scene.remove(c.mesh);
    this.cops = [];
    for (const f of this.fighters.filter((f) => f.kind === "cop" && !f.dead)) this.removeFighter(f);
  }

  private hurt(d: number) {
    this.s.health -= this.player.inCar ? d * 0.45 : d;
    this.hurtT = 0;
    if (this.s.health <= 0) this.respawn("Você apagou e acordou no hospital. Conta: R$ 80", 80, "você caiu");
  }
  private respawn(msg: string, cost: number, why: string) {
    const p = this.player;
    this.failMission(why);
    if (p.inCar) {
      p.inCar.speed = 0;
      if (VSPECS[p.inCar.type].moto) clearDriver(p.inCar);
      p.inCar = null;
      this.scene.add(p.human.root);
    }
    this.clearWanted();
    for (const f of [...this.fighters]) this.removeFighter(f);
    this.conquering = null;
    this.job = null;
    this.onMirante = false;
    this.s.health = 100;
    this.s.money = Math.max(0, this.s.money - cost);
    const home = poi("casa");
    p.x = home.x;
    p.z = home.z;
    p.y = 0;
    this.safe = { x: p.x, z: p.z };
    this.world.update(p.x, p.z, QUALITY[this.quality].radius, 99);
    this.toast(msg, 5);
  }

  attack() {
    if (this.paused || this.attackCd > 0 || this.dialog.length || this.menu) return;
    const p = this.player;
    if (p.inCar && this.weapon === "punho") return;
    if (this.onMirante) return;
    const gun = this.weapon !== "punho";
    if (gun) {
      const w = this.weapon as "pistola" | "smg";
      if (this.s.weapons[w] <= 0) {
        this.toast("Sem munição");
        this.attackCd = 0.5;
        return;
      }
      this.s.weapons[w]--;
      this.attackCd = w === "smg" ? 0.11 : 0.38;
      this.aimT = 0.6;
      this.audio.shot();
    } else {
      this.attackCd = 0.45;
      this.punchT = 0.35;
    }
    const range = gun ? 45 : 2.2;
    const facing = gun ? this.camYaw + Math.PI : p.h;
    let best: Fighter | Ped | null = null, bs = 1e9;
    const consider = (t: Fighter | Ped, hostile: boolean) => {
      const d = dist(t, p);
      if (d > range) return;
      const a = Math.abs(angDiff(Math.atan2(t.x - p.x, t.z - p.z), facing));
      if (a > (gun ? 0.45 : 1.3)) return;
      const score = d + a * 20 - (hostile ? 15 : 0);
      if (score < bs) (bs = score), (best = t);
    };
    for (const f of this.fighters) if (!f.dead) consider(f, true);
    for (const q of this.traffic.peds) if (q.state !== "dead") consider(q, false);
    const t = best as Fighter | Ped | null;
    if (t) p.h = Math.atan2(t.x - p.x, t.z - p.z);
    else if (gun) p.h = facing;
    if (gun) {
      const end = t ? new THREE.Vector3(t.x, 1.3, t.z) : new THREE.Vector3(p.x + Math.sin(p.h) * 30, 1.3, p.z + Math.cos(p.h) * 30);
      this.tracer(new THREE.Vector3(p.x + Math.sin(p.h) * 0.6, 1.35, p.z + Math.cos(p.h) * 0.6), end);
      this.traffic.scare(p.x, p.z, 45);
      if (this.traffic.peds.some((q) => q.state !== "dead" && dist(q, p) < 45)) this.crime(this.weapon === "smg" ? 3 : 8);
    }
    if (!t) return;
    const dmg = gun ? (this.weapon === "smg" ? 18 : 34) : 22;
    if (!gun) this.audio.punch();
    if ("hp" in t) {
      t.hp -= dmg;
      t.hostile = true;
      t.x += Math.sin(p.h) * 0.4;
      t.z += Math.cos(p.h) * 0.4;
      if (t.kind === "cop") this.crime(gun ? 45 : 25);
      if (t.hp <= 0 && !t.dead) {
        t.dead = 0.01;
        if (t.kind === "gang") {
          this.s.money += 15 + Math.floor(Math.random() * 40);
          this.s.rep += 1;
        }
      }
    } else {
      t.state = "dead";
      t.timer = 12;
      this.crime(gun ? 45 : 22);
      this.traffic.scare(t.x, t.z, 20);
      this.s.rep = Math.max(0, this.s.rep - 1);
    }
  }
  private tracer(a: THREE.Vector3, b: THREE.Vector3) {
    const l = new THREE.Line(new THREE.BufferGeometry().setFromPoints([a, b]), new THREE.LineBasicMaterial({ color: 0xffe082 }));
    this.scene.add(l);
    this.tracers.push({ l, t: 0.07 });
  }

  private updateCombat(dt: number) {
    const p = this.player;
    for (const f of [...this.fighters]) {
      let pose: Pose = "idle";
      if (f.dead) {
        f.dead += dt;
        pose = "dead";
        if (f.dead > 9) {
          this.removeFighter(f);
          continue;
        }
      } else {
        const d = dist(f, p);
        const a = Math.atan2(p.x - f.x, p.z - f.z);
        if (f.kind === "gang" && !f.hostile && d < (this.weapon !== "punho" ? 24 : 14)) f.hostile = true;
        if (f.hostile && d < 70 && !this.onMirante) {
          f.h = a;
          f.cd -= dt;
          const shoots = f.armed && (f.kind === "gang" || this.stars >= 3);
          const reach = shoots ? 16 : p.inCar ? 3 : 1.5;
          if (d > reach) {
            f.x += Math.sin(a) * 4.2 * dt;
            f.z += Math.cos(a) * 4.2 * dt;
            this.world.collide(f, 0.35);
            pose = "run";
          } else if (shoots) {
            pose = "aim";
            if (f.cd <= 0) {
              f.cd = 0.9 + Math.random();
              this.audio.shot();
              this.tracer(new THREE.Vector3(f.x, 1.35, f.z), new THREE.Vector3(p.x, 1.1, p.z));
              if (Math.random() < 0.55 - d / 60) this.hurt(9);
            }
          } else {
            pose = f.cd < 0.3 ? "punch" : "idle";
            if (f.cd <= 0) {
              f.cd = 1;
              if (f.kind === "gang" || this.stars >= 2) {
                this.audio.punch();
                this.hurt(8);
              }
            }
          }
        }
        if (d > 200 && !f.mission) {
          this.removeFighter(f);
          continue;
        }
      }
      f.human.root.position.set(f.x, 0, f.z);
      f.human.root.rotation.y = f.h;
      f.human.animate(pose, dt);
    }
    if (this.conquering && !this.fighters.some((f) => f.territory === this.conquering && !f.dead)) {
      const t = TERRITORIES.find((t) => t.id === this.conquering)!;
      this.s.territories.push(t.id);
      this.s.rep += 12;
      this.s.money += 500;
      this.conquering = null;
      this.audio.coin();
      this.toast(`Território conquistado: ${t.name}! + R$ 500 e R$ 180 por dia`, 5);
      this.persist();
    } else if (this.conquering) {
      const t = TERRITORIES.find((t) => t.id === this.conquering)!;
      if (dist(t, p) > 90) {
        for (const f of this.fighters.filter((f) => f.territory === t.id)) this.removeFighter(f);
        this.conquering = null;
        this.toast("Você abandonou a disputa");
      }
    }
  }

  private updatePolice(dt: number) {
    const p = this.player;
    if (!this.stars) {
      this.heat = Math.max(0, this.heat - dt * 1.5);
      for (const c of [...this.cops]) {
        this.scene.remove(c.mesh);
        this.cops.splice(this.cops.indexOf(c), 1);
      }
      return;
    }
    const want = Math.min(4, this.stars);
    if (this.cops.length < want && this.evade < 2 && Math.random() < dt * 0.5) {
      const c = this.traffic.spawnCar(p.x, p.z, 110, 200, "viatura");
      if (c) {
        this.traffic.cars.splice(this.traffic.cars.indexOf(c), 1);
        c.ai = "chase";
        c.to = -1;
        c.keep = true;
        this.cops.push(c);
      }
    }
    // viaturas usam a mesma IA do trânsito
    let nearest = 1e9;
    for (const c of this.cops) {
      const d = dist(c, p);
      nearest = Math.min(nearest, d);
      if (d > 320) {
        this.scene.remove(c.mesh);
        this.cops.splice(this.cops.indexOf(c), 1);
        continue;
      }
      if (c.ai === "chase" && d < 15 && !p.inCar && Math.abs(c.speed) < 9) {
        c.ai = "parked";
        c.speed = 0;
        for (const side of [-1.8, 1.8]) this.spawnFighter({ x: c.x + Math.cos(c.h) * side, z: c.z - Math.sin(c.h) * side }, "cop", true);
      } else if (c.ai === "parked" && (p.inCar || d > 40)) {
        c.ai = "chase";
        c.to = -1;
      }
      // colisão com o veículo do jogador
      if (p.inCar && d < 3.2) {
        c.speed *= 0.6;
        if (Math.abs(p.inCar.speed) > 8) {
          p.inCar.hp -= 4 * dt * 10;
          this.hurt(2 * dt * 10);
        }
      }
    }
    for (const f of this.fighters) if (f.kind === "cop" && !f.dead) nearest = Math.min(nearest, dist(f, p));
    const caught = p.inCar
      ? Math.abs(p.inCar.speed) < 2 && this.cops.some((c) => dist(c, p) < 6)
      : !this.onMirante && this.fighters.some((f) => f.kind === "cop" && !f.dead && dist(f, p) < 2);
    this.bustT = caught ? this.bustT + dt : Math.max(0, this.bustT - dt);
    if (this.bustT > 2.2) {
      this.bustT = 0;
      const fine = 100 * this.stars;
      this.weapon = "punho";
      this.s.weapons = { pistola: 0, smg: 0 };
      return this.respawn(`PRESO! Fiança de R$ ${fine} e munição apreendida.`, fine, "você foi preso");
    }
    this.evade = nearest > 75 ? this.evade + dt : 0;
    if (this.evade > 7 + this.stars * 3) {
      this.clearWanted();
      this.toast("Você despistou a polícia");
    }
  }

  // ─────────────── movimento ───────────────
  private axis() {
    const k = this.keys;
    let x = this.input.mx, y = this.input.my;
    if (k.has("a") || k.has("arrowleft")) x -= 1;
    if (k.has("d") || k.has("arrowright")) x += 1;
    if (k.has("w") || k.has("arrowup")) y += 1;
    if (k.has("s") || k.has("arrowdown")) y -= 1;
    return { x: Math.max(-1, Math.min(1, x)), y: Math.max(-1, Math.min(1, y)) };
  }

  private updateFoot(dt: number) {
    const p = this.player;
    const a = this.axis();
    const mag = Math.min(1, Math.hypot(a.x, a.y));
    const run = this.input.run || this.keys.has("shift");
    const speed = mag > 0.1 ? (run ? 7 : mag > 0.6 ? 3.6 : 1.8) : 0;
    if (speed) {
      // direção relativa à câmera
      p.h = this.camYaw + Math.PI - Math.atan2(a.x, a.y);
      const nx = p.x + Math.sin(p.h) * speed * dt, nz = p.z + Math.cos(p.h) * speed * dt;
      if (this.onMirante) {
        const m = poi("mirante");
        if (Math.hypot(nx - m.x, nz - m.z) < 0.9) (p.x = nx), (p.z = nz);
      } else {
        const q = { x: nx, z: nz };
        this.world.collide(q, 0.4);
        for (const c of this.traffic.cars) {
          const fx = Math.sin(c.h), fz = Math.cos(c.h), L = VSPECS[c.type].len / 2 - VSPECS[c.type].wid / 2;
          for (const o of L > 0.3 ? [-L, 0, L] : [0]) {
            const dx = q.x - (c.x + fx * o), dz = q.z - (c.z + fz * o), d = Math.hypot(dx, dz), r = VSPECS[c.type].wid / 2 + 0.3;
            if (d < r && d > 0.01) (q.x += (dx / d) * (r - d)), (q.z += (dz / d) * (r - d));
          }
        }
        if (this.world.inWater(q.x, q.z)) this.toast("A correnteza é forte demais. Use uma ponte.", 1.5);
        else (p.x = q.x), (p.z = q.z);
      }
    }
    if (!this.onMirante) {
      this.jumpV -= 14 * dt;
      p.y = Math.max(0, p.y + this.jumpV * dt);
      if (p.y === 0) this.jumpV = 0;
    }
    this.punchT -= dt;
    this.aimT -= dt;
    const pose: Pose = this.punchT > 0 ? "punch" : this.aimT > 0 ? "aim" : speed > 4 ? "run" : speed ? "walk" : "idle";
    p.human.animate(pose, dt, speed);
    p.human.root.position.set(p.x, p.y, p.z);
    const r = p.human.root.rotation;
    r.y += angDiff(p.h, r.y) * Math.min(1, dt * 14);
  }

  private updateDrive(dt: number) {
    const p = this.player, c = p.inCar!, S = VSPECS[c.type];
    const a = this.axis();
    const k = this.keys;
    const gas = this.input.gas || k.has("w") || k.has("arrowup");
    const brake = this.input.brake || k.has("s") || k.has("arrowdown");
    const hand = this.input.hand || k.has(" ");
    const broken = c.hp <= 0 || c.fuel <= 0;
    const road = this.world.onRoad(c.x, c.z);
    const max = S.max * (road ? 1 : 0.55) * (c.hp < S.hp * 0.3 ? 0.6 : 1);
    if (gas && !broken) c.speed += (c.speed < 0 ? 24 : S.acc * (1 - Math.max(0, c.speed) / max)) * dt;
    if (brake) c.speed -= (c.speed > 0.5 ? 24 : broken ? 0 : S.acc * 0.6) * dt;
    if (!gas && !brake) c.speed -= Math.sign(c.speed) * Math.min(Math.abs(c.speed), 3 * dt);
    if (hand) c.speed -= Math.sign(c.speed) * Math.min(Math.abs(c.speed), 18 * dt);
    if (c.speed > max) c.speed -= 14 * dt;
    c.speed = Math.max(-8, c.speed);
    const grip = this.rain > 0.3 ? 0.75 : 1;
    const steer = a.x;
    const sp = Math.abs(c.speed);
    const turn = S.turn * Math.min(1, sp / 7) * (1 - Math.min(0.55, sp / 80)) * (hand ? 1.5 : 1) * grip;
    c.h -= steer * turn * dt * Math.sign(c.speed || 1);
    const nx = c.x + Math.sin(c.h) * c.speed * dt, nz = c.z + Math.cos(c.h) * c.speed * dt;
    // guarda-corpo: quem está numa ponte não cai no rio
    if (this.world.inWater(nx, nz) && road && riverDist(c.x, c.z) < 1) this.impact(c, sp);
    else {
      c.x = nx;
      c.z = nz;
    }
    c.fuel = Math.max(0, c.fuel - sp * dt * 0.018);
    if (c.fuel <= 0 && gas) this.toast("Sem combustível! Procure um posto ou outro veículo.", 2);

    // colisão com construções (frente e traseira)
    const half = S.len / 2 - S.wid / 2;
    for (const o of [half, -half]) {
      const fx = Math.sin(c.h) * o, fz = Math.cos(c.h) * o;
      const q = { x: c.x + fx, z: c.z + fz };
      const hit = this.world.collide(q, S.wid / 2);
      if (hit) {
        c.x += hit.x;
        c.z += hit.z;
        this.impact(c, sp);
        break;
      }
    }
    // outros veículos
    for (const o of this.traffic.cars.concat(this.cops)) {
      if (o === c) continue;
      const dx = c.x - o.x, dz = c.z - o.z, d = Math.hypot(dx, dz);
      const r = (VSPECS[o.type].wid + S.wid) / 2 + 0.6;
      if (d < r && d > 0.01) {
        const push = (r - d) / 2;
        c.x += (dx / d) * push;
        c.z += (dz / d) * push;
        o.x -= (dx / d) * push;
        o.z -= (dz / d) * push;
        o.mesh.position.set(o.x, 0, o.z);
        if (sp > 6) {
          o.hp -= sp;
          o.speed = 0;
          o.stuck = 0;
          if (o.ai === "traffic") this.audio.horn();
        }
        this.impact(c, sp);
      }
    }
    // pedestres e combatentes
    if (sp > 4) {
      for (const q of this.traffic.peds)
        if (q.state !== "dead" && Math.hypot(q.x - c.x, q.z - c.z) < S.wid / 2 + 0.7) {
          q.state = "dead";
          q.timer = 12;
          this.audio.punch();
          this.crime(30);
          this.traffic.scare(q.x, q.z, 18);
          this.s.rep = Math.max(0, this.s.rep - 1);
        }
      for (const f of this.fighters)
        if (!f.dead && Math.hypot(f.x - c.x, f.z - c.z) < S.wid / 2 + 0.7) {
          f.dead = 0.01;
          this.audio.punch();
          if (f.kind === "cop") this.crime(50);
        }
    }
    if (this.world.inWater(c.x, c.z)) {
      const lost = c;
      p.x = this.safe.x;
      p.z = this.safe.z;
      p.inCar = null;
      clearDriver(lost);
      this.traffic.remove(lost);
      this.scene.add(p.human.root);
      this.toast("O veículo afundou no rio!", 4);
      this.hurt(15);
      return;
    }
    p.x = c.x;
    p.z = c.z;
    p.h = c.h;
    c.mesh.position.set(c.x, 0, c.z);
    c.mesh.rotation.y = c.h;
    c.mesh.rotation.z = S.moto ? steer * Math.min(0.35, sp / 50) : 0;
    c.driver?.animate("ride", dt);
  }
  private crashCd = 0;
  private impact(c: Car, sp: number) {
    if (sp > 5 && this.crashCd <= 0) {
      this.crashCd = 0.6;
      c.hp -= sp * 0.9;
      this.audio.crash(sp / 30);
      if (sp > 18) this.hurt((sp - 14) * (VSPECS[c.type].moto ? 1.4 : 0.5));
      if (c.hp <= 0) this.toast("Veículo destruído! Desça e procure outro.", 4);
    }
    c.speed *= -0.25;
  }

  // ─────────────── câmera, ambiente e loop ───────────────
  private updateCamera(dt: number) {
    const p = this.player, c = p.inCar;
    this.camIdle += dt;
    if (c && this.camIdle > 1.4 && Math.abs(c.speed) > 2) {
      const want = c.h + Math.PI + (c.speed < -2 ? Math.PI : 0);
      this.camYaw += angDiff(want, this.camYaw) * Math.min(1, dt * 3);
      this.camPitch += (0.24 - this.camPitch) * Math.min(1, dt * 1.5);
    }
    const big = c && VSPECS[c.type].len > 6;
    let d = this.onMirante ? 9 : c ? (big ? 15 : 8.5) : 5;
    const ty = p.y + (c ? (big ? 3 : 1.6) : 1.6);
    const dirx = Math.sin(this.camYaw) * Math.cos(this.camPitch), dirz = Math.cos(this.camYaw) * Math.cos(this.camPitch);
    if (!this.onMirante)
      for (let t = 1.5; t <= d; t += 0.8)
        if (this.world.blocked(p.x + dirx * t, p.z + dirz * t) && ty + Math.sin(this.camPitch) * t < 6) {
          d = Math.max(1.6, t - 0.6);
          break;
        }
    const target = new THREE.Vector3(p.x + dirx * d, Math.max(0.5, ty + Math.sin(this.camPitch) * d), p.z + dirz * d);
    this.camera.position.lerp(target, Math.min(1, dt * (c ? 9 : 14)));
    if (this.camera.position.distanceTo(target) > 30) this.camera.position.copy(target);
    this.camera.lookAt(p.x, ty + (this.onMirante ? -1 - this.camPitch * 10 : 0), p.z);
  }

  private updateEnvironment(dt: number) {
    const s = this.s;
    s.hour += dt / 60;
    if (s.hour >= 24) s.hour -= 24;
    if (s.hour >= 6 && s.hour - dt / 60 < 6) this.newDay();
    this.weatherT -= dt;
    if (this.weatherT < 0) {
      this.rainTarget = this.rainTarget ? 0 : 1;
      this.weatherT = this.rainTarget ? 50 + Math.random() * 50 : 150 + Math.random() * 200;
      this.toast(this.rainTarget ? "Vai chover em Teresina! Pista escorregadia." : "A chuva passou. Lá vem o calorão.");
    }
    this.rain += (this.rainTarget - this.rain) * Math.min(1, dt * 0.25);
    const h = s.hour;
    const day = THREE.MathUtils.smoothstep(h, 5.2, 7) * (1 - THREE.MathUtils.smoothstep(h, 17.4, 19));
    const dusk = Math.max(0, 1 - Math.abs(h - 6) / 1.3) + Math.max(0, 1 - Math.abs(h - 18) / 1.3);
    const sky = new THREE.Color(0x0b1330).lerp(new THREE.Color(0x8cc8f2), day).lerp(new THREE.Color(0xf59a5b), Math.min(1, dusk) * 0.65).lerp(new THREE.Color(day > 0.5 ? 0x8a96a3 : 0x161b26), this.rain * 0.8);
    (this.scene.background as THREE.Color).copy(sky);
    const fog = this.scene.fog as THREE.Fog;
    const radius = QUALITY[this.quality].radius;
    fog.color.copy(sky);
    fog.near = this.onMirante ? 350 : radius * 0.55 * (1 - this.rain * 0.4);
    fog.far = this.onMirante ? 1500 : (radius + 140) * (1 - this.rain * 0.25);
    const ang = ((h - 6) / 12) * Math.PI;
    const p = this.player;
    this.sun.position.set(p.x + Math.cos(ang) * 80, 25 + Math.max(0, Math.sin(ang)) * 100, p.z + 45);
    this.sun.target.position.set(p.x, 0, p.z);
    this.sun.color.set(dusk > 0.3 ? 0xffb066 : day > 0.5 ? 0xfff2d6 : 0x8fa8ff);
    this.sun.intensity = 0.25 + day * 2.2 * (1 - this.rain * 0.65);
    this.hemi.intensity = 0.45 + day * 0.95;
    cityMaterial().emissiveIntensity = Math.max(1 - day, this.rain * 0.35) * 0.95;
    this.rainMesh.visible = this.rain > 0.05;
    if (this.rainMesh.visible) {
      this.rainMesh.position.set(this.camera.position.x, this.camera.position.y - 12 - ((this.time * 28) % 6) + 3, this.camera.position.z);
      (this.rainMesh.material as THREE.LineBasicMaterial).opacity = this.rain * 0.55;
    }
    const groups = this.lights[0];
    for (const g of groups) {
      const st = (this.time + g.group * 12) % 24;
      g.m.color.setHex(st < 9 ? 0x00e05a : st < 11 ? 0xffc400 : 0xff1f1f);
    }
  }

  private loop = (now: number) => {
    this.raf = requestAnimationFrame(this.loop);
    const elapsed = Math.min(0.15, (now - this.last) / 1000);
    this.last = now;
    if (elapsed <= 0) return;
    // subpassos: a física não fica em câmera lenta em aparelhos fracos
    const n = Math.ceil(elapsed / 0.05);
    if (!this.paused) for (let i = 0; i < n; i++) this.tick(elapsed / n);
    this.renderer.render(this.scene, this.camera);
  };

  tick(dt: number) {
    const p = this.player;
    const talking = this.dialog.length > 0 || !!this.menu;
    this.attackCd -= dt;
    this.crashCd -= dt;
    if (!talking) {
      this.time += dt;
      if ((this.input.fire || this.keys.has("k")) && this.weapon === "smg") this.attack();
      if (p.inCar) this.updateDrive(dt);
      else this.updateFoot(dt);
      const chase = { x: p.x, z: p.z };
      // viaturas entram temporariamente na atualização do trânsito
      this.traffic.cars.push(...this.cops);
      this.traffic.update(dt, this.time, this.s.hour, p, chase, (f) => f > 0 && this.audio.horn(f * 0.5), this.rain);
      this.traffic.cars = this.traffic.cars.filter((c) => !this.cops.includes(c));
      this.updatePolice(dt);
      this.updateCombat(dt);
      this.updateMission(dt);
      this.updateJob(dt);
      this.updateEnvironment(dt);
      if ((this.hurtT += dt) > 8 && this.s.health < 40) this.s.health += dt * 1.5;
      if (!p.inCar && !this.onMirante && this.world.onRoad(p.x, p.z)) this.safe = { x: p.x, z: p.z };
      else if (p.inCar && this.world.onRoad(p.x, p.z)) this.safe = { x: p.x, z: p.z };
      if ((this.saveT += dt) > 6) {
        this.saveT = 0;
        this.persist();
      }
    }
    for (const t of [...this.tracers])
      if ((t.t -= dt) < 0) {
        this.scene.remove(t.l);
        t.l.geometry.dispose();
        this.tracers.splice(this.tracers.indexOf(t), 1);
      }
    this.updateCamera(dt);
    const radius = QUALITY[this.quality].radius;
    this.world.update(p.x, p.z, this.onMirante ? 720 : radius, 1);
    for (const sign of this.world.signs) sign.visible = this.onMirante;
    for (const l of this.world.labels) l.visible = Math.hypot(l.position.x - p.x, l.position.z - p.z) < (this.onMirante ? 500 : 130);

    const t = this.target();
    this.marker.visible = !!t && !this.onMirante;
    if (t) this.marker.position.set(t.x, 0, t.z);
    const m = this.nextMission();
    this.giverMarker.visible = !!m;
    if (m) {
      const q = m.at();
      this.giverMarker.position.set(q.x, 0, q.z);
    }
    if ((this.gpsT -= dt) <= 0) {
      this.gpsT = 1.5;
      this.updateGps();
    }

    const copNear = this.cops.length ? Math.max(0, 1 - Math.min(...this.cops.map((c) => dist(c, p))) / 120) : 0;
    const bars = ["lanche_dirceu", "lanche_leste", "bar_raul", "lanche_timon", "mercado", "poty"].map((id) => dist(poi(id), p));
    const car = p.inCar;
    this.audio.frame({
      rpm: car && !talking ? Math.min(1, Math.abs(car.speed) / VSPECS[car.type].max + 0.02) : null,
      siren: talking ? 0 : copNear, rain: this.rain, music: Math.max(0, 1 - Math.min(...bars) / 35), night: this.s.hour > 19 || this.s.hour < 5, t: this.time,
    });

    this.toastT -= dt;
    if ((this.hudT -= dt) <= 0) {
      this.hudT = 0.1;
      this.drawMinimap();
      this.emit();
    }
  }

  emit() {
    const p = this.player, c = p.inCar, st = this.steps[this.step], m = this.nextMission();
    const t = this.target();
    let objective = m ? `${m.title} — fale com ${m.giver} (marcador azul)` : this.step < 0 ? "Cidade livre: explore, trabalhe e conquiste territórios" : "";
    if (st && "text" in st && st.t !== "choice") objective = st.text;
    else if (this.job) objective = this.job.stage === 0 ? `Busque o passageiro: ${this.job.name}` : `${this.job.kind === "entrega" ? "Entregue em" : "Leve até"}: ${this.job.name} (R$ ${this.job.pay})`;
    if (this.conquering) objective = `Derrote a gangue: ${this.fighters.filter((f) => f.territory === this.conquering && !f.dead).length} restantes`;
    const hh = Math.floor(this.s.hour), mm = Math.floor((this.s.hour % 1) * 60);
    const line = this.dialog[0];
    const h: Hud = {
      money: this.s.money, health: Math.max(0, Math.round(this.s.health)), stars: this.stars,
      weapon: this.weapon === "punho" ? "Punhos" : this.weapon === "pistola" ? "Pistola" : "SMG",
      ammo: this.weapon === "punho" ? null : this.s.weapons[this.weapon],
      clock: `${String(hh).padStart(2, "0")}:${String(mm).padStart(2, "0")}`,
      bairro: this.onMirante ? "Mirante da Estaiada" : this.placeName(),
      speed: c ? Math.round(Math.abs(c.speed) * 3.6) : null, fuel: c ? Math.round(c.fuel) : null,
      carName: c ? VSPECS[c.type].name : "", carHp: c ? Math.max(0, Math.round((c.hp / VSPECS[c.type].hp) * 100)) : 0,
      prompt: this.dialog.length || this.menu ? "" : this.promptText(), toast: this.toastT > 0 ? this.toastMsg : "",
      objective, timer: this.timer !== null ? Math.ceil(this.timer) : this.job?.stage === 1 ? Math.ceil(this.job.t) : null,
      dist: t ? Math.round(dist(t, p) / 0.3) : null,
      dialog: line ? { who: line[0], text: line[1], options: this.choice?.options.map((o) => o[0]) } : null,
      menu: this.menu, rep: this.s.rep, inCar: !!c, onMirante: this.onMirante, raining: this.rain > 0.3, ready: true,
    };
    this.listeners.forEach((f) => f(h));
  }
  private placeName() {
    const p = this.player;
    const b = bairroAt(p.x, p.z);
    const lm = ["estaiada", "metalica", "encontro", "potycabana", "pedro2", "mercado", "albertao", "ufpi", "zoo", "lagoas"].map(poi).find((q) => dist(q, p) < 35);
    return lm ? `${lm.name} · ${b.name}` : b.style === "timon" ? `${b.name} · Timon, MA` : b.name;
  }
  get bairros() {
    return BAIRROS;
  }
}
