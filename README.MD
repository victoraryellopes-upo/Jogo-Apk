# GTA Teresina — Definitive Remaster 2.0 (2.2: desempenho)

Jogo de mundo aberto 3D em Godot 4.8, reconstruído a partir da versão web (Three.js).

## Instalar no Android
1. Baixe [`apk/gta-teresina.apk`](apk/gta-teresina.apk) no celular (botão "Download raw file").
2. Abra o arquivo e permita "instalar de fontes desconhecidas".
3. Se o jogo ficar lento: Pausa → Gráficos → Baixa.

Assinado com chave de depuração: serve para instalar e testar, não para a Play Store.

![Antes e depois da reconstrução da cidade](capturas/cidade2/antes_depois.jpg)

## Desenvolver
Abra a pasta no Godot 4.8. Testes: `-s tests/run.gd` (jogabilidade), `tests/audit.gd` (objetos na pista), `tests/drive.gd` (percurso e trânsito), `tests/perf.gd` (tempo de geração), sempre com `godot --headless --path .`.
Teclado no PC: WASD, Shift, Espaço, F (veículo), E (ação), J (atacar), Q (arma), M (mapa).

[Desempenho 2.2](docs/DESEMPENHO.md) · [Veículos e personagens 2.1](docs/MODELOS_2.1.md) · [Relatório da cidade 2.0](docs/CIDADE_2.0.md) · [Catálogo de recursos e licenças](docs/ASSETS.md) · [Relatório da primeira versão](docs/RELATORIO.md). O projeto anterior está em `original/`.

## Créditos
- Mapa: © colaboradores do OpenStreetMap (ODbL).
- Animações humanoides: Universal Animation Library, Quaternius (CC0).
- Personagens: Universal Base Characters, Quaternius (CC0).
- Árvores: Stylized Nature MegaKit, Quaternius (CC0).
- Texturas PBR: ambientCG (CC0).
