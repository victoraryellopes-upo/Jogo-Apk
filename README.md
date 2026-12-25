# PRIMÓRDIA — Os Quatro Povos (jogo original)

## Arquitetura
- Engine: **Godot 4.4.1**, renderizador Compatibility (Android e Web).
- `game/scripts/`: `main` (montagem), `world` (terreno, vila, vegetação), `player` (movimento, câmera, combate),
  `rig` (animação), `fire`/`firebolt` (efeitos), `dummy`, `npc`, `hud` (interface e toque), `shots` (teste automático).
- `game/assets/`: modelos GLB, texturas e céu.
- `tools/`: scripts Blender que geram personagens (MPFB + animações) e construções.
- `src/`: página web que abre o jogo exportado (`public/game`) e oferece o APK (`public/downloads`).

## Estratégia
- Modelos: humanos gerados com MPFB (CC0), trajes modelados por script; construções próprias; natureza do Poly Haven (CC0).
- Animações: Universal Animation Library da Quaternius (CC0) transferida para o esqueleto + golpes autorais.
- Próximos elementos: um arquivo de efeitos e uma tabela de golpes por elemento.
- Android: joystick e botões próprios com vários dedos.

## Abrir e testar (computador)
1. Baixe o Godot 4.4.1 e importe `game/project.godot`. F5 executa.
2. Teste automático: `godot --headless --path game --fixed-fps 30 -- --shots` (lógica) ou sem `--headless` (salva `shots/`).

## Abrir no editor Godot para Android
Copie a pasta `game/` para o celular, importe `project.godot` no app Godot Editor e toque em executar.

## Exportar
`godot --headless --path game --export-release Web ../public/game/index.html`
`godot --headless --path game --export-release Android ../public/downloads/primordia.apk`
(requer modelos de exportação, JDK 17, SDK Android 34 e as variáveis `GODOT_ANDROID_KEYSTORE_RELEASE_*`).
`tools/dev.keystore` (senha `android`) é só para testes; para publicar, crie uma chave própria.

## Fases
1. Fundação — entregue (com uma prévia de combate de fogo).
2. Combate — inimigos, dano, defesa/contra-ataque completos.
3. Mundo · 4. Elementos · 5. Expansão · 6. Polimento.
