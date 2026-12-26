// Converte dados do OpenStreetMap (ODbL) no mapa condensado do jogo.
// Uso: node tools/build-map.mjs
import { writeFileSync } from 'node:fs';
const BB = '(-5.160,-42.850,-5.020,-42.712)';
const q = `[out:json][timeout:170];(
way["waterway"="river"]["name"~"Parnaíba|Poti"]${BB};
way["highway"~"^(motorway|trunk|primary|secondary|tertiary)(_link)?$"]${BB};
way["leisure"="park"]["name"~"Potycabana|Cidadania|Lagoas do Norte|Encontro dos Rios|Zoobot|Pedro II|Bandeira",i]${BB};
way["natural"="water"](-5.075,-42.842,-5.050,-42.822);
);out geom;`;
let d;
for (let i = 0; i < 4 && !d; i++) {
  const r = await fetch('https://overpass-api.de/api/interpreter', { method: 'POST', body: new URLSearchParams({ data: q }), headers: { 'User-Agent': 'gta-teresina-dev/1.0' } });
  if (r.ok) d = await r.json(); else { console.log('retry', r.status); await new Promise((s) => setTimeout(s, 20000)); }
}
const S = 0.3, LAT0 = -5.09, LON0 = -42.782;
const P = (g) => [Math.round((g.lon - LON0) * 110900 * S * 10) / 10, Math.round(-(g.lat - LAT0) * 110570 * S * 10) / 10];
const use = new Map();
const hw = d.elements.filter((e) => e.tags?.highway);
for (const w of hw) for (const g of w.geometry) { const k = P(g).join(); use.set(k, (use.get(k) || 0) + 1); }
function rdp(pts, tol) {
  if (pts.length < 3) return pts;
  const [ax, az] = pts[0], [bx, bz] = pts[pts.length - 1];
  let m = 0, mi = 0;
  for (let i = 1; i < pts.length - 1; i++) {
    const [x, z] = pts[i], dx = bx - ax, dz = bz - az, L = dx * dx + dz * dz || 1;
    const t = Math.max(0, Math.min(1, ((x - ax) * dx + (z - az) * dz) / L));
    const e = Math.hypot(x - ax - t * dx, z - az - t * dz);
    if (e > m) { m = e; mi = i; }
  }
  return m > tol ? [...rdp(pts.slice(0, mi + 1), tol).slice(0, -1), ...rdp(pts.slice(mi), tol)] : [pts[0], pts[pts.length - 1]];
}
const names = [''];
const nm = (n = '') => { let i = names.indexOf(n); if (i < 0) i = names.push(n) - 1; return i; };
const roads = [];
for (const w of hw) {
  const t = w.tags, pts = w.geometry.map(P);
  // preserva nós compartilhados (cruzamentos) para o grafo de trânsito
  let out = [], start = 0;
  for (let i = 1; i < pts.length; i++) if (i === pts.length - 1 || use.get(pts[i].join()) > 1) { const s = rdp(pts.slice(start, i + 1), 1.3); out.push(...(out.length ? s.slice(1) : s)); start = i; }
  const cls = /motorway|trunk|primary/.test(t.highway) ? 0 : /secondary/.test(t.highway) ? 1 : 2;
  roads.push([nm(t.name), cls, t.oneway === 'yes' || t.junction === 'roundabout' ? 1 : 0, out.flat()]);
}
const rivers = d.elements.filter((e) => e.tags?.waterway).map((w) => [/Poti/.test(w.tags.name) ? 1 : 0, rdp(w.geometry.map(P), 2.5).flat()]);
const parks = d.elements.filter((e) => e.tags?.leisure).map((w) => [w.tags.name, rdp(w.geometry.map(P), 3).flat()]);
const lakes = d.elements.filter((e) => e.tags?.natural === 'water' && !e.tags.waterway && !/river/.test(e.tags.water || '') && e.geometry.length < 400).map((w) => rdp(w.geometry.map(P), 2).flat());
writeFileSync('src/game/mapdata.json', JSON.stringify({ names, roads, rivers, parks, lakes }));
console.log(roads.length, 'vias', rivers.length, 'rios', parks.map((p) => p[0]), lakes.length, 'lagoas');
