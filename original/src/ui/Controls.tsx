import { useRef, useState, type PointerEvent, type ReactNode } from "react";
import type { Game, Hud } from "../game/game";

function Btn({ label, children, onDown, onUp, className = "" }: { label: string; children: ReactNode; onDown: () => void; onUp?: () => void; className?: string }) {
  return (
    <button
      aria-label={label}
      className={`pointer-events-auto flex touch-none select-none items-center justify-center rounded-full border-2 border-white/40 bg-black/45 font-bold text-white active:bg-amber-500/80 ${className}`}
      onPointerDown={(e) => {
        e.preventDefault();
        e.currentTarget.setPointerCapture(e.pointerId);
        onDown();
      }}
      onPointerUp={onUp}
      onPointerCancel={onUp}
      onLostPointerCapture={onUp}
      onContextMenu={(e) => e.preventDefault()}
    >
      {children}
    </button>
  );
}

function Stick({ game, horizontal }: { game: Game; horizontal: boolean }) {
  const [knob, setKnob] = useState({ x: 0, y: 0 });
  const id = useRef<number | null>(null);
  const move = (e: PointerEvent<HTMLDivElement>) => {
    if (id.current !== e.pointerId) return;
    const r = e.currentTarget.getBoundingClientRect();
    let x = (e.clientX - r.left - r.width / 2) / (r.width * 0.36);
    let y = (e.clientY - r.top - r.height / 2) / (r.height * 0.36);
    const l = Math.hypot(x, y);
    if (l > 1) (x /= l), (y /= l);
    setKnob({ x, y });
    game.input.mx = Math.abs(x) < 0.12 ? 0 : x;
    game.input.my = horizontal ? 0 : -y;
    game.input.run = !horizontal && l > 1.35;
  };
  const end = (e: PointerEvent) => {
    if (id.current !== e.pointerId) return;
    id.current = null;
    setKnob({ x: 0, y: 0 });
    game.input.mx = game.input.my = 0;
    game.input.run = false;
  };
  return (
    <div
      className="pointer-events-auto relative h-36 w-36 touch-none rounded-full border-2 border-white/30 bg-black/30 short:h-28 short:w-28"
      onPointerDown={(e) => {
        id.current = e.pointerId;
        e.currentTarget.setPointerCapture(e.pointerId);
        move(e);
      }}
      onPointerMove={move}
      onPointerUp={end}
      onPointerCancel={end}
    >
      {horizontal && <div className="pointer-events-none absolute inset-0 flex items-center justify-between px-2 text-2xl text-white/60"><span>◀</span><span>▶</span></div>}
      <div
        className="pointer-events-none absolute left-1/2 top-1/2 h-14 w-14 rounded-full bg-white/60 short:h-11 short:w-11"
        style={{ transform: `translate(calc(-50% + ${knob.x * 40}px), calc(-50% + ${knob.y * 40}px))` }}
      />
    </div>
  );
}

export default function Controls({ game, hud }: { game: Game; hud: Hud }) {
  const i = game.input;
  const big = "h-20 w-20 text-sm short:h-16 short:w-16";
  const small = "h-14 w-14 text-[11px] short:h-12 short:w-12";
  return (
    <>
      <div className="pointer-events-none absolute bottom-[max(1rem,env(safe-area-inset-bottom))] left-[max(1rem,env(safe-area-inset-left))]">
        <Stick key={hud.inCar ? "c" : "f"} game={game} horizontal={hud.inCar} />
      </div>
      <div className="pointer-events-none absolute bottom-[max(1rem,env(safe-area-inset-bottom))] right-[max(1rem,env(safe-area-inset-right))] flex flex-col items-end gap-2">
        <div className="flex gap-2">
          <Btn label="Ação" className={small} onDown={() => game.action()}>AÇÃO</Btn>
          <Btn label={hud.inCar ? "Sair do veículo" : "Entrar no veículo"} className={`${small} bg-emerald-800/70`} onDown={() => game.enterExit()}>{hud.inCar ? "SAIR" : "ENTRAR"}</Btn>
        </div>
        {hud.inCar ? (
          <>
            <div className="flex gap-2">
              <Btn label="Buzina" className={small} onDown={() => game.horn()}>BUZINA</Btn>
              <Btn label="Freio de mão" className={small} onDown={() => (i.hand = true)} onUp={() => (i.hand = false)}>DRIFT</Btn>
              {hud.weapon !== "Punhos" && <Btn label="Atirar" className={`${small} bg-red-900/70`} onDown={() => { i.fire = true; game.attack(); }} onUp={() => (i.fire = false)}>TIRO</Btn>}
            </div>
            <div className="flex gap-2">
              <Btn label="Freio e ré" className={big} onDown={() => (i.brake = true)} onUp={() => (i.brake = false)}>FREIO</Btn>
              <Btn label="Acelerar" className={`${big} bg-amber-700/70`} onDown={() => (i.gas = true)} onUp={() => (i.gas = false)}>ACEL.</Btn>
            </div>
          </>
        ) : (
          <>
            <div className="flex gap-2">
              <Btn label="Trocar arma" className={small} onDown={() => game.cycleWeapon()}>ARMA</Btn>
              <Btn label="Pular" className={small} onDown={() => game.jump()}>PULAR</Btn>
            </div>
            <div className="flex gap-2">
              <Btn label="Correr" className={big} onDown={() => (i.run = true)} onUp={() => (i.run = false)}>CORRER</Btn>
              <Btn label="Atacar" className={`${big} bg-red-900/70`} onDown={() => { i.fire = true; game.attack(); }} onUp={() => (i.fire = false)}>{hud.weapon === "Punhos" ? "SOCO" : "TIRO"}</Btn>
            </div>
          </>
        )}
      </div>
    </>
  );
}
