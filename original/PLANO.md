# GTA Teresina — O Crime Tem Endereço

## 1. Arquitetura técnica
- Three.js (WebGL) + React + TypeScript + Vite. O build é um único `dist/index.html`, offline.
- Android: `android/` contém um app WebView; `android/build-apk.sh` gera `gta-teresina.apk`.
  - A chave usada é de depuração: serve para instalar e testar, não para publicar na Play Store.
- `src/game/`
  - `geo.ts`: projeção, bairros e pontos de interesse.
  - `mapdata.json`: vias e rios do OpenStreetMap (gerado por `node tools/build-map.mjs`).
  - `world.ts`: terreno, rios, ruas, construções, colisão e streaming.
  - `landmarks.ts`: cartões-postais.
  - `models.ts`: personagens (SkinnedMesh) e veículos.
  - `traffic.ts`: grafo viário, semáforos, trânsito, pedestres e GPS (A*).
  - `game.ts`: jogador, direção, combate, polícia, economia, missões e salvamento.
  - `missions.ts`: história. `audio.ts`: áudio sintetizado.

## 2. Planejamento do mapa
- Escala condensada 0,3 (1 km real = 300 m no jogo). Área jogável de cerca de 4,7 x 4,7 km.
- **Real (OSM, ODbL):** rios Parnaíba e Poti, avenidas principais até o nível "tertiary", pontes e posição dos bairros.
- **Aproximado:** construções e ruas locais (as ruas residenciais não foram importadas; os prédios são gerados ao longo das vias reais).
- Alguns marcos são deslocados poucos metros para não bloquear ruas.
- Relevo plano. Parques são retângulos simplificados.

## 3. Distribuição das regiões
| Região | Bairros | Identidade |
|---|---|---|
| Centro | Centro, Frei Serafim, Cabral, Marquês | sobrados coloridos, comércio |
| Leste | Jóquei, Fátima, São Cristóvão, Noivos, Horto, Ininga, Planalto, Morros | torres, casas maiores |
| Norte | Mocambinho, Poty Velho, Mafrense, São Joaquim, Matadouro, Alvorada, Codipi, Primavera | casas, artesanato |
| Sul | Parque Piauí, Saci, Promorar, Angelim, Lourival Parente, Tabuleta, Morada Nova, Santo Antônio, Vermelha | casas muradas, oficinas |
| Sudeste | Dirceu, Itararé, Renascença, Novo Horizonte, Todos os Santos, Colorado, Parque Ideal | comércio intenso, feira |
| Timon (parcial) | Centro, Parque Piauí, Formosa | casas, peixaria, posto |

## 4. Sistemas principais
Mundo aberto, direção e roubo de veículos, trânsito com semáforos e horários de pico, pedestres,
polícia com 5 níveis, combate, 3 territórios de gangue, economia, lojas, roupas, imóveis com renda,
garagem, inventário, reputação, campanha de 8 missões com 2 finais, mototáxi e entregas,
dia/noite, chuva, GPS, minimapa e salvamento.

## 5. Estratégia de otimização Android
- Mapa em blocos carregados e descarregados ao redor do jogador.
- Um material com atlas de texturas; geometria mesclada por bloco.
- Um personagem = uma malha com esqueleto.
- Três níveis gráficos (resolução, sombras, alcance, densidade de trânsito).
- Animação de pedestres só perto da câmera; subpassos de física em aparelhos lentos.

## Fases
| Fase | Situação |
|---|---|
| 1 Protótipo · 2 Estaiada e Poti · 3 Veículos e pedestres | feito |
| 4 Centro e Leste · 8 Norte, Sul, Sudeste e Timon | primeira versão, com pouco detalhe por bairro |
| 5 Polícia e gangues · 6 Economia · 7 Campanha | primeira versão |
| 9 Otimização e polimento | pendente, depende de teste em celular real |

## Limitações conhecidas
- Não testado em aparelho Android físico (só em Chromium headless, sem GPU).
- Gráficos low-poly; modelos e animações são procedurais. Mixamo não foi integrado (exige conta Adobe).
- Vozes e sotaque não são gravados; diálogos são em texto. A música é sintetizada.
- Motoristas freiam diante de obstáculos, mas não contornam.
- Cartões-postais são interpretações simplificadas.
- Não há interiores; lojas funcionam por menu.
