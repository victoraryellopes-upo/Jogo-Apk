import { useState } from "react";

const SHOTS: [string, string][] = [
  ["02_vila", "Vale de Aruna"],
  ["03_naia", "Naia"],
  ["04_kael", "Kael"],
  ["05_corrida", "Corrida"],
  ["06_salto", "Salto"],
  ["07_soco_fogo", "Golpe 1: soco de fogo"],
  ["08_segundo_golpe", "Golpe 2: cruzado"],
  ["09_chute_chamas", "Golpe 3: chute de chamas"],
  ["10_concentracao", "Concentração"],
  ["11_rajada", "Rajada carregada"],
  ["12_arco_de_chamas", "Arco de chamas"],
  ["13_guarda", "Guarda"],
  ["14_esquiva", "Esquiva rolando"],
  ["15_mira", "Mira travada"],
  ["16_mestre", "Conversa com o mestre"],
  ["17_controles_toque", "Controles de toque"],
];

const card = "rounded-lg border border-amber-200/20 bg-stone-900/70 p-5";
const h2 = "mb-3 text-xl font-semibold text-amber-200";

export default function App() {
  const [playing, setPlaying] = useState(false);
  const [zoom, setZoom] = useState<string | null>(null);

  if (playing)
    return (
      <div className="fixed inset-0 bg-black">
        <iframe src="game/index.html" title="Primórdia" allow="fullscreen; autoplay" allowFullScreen className="h-full w-full border-0" />
        <button onClick={() => setPlaying(false)} className="absolute bottom-1 left-1/2 -translate-x-1/2 rounded bg-black/60 px-3 py-1 text-xs text-stone-200">
          Sair do jogo
        </button>
      </div>
    );

  return (
    <main className="min-h-screen bg-stone-950 text-stone-200">
      <header className="relative flex min-h-[70vh] items-end overflow-hidden">
        <img src="shots/11_rajada.jpg" alt="Naia lançando uma rajada de fogo" className="absolute inset-0 h-full w-full object-cover" />
        <div className="absolute inset-0 bg-gradient-to-t from-stone-950 via-stone-950/50 to-transparent" />
        <div className="relative mx-auto w-full max-w-5xl px-5 pb-10">
          <h1 className="font-serif text-5xl font-bold text-amber-200 sm:text-7xl">PRIMÓRDIA</h1>
          <p className="mt-1 text-lg">Os Quatro Povos · Fase 1: Vale de Aruna</p>
          <div className="mt-6 flex flex-wrap gap-3">
            <button onClick={() => setPlaying(true)} className="rounded bg-orange-700 px-6 py-3 font-semibold text-white hover:bg-orange-600">
              Jogar no navegador (~100 MB)
            </button>
            <a href="downloads/primordia.apk" download className="rounded border border-amber-200/60 bg-black/40 px-6 py-3 font-semibold hover:bg-black/70">
              Baixar APK Android (83 MB)
            </a>
          </div>
          <p className="mt-3 text-sm text-stone-400">Use Wi‑Fi e deixe o celular deitado.</p>
        </div>
      </header>

      <div className="mx-auto max-w-5xl space-y-6 px-5 py-10">
        <section className="grid gap-5 md:grid-cols-2">
          <div className={card}>
            <h2 className={h2}>Testar no Android</h2>
            <ol className="list-decimal space-y-1 pl-5 text-sm leading-relaxed">
              <li>Toque em “Baixar APK” (celular de 64 bits, Android 5 ou mais novo).</li>
              <li>Abra o arquivo e permita “instalar apps desconhecidos” para o navegador.</li>
              <li>Instale e abra “Primordia”.</li>
              <li>Escolha Naia ou Kael.</li>
              <li>Se ficar lento: II Pausa → Gráficos: Desempenho.</li>
            </ol>
          </div>
          <div className={card}>
            <h2 className={h2}>Controles</h2>
            <p className="text-sm leading-relaxed">
              <b>Toque:</b> lado esquerdo move (empurre até o fim para correr), arraste à direita para girar a câmera. Segure “Pesado” para carregar e “Defesa” para proteger.
              <br />
              <b>Teclado:</b> WASD, Shift, Espaço, J/clique, K/botão direito, Q, F, C, Tab, R, E, Esc.
            </p>
          </div>
          <div className={card}>
            <h2 className={h2}>O que já funciona</h2>
            <ul className="list-disc space-y-1 pl-5 text-sm">
              <li>Andar, correr, saltar, esquivar, defender</li>
              <li>Combo de 3 golpes, rajada carregada, arco em área</li>
              <li>Mira travada e troca de alvo em postes de treino</li>
              <li>2 personagens, 2 NPCs, diálogo, minimapa, pausa</li>
            </ul>
          </div>
          <div className={card}>
            <h2 className={h2}>Ainda não existe</h2>
            <ul className="list-disc space-y-1 pl-5 text-sm">
              <li>Inimigos, dano ao jogador e contra-ataque</li>
              <li>Terra, ar e água; missões e história</li>
              <li>Criador de personagem, inventário, habilidades</li>
              <li>Escalada, natação, montarias, destruição, som</li>
            </ul>
          </div>
        </section>

        <section>
          <h2 className={h2}>Capturas do jogo no Godot 4.4.1</h2>
          <div className="grid grid-cols-2 gap-3 md:grid-cols-3">
            {SHOTS.map(([f, label]) => (
              <button key={f} onClick={() => setZoom(f)} className="overflow-hidden rounded border border-amber-200/20 text-left">
                <img src={`shots/${f}.jpg`} alt={label} loading="lazy" className="aspect-video w-full object-cover" />
                <span className="block px-2 py-1 text-xs">{label}</span>
              </button>
            ))}
          </div>
        </section>

        <footer className="border-t border-stone-800 pt-4 text-xs text-stone-500">
          Obra original. Recursos CC0: MakeHuman/MPFB (corpos), Quaternius (animações base), Poly Haven (texturas, céu, plantas, rochas). Feito com Godot Engine (MIT).
        </footer>
      </div>

      {zoom && (
        <button onClick={() => setZoom(null)} className="fixed inset-0 z-10 flex items-center justify-center bg-black/90 p-3" aria-label="Fechar">
          <img src={`shots/${zoom}.jpg`} alt="" className="max-h-full max-w-full" />
        </button>
      )}
    </main>
  );
}
