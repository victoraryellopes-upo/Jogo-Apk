# Cidade 2.0 — relatório da etapa (aguardando aprovação)

Versão anterior preservada no commit aa77774 (ramo `remaster`). Comparativo: `capturas/cidade2/antes_depois.jpg`.

## Medição no mapa inteiro (tests/audit.gd)
| Item | Antes | Depois |
|---|---|---|
| Árvores na pista | 2.368 de 19.366 | 0 de 22.569 |
| Árvores dentro de prédio | 1.578 | 0 |
| Postes na pista | 1.592 de 3.506 | 0 de 5.296 |
| Semáforos sobre o asfalto | 698 de 1.205 | 0 de 376 |
| Semáforos duplicados | 35 | 0 |
| Lotes invadindo via ou calçada | 4 | 0 |

O critério de invasão de lotes ficou mais rígido no "depois" (folga de 1,6 m; antes, 1,2 m).

## O que mudou
- Cruzamentos costurados (145 vértices inseridos, 95 pontas soltas emendadas) e cantos arredondados.
- Sarjeta, meio-fio (amarelo nas esquinas), calçada contínua e canteiro entre pistas paralelas.
- Faixas de pedestres, linhas de retenção, faixas centrais e de bordo, lombadas, estacionamentos.
- Placas PARE, velocidade, lombada e nomes reais das ruas; pontos de ônibus, lixeiras, bancos, caixas de energia, orelhões.
- Semáforos só na calçada, virados para quem chega, com três lentes; o trânsito para na linha de retenção.
- Terreno com texturas PBR: solo arenoso, grama, capim seco, cimentado, pedra.
- Construções: casas populares, com varanda, sobrados, casas modernas, lojas, restaurantes, oficinas, escolas e unidades de saúde, igrejas, prédios, terrenos murados e obras.

## Testado
- 42/42 testes de jogabilidade.
- Percurso por código das 2.969 vias (238 km na escala do jogo), duas faixas e duas calçadas: nenhum ponto bloqueado por construção ou rio.
- Trânsito simulado em 6 bairros (120 s cada), com o observador fora da pista: nenhum carro preso.
- Capturas de 6 bairros, cruzamentos, semáforos, lombada, ponto de ônibus, Ponte Estaiada e noite.
- APK assinado e verificado; o conteúdo empacotado abre no Godot de computador.

## Não testado
- Nenhum celular. FPS, memória, tempo de carga e toque precisam de teste real.
- O percurso é uma verificação geométrica; ninguém dirigiu as vias pelos controles.
- Não revisei visualmente cada cruzamento (são 805), só amostras.

## Custos
- Carga inicial da cidade: cerca de 7,3 s neste computador (antes, 6,5 s). No celular deve ser bem mais.
- Cenas medidas de perto: 780 a 980 mil triângulos e até 220 chamadas de desenho (antes, 550 a 870 mil triângulos em outras cenas). Pode pesar em aparelhos fracos.
- APK: 57 MiB.

## Limitações que continuam
- Só há as vias principais do mapa original: **as ruas residenciais não existem**, por isso os miolos de quadra ainda são vazios ou com quintais. Para corrigir sem inventar, preciso do arquivo exportado do OpenStreetMap.
- Posições geográficas: só a Ponte Estaiada foi conferida contra o traçado do OpenStreetMap (49 m de diferença). Os demais marcos vêm do projeto original e não consegui confirmá-los daqui.
- Arquitetura feita por módulos gerados em código, inspirada no padrão urbano nordestino; não usei fotos de Teresina.
- Sem estradas de terra (não há essa informação nos dados), sem occlusion culling; relevo plano; escala 0,3.
- Marcos (praças, shoppings, estádio) não foram remodelados; receberam apenas os materiais novos.
