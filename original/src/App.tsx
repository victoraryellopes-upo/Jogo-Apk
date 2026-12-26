import { useEffect, useRef, useState } from "react";
import { Game, hasSave, type Hud, type Quality } from "./game/game";
import Controls from "./ui/Controls";
import MapScreen from "./ui/MapScreen";

type Screen = "title" | "loading" | "play";
const QUALITY_NAMES = ["Baixa", "Média", "Alta"];

export default function App() {
  const [screen, setScreen] = useState<Screen>("title");
  const [quality, setQuality] = useState<Quality>(() => (navigator.hardwareConcurrency <= 4 ? 0 : 1));
  const [hud, setHud] = useState<Hud | null>(null);
  const [map, setMap] = useState(false);
  const [pause, setPause] = useState(false);
  const [muted, setMuted] = useState(false);
  const [confirmNew, setConfirmNew] = useState(false);
  const [error, setError] = useState("");
  const canvas = useRef<HTMLCanvasElement>(null);
  const mini = useRef<HTMLCanvasElement>(null);
  const game = useRef<Game | null>(null);
  const drag = useRef(new Map<number, { x: number; y: number }>());
  const fresh = useRef(false);

  const start = (isNew: boolean) => {
    fresh.current = isNew;
    setScreen("loading");
    if (matchMedia("(pointer: coarse)").matches) {
      document.documentElement
        .requestFullscreen?.()
        .then(() => (screenOrientation()?.lock?.("landscape") as Promise<void> | undefined)?.catch(() => {}))
        .catch(() => {});
    }
  };

  useEffect(() => {
    if (screen !== "loading") return;
    const t = setTimeout(() => {
      try {
        const g = new Game(canvas.current!, fresh.current, quality);
        game.current = g;
        g.minimap = mini.current;
        g.subscribe(setHud);
        g.audio.start();
        g.paused = false;
        setScreen("play");
      } catch (e) {
        console.error(e);
        setError("Não foi possível iniciar o 3D. Verifique se o navegador tem WebGL ativado.");
        setScreen("title");
      }
    }, 80);
    return () => clearTimeout(t);
  }, [screen, quality]);

  useEffect(() => () => game.current?.dispose(), []);

  useEffect(() => {
    const g = game.current;
    if (!g) return;
    g.paused = map || pause;
    if (map || pause) {
      g.persist();
      g.audio.suspend();
      Object.assign(g.input, { mx: 0, my: 0, run: false, gas: false, brake: false, hand: false, fire: false });
    } else g.audio.start();
  }, [map, pause]);

  useEffect(() => {
    const vis = () => {
      if (document.hidden && game.current) setPause(true);
    };
    const key = (e: KeyboardEvent) => {
      if (!game.current) return;
      if (e.key.toLowerCase() === "m") setMap((m) => !m);
      if (e.key.toLowerCase() === "i") game.current.openInventory();
      if (e.key === "Escape") {
        setMap(false);
        game.current.closeMenu();
        setPause((p) => !p);
      }
    };
    document.addEventListener("visibilitychange", vis);
    addEventListener("keydown", key);
    return () => {
      document.removeEventListener("visibilitychange", vis);
      removeEventListener("keydown", key);
    };
  }, []);

  const g = game.current;
  const play = screen === "play" && hud && g;

  return (
    <main className="fixed inset-0 select-none overflow-hidden bg-neutral-950 font-sans text-white">
      <canvas
        ref={canvas}
        className="absolute inset-0 h-full w-full touch-none"
        onPointerDown={(e) => {
          e.currentTarget.setPointerCapture(e.pointerId);
          drag.current.set(e.pointerId, { x: e.clientX, y: e.clientY });
        }}
        onPointerMove={(e) => {
          const o = drag.current.get(e.pointerId);
          if (!o) return;
          game.current?.look(e.clientX - o.x, e.clientY - o.y);
          drag.current.set(e.pointerId, { x: e.clientX, y: e.clientY });
        }}
        onPointerUp={(e) => drag.current.delete(e.pointerId)}
        onPointerCancel={(e) => drag.current.delete(e.pointerId)}
      />

      {screen !== "title" && (
        <div className={`pointer-events-none absolute left-[max(.5rem,env(safe-area-inset-left))] top-2 ${screen === "play" ? "" : "invisible"}`}>
          <button className="pointer-events-auto block" aria-label="Abrir mapa" onClick={() => setMap(true)}>
            <canvas ref={mini} width={220} height={220} className="h-32 w-32 rounded-full border-2 border-white/70 shadow-lg short:h-28 short:w-28" />
          </button>
        </div>
      )}

      {play && (
        <>
          {/* status */}
          <div className="pointer-events-none absolute right-[max(.5rem,env(safe-area-inset-right))] top-2 text-right [text-shadow:0_1px_3px_#000]">
            <div className="flex items-center justify-end gap-2">
              <span className="text-sm opacity-90">{hud.clock}{hud.raining ? " 🌧" : ""}</span>
              <span className="text-xl font-black text-emerald-300">R$ {hud.money.toLocaleString("pt-BR")}</span>
            </div>
            <div className="ml-auto mt-1 h-3 w-36 overflow-hidden rounded bg-black/60" aria-label={`Vida ${hud.health}`}>
              <div className={`h-full ${hud.health < 30 ? "bg-red-500" : "bg-lime-500"}`} style={{ width: `${hud.health}%` }} />
            </div>
            <div className="text-lg leading-6 tracking-wider" aria-label={`Procurado ${hud.stars} de 5`}>
              {[1, 2, 3, 4, 5].map((n) => <span key={n} className={n <= hud.stars ? "text-amber-300" : "text-white/25"}>★</span>)}
            </div>
            <div className="text-xs">{hud.weapon}{hud.ammo !== null ? ` · ${hud.ammo}` : ""}</div>
            <div className="pointer-events-auto mt-1 flex justify-end gap-1.5 text-xs font-bold">
              <button className="rounded-md bg-black/60 px-3 py-2" onClick={() => setMap(true)}>MAPA</button>
              <button className="rounded-md bg-black/60 px-3 py-2" onClick={() => g.openInventory()}>MOCHILA</button>
              <button className="rounded-md bg-black/60 px-3 py-2" aria-label="Pausar" onClick={() => setPause(true)}>II</button>
            </div>
          </div>

          {/* objetivo */}
          <div className="pointer-events-none absolute left-1/2 top-2 w-[min(46vw,30rem)] -translate-x-1/2 text-center [text-shadow:0_1px_3px_#000] portrait:top-40 portrait:w-[92vw]">
            <div className="text-xs font-bold uppercase tracking-widest text-amber-300">{hud.bairro}</div>
            <div className="mt-1 rounded-md bg-black/50 px-2 py-1 text-xs sm:text-sm">
              {hud.objective}
              {hud.dist !== null && <span className="ml-2 text-yellow-300">{hud.dist >= 1000 ? `${(hud.dist / 1000).toFixed(1)} km` : `${hud.dist} m`}</span>}
              {hud.timer !== null && <span className="ml-2 font-bold text-red-300">⏱ {hud.timer}s</span>}
            </div>
            {hud.toast && <div role="status" className="mx-auto mt-2 w-fit rounded bg-amber-400 px-3 py-1 text-sm font-bold text-black [text-shadow:none]">{hud.toast}</div>}
          </div>

          {hud.speed !== null && (
            <div className="pointer-events-none absolute bottom-3 left-1/2 -translate-x-1/2 rounded-lg bg-black/55 px-3 py-1 text-center portrait:bottom-64">
              <div className="text-2xl font-black leading-7">{hud.speed} <span className="text-xs font-normal">km/h</span></div>
              <div className="text-[10px] text-white/80">{hud.carName} · ⛽ {hud.fuel}% · 🔧 {hud.carHp}%</div>
            </div>
          )}

          {hud.prompt && (
            <button className="absolute left-1/2 top-[62%] -translate-x-1/2 whitespace-nowrap rounded-full border border-white/50 bg-black/70 px-4 py-2 text-sm font-bold portrait:top-[55%]"
              onClick={() => (hud.prompt.startsWith("ENTRAR") ? g.enterExit() : g.action())}>
              {hud.prompt}
            </button>
          )}

          {!hud.dialog && !hud.menu && !map && !pause && <Controls game={g} hud={hud} />}

          {hud.dialog && (
            <div className="absolute inset-x-0 bottom-0 z-20 p-3" onClick={() => g.advance()}>
              <div className="mx-auto max-w-2xl rounded-xl border border-amber-400/60 bg-black/85 p-4">
                <div className="text-sm font-black text-amber-300">{hud.dialog.who}</div>
                <p className="mt-1 text-base">{hud.dialog.text}</p>
                {hud.dialog.options ? (
                  <div className="mt-3 flex flex-col gap-2">
                    {hud.dialog.options.map((o, i) => (
                      <button key={o} className="rounded-lg bg-amber-500 px-3 py-3 font-bold text-black" onClick={(e) => { e.stopPropagation(); g.choose(i); }}>{o}</button>
                    ))}
                  </div>
                ) : (
                  <div className="mt-2 text-right text-xs text-white/60">Toque para continuar ▶</div>
                )}
              </div>
            </div>
          )}

          {hud.menu && (
            <div className="absolute inset-0 z-20 flex items-center justify-center bg-black/55 p-3">
              <div className="flex max-h-full w-full max-w-md flex-col rounded-xl border border-white/20 bg-neutral-900 p-3">
                <div className="flex items-center justify-between gap-2">
                  <h2 className="font-black text-amber-300">{hud.menu.title}</h2>
                  <button className="rounded bg-red-700 px-3 py-2 text-sm font-bold" onClick={() => g.closeMenu()}>Fechar</button>
                </div>
                <div className="mt-2 flex flex-col gap-1.5 overflow-y-auto">
                  {hud.menu.items.map((it, i) => (
                    <button key={i} disabled={it.disabled} className="flex items-center justify-between gap-3 rounded-lg bg-white/10 px-3 py-2.5 text-left text-sm enabled:active:bg-amber-600 disabled:opacity-45" onClick={() => it.run()}>
                      <span className="font-semibold">{it.label}</span>
                      <span className="shrink-0 text-xs text-emerald-300">{it.detail}</span>
                    </button>
                  ))}
                </div>
              </div>
            </div>
          )}

          {map && <MapScreen game={g} onClose={() => setMap(false)} />}

          {pause && (
            <div className="absolute inset-0 z-40 overflow-y-auto bg-black/85 p-4">
              <div className="mx-auto max-w-md">
                <h2 className="text-2xl font-black text-amber-300">Pausado</h2>
                <div className="mt-3 flex flex-col gap-2">
                  <button className="rounded-lg bg-amber-500 py-3 font-bold text-black" onClick={() => setPause(false)}>Continuar</button>
                  <div className="flex gap-2">
                    {QUALITY_NAMES.map((n, i) => (
                      <button key={n} className={`flex-1 rounded-lg py-2 text-sm ${quality === i ? "bg-emerald-600" : "bg-white/10"}`} onClick={() => { setQuality(i as Quality); g.setQuality(i as Quality); }}>{n}</button>
                    ))}
                  </div>
                  <button className="rounded-lg bg-white/10 py-2" onClick={() => { g.audio.setMuted(!muted); setMuted(!muted); }}>Som: {muted ? "desligado" : "ligado"}</button>
                </div>
                <h3 className="mt-4 font-bold">Controles no teclado</h3>
                <p className="text-sm text-white/70">WASD mover/dirigir · Shift correr · Espaço pular/drift · F entrar e sair · E ação · J soco/tiro (K rajada) · Q arma · H buzina · M mapa · I mochila</p>
                <p className="mt-3 text-sm text-white/70">O progresso é salvo automaticamente neste aparelho.</p>
              </div>
            </div>
          )}
        </>
      )}

      {screen !== "play" && (
        <div className="absolute inset-0 z-50 overflow-y-auto bg-[linear-gradient(180deg,#1b1035_0%,#8a2f3b_55%,#f08a3c_100%)]">
          <div className="mx-auto flex min-h-full max-w-xl flex-col items-center justify-center p-5 text-center">
            <h1 className="text-5xl font-black italic leading-none tracking-tight [text-shadow:4px_4px_0_#000] sm:text-6xl">GTA<br />TERESINA</h1>
            <p className="mt-2 text-sm font-bold uppercase tracking-[.3em] text-amber-200">O crime tem endereço</p>
            {screen === "loading" ? (
              <p className="mt-8 animate-pulse text-lg font-bold">Montando Teresina…</p>
            ) : (
              <>
                <div className="mt-6 flex w-full max-w-xs flex-col gap-2">
                  {hasSave() && <button className="rounded-lg bg-amber-400 py-3 font-black text-black" onClick={() => start(false)}>CONTINUAR</button>}
                  <button className="rounded-lg bg-black/70 py-3 font-black" onClick={() => (hasSave() && !confirmNew ? setConfirmNew(true) : start(true))}>
                    {confirmNew ? "TOQUE DE NOVO: APAGA O SALVO" : "NOVO JOGO"}
                  </button>
                </div>
                <div className="mt-4 text-xs">Gráficos</div>
                <div className="mt-1 flex w-full max-w-xs gap-2">
                  {QUALITY_NAMES.map((n, i) => (
                    <button key={n} className={`flex-1 rounded-md py-2 text-sm font-bold ${quality === i ? "bg-emerald-600" : "bg-black/40"}`} onClick={() => setQuality(i as Quality)}>{n}</button>
                  ))}
                </div>
                {error && <p className="mt-3 rounded bg-red-800 px-3 py-2 text-sm">{error}</p>}
                <p className="mt-5 text-xs text-white/80">Jogue com o celular na horizontal. Personagens e facções são fictícios.<br />Mapa: © colaboradores do OpenStreetMap (ODbL).</p>
              </>
            )}
          </div>
        </div>
      )}
    </main>
  );
}

function screenOrientation() {
  return window.screen.orientation as ScreenOrientation & { lock?: (o: string) => Promise<void> };
}
