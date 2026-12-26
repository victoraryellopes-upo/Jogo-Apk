import { useEffect, useRef, useState, type PointerEvent } from "react";
import { Game } from "../game/game";
import { POIS, BAIRROS } from "../game/geo";

export default function MapScreen({ game, onClose }: { game: Game; onClose: () => void }) {
  const ref = useRef<HTMLCanvasElement>(null);
  const view = useRef({ cx: 0, cy: 0, z: 0 });
  const ptrs = useRef(new Map<number, { x: number; y: number }>());
  const moved = useRef(0);
  const [, setTick] = useState(0);

  const draw = () => {
    const c = ref.current;
    if (!c) return;
    const g = c.getContext("2d")!;
    const v = view.current;
    g.fillStyle = "#20241d";
    g.fillRect(0, 0, c.width, c.height);
    g.save();
    g.translate(c.width / 2 - v.cx * v.z, c.height / 2 - v.cy * v.z);
    g.scale(v.z, v.z);
    g.drawImage(game.mapCanvas, 0, 0);
    g.restore();
    const scr = (p: { x: number; z: number }) => {
      const [mx, my] = game.toMap(p);
      return [(mx - v.cx) * v.z + c.width / 2, (my - v.cy) * v.z + c.height / 2] as const;
    };
    const text = (s: string, x: number, y: number, size: number, color: string) => {
      g.font = `bold ${size}px Arial`;
      g.textAlign = "center";
      g.lineWidth = 3;
      g.strokeStyle = "rgba(0,0,0,.85)";
      g.strokeText(s, x, y);
      g.fillStyle = color;
      g.fillText(s, x, y);
    };
    if (game.gps.length > 1) {
      g.beginPath();
      game.gps.forEach((p, i) => (i ? g.lineTo(...scr(p)) : g.moveTo(...scr(p))));
      g.strokeStyle = "#d500f9";
      g.lineWidth = 4;
      g.stroke();
    }
    for (const b of BAIRROS) {
      const [x, y] = scr(b);
      text(b.name.toUpperCase(), x, y, v.z > 0.55 ? 13 : 10, b.style === "timon" ? "#ffcc80" : "#ffffff");
    }
    for (const p of POIS) {
      const [x, y] = scr(p);
      g.beginPath();
      g.arc(x, y, p.kind === "landmark" ? 4 : 6, 0, 7);
      g.fillStyle = game.poiColor(p);
      g.fill();
      g.lineWidth = 1.5;
      g.strokeStyle = "#000";
      g.stroke();
      if (v.z > 0.8 || (v.z > 0.4 && ["estaiada", "metalica", "encontro", "albertao", "casa"].includes(p.id))) text(p.name, x, y - 9, 11, "#b2ebf2");
    }
    const [px, py] = scr(game.player);
    g.beginPath();
    g.arc(px, py, 8, 0, 7);
    g.fillStyle = "#ff1744";
    g.fill();
    g.strokeStyle = "#fff";
    g.lineWidth = 3;
    g.stroke();
    text("VOCÊ", px, py + 22, 12, "#ff8a80");
    if (game.waypoint) {
      const [x, y] = scr(game.waypoint);
      text("⚑", x, y, 28, "#e040fb");
    }
  };

  useEffect(() => {
    const c = ref.current!;
    const fit = () => {
      c.width = c.clientWidth;
      c.height = c.clientHeight;
      draw();
    };
    const [mx, my] = game.toMap(game.player);
    view.current = { cx: mx, cy: my, z: Math.max(0.35, Math.min(c.clientWidth, c.clientHeight) / 1100) };
    fit();
    addEventListener("resize", fit);
    return () => removeEventListener("resize", fit);
  });

  const zoom = (f: number) => {
    view.current.z = Math.max(0.15, Math.min(3, view.current.z * f));
    draw();
  };
  const up = (e: PointerEvent) => {
    const tap = ptrs.current.size === 1 && moved.current < 8 && e.type === "pointerup";
    ptrs.current.delete(e.pointerId);
    if (tap) {
      const c = ref.current!, r = c.getBoundingClientRect(), v = view.current;
      const mx = (e.clientX - r.left - c.width / 2) / v.z + v.cx, my = (e.clientY - r.top - c.height / 2) / v.z + v.cy;
      game.setWaypoint(game.fromMap(mx, my));
      // o jogo está pausado no mapa: calcula a rota ao voltar
      draw();
      setTick((t) => t + 0);
    }
  };

  return (
    <div className="absolute inset-0 z-30 bg-neutral-900">
      <canvas
        ref={ref}
        className="h-full w-full touch-none"
        onWheel={(e) => zoom(e.deltaY < 0 ? 1.15 : 0.87)}
        onPointerDown={(e) => {
          e.currentTarget.setPointerCapture(e.pointerId);
          if (!ptrs.current.size) moved.current = 0;
          ptrs.current.set(e.pointerId, { x: e.clientX, y: e.clientY });
        }}
        onPointerMove={(e) => {
          const old = ptrs.current.get(e.pointerId);
          if (!old) return;
          const dx = e.clientX - old.x, dy = e.clientY - old.y;
          moved.current += Math.abs(dx) + Math.abs(dy);
          const other = [...ptrs.current].find(([id]) => id !== e.pointerId)?.[1];
          if (other) {
            const a = Math.hypot(old.x - other.x, old.y - other.y), b = Math.hypot(e.clientX - other.x, e.clientY - other.y);
            moved.current = 99;
            if (a > 10) zoom(b / a);
          } else {
            view.current.cx -= dx / view.current.z;
            view.current.cy -= dy / view.current.z;
          }
          ptrs.current.set(e.pointerId, { x: e.clientX, y: e.clientY });
          draw();
        }}
        onPointerUp={up}
        onPointerCancel={up}
      />
      <div className="absolute left-3 top-3 max-w-[60%] rounded-lg bg-black/70 px-3 py-2 text-xs text-white">
        <b className="text-sm">Mapa de Teresina e Timon</b>
        <div>Toque para marcar o destino no GPS. Arraste e use pinça para zoom.</div>
        <div className="text-white/50">Geografia © colaboradores do OpenStreetMap (ODbL) · escala condensada</div>
      </div>
      <div className="absolute right-3 top-3 flex flex-col gap-2 text-xl font-bold text-white">
        <button className="h-12 w-12 rounded-full bg-red-700" aria-label="Fechar mapa" onClick={onClose}>✕</button>
        <button className="h-12 w-12 rounded-full bg-black/70" aria-label="Aproximar" onClick={() => zoom(1.3)}>＋</button>
        <button className="h-12 w-12 rounded-full bg-black/70" aria-label="Afastar" onClick={() => zoom(0.77)}>－</button>
      </div>
    </div>
  );
}
