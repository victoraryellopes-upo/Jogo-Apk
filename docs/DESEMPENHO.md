# Etapa 2.2: desempenho e pilotagem

![Piloto na moto](../capturas/desempenho/moto_pose.jpg)

## Pilotagem
O piloto usava a animação de dirigir carro. Agora tem pose própria, calculada por cinemática inversa
(`Human.ride`): quadril no banco, tronco inclinado, mãos nas manoplas, pés nas pedaleiras.

## O que pesava
Medido antes de mudar: árvores de até 6.265 triângulos (55 a 81 por bloco), sombra em quatro passadas,
carro desenhado em dezenas de peças, e malhas geradas no instante em que um veículo aparecia.

## Antes e depois (`tests/bench.gd`, computador sem placa de vídeo)
| Qualidade Média | Antes | Depois |
|---|---|---|
| Chamadas de desenho (média de 4 pontos) | 333 | 227 |
| Triângulos por quadro | 879 mil | 490 mil |
| Tempo de um quadro no renderizador por software | 1853 ms | 419 ms |
| Pior quadro de lógica dirigindo | 32,5 ms | 10,3 ms |
| Quadros de lógica acima de 16 ms (em 1200) | 13 | 0 |

| Qualidade Baixa | Antes | Depois |
|---|---|---|
| Chamadas de desenho | 203 | 184 |
| Triângulos | 520 mil | 422 mil |
| Tempo de quadro (software) | 1052 ms | 314 ms |
| Pior quadro de lógica dirigindo | 41,1 ms | 12,0 ms |

Os tempos em milissegundos servem só para comparar as duas versões: não são os tempos de um celular.

![Antes e depois](../capturas/desempenho/antes_depois.jpg)

## Sistemas
| Pedido | Como ficou |
|---|---|
| Campo de visão | O motor já descarta; prédios e ruas passaram a ser divididos em setores de 100 m para o descarte valer. |
| Oclusão | Oclusores nas construções grandes das quadras densas. Ganho pequeno (até 10% dos triângulos), pois as casas são baixas. Só existe no motor Android de 64 bits. |
| Níveis de detalhe | Prédios (sem grades e frisos ao longe), árvores (3 níveis), carros (malha única além de 40 m), pessoas (corpo e cabelo leves além de 20 m). |
| Carregamento | Antecipado na direção do movimento, um bloco por vez, montado em parcelas de 3 ms. |
| Pessoas | Animação mais lenta ao longe e parada fora de vista; lógica espaçada além de 45 m. |
| Veículos | Lógica espaçada além de 90 m. Veículos de missão, do jogador e da polícia sempre em dia. |
| Renderização | Um material por veículo, sombra em uma passada e mais curta, relevo do chão só de perto, resolução 3D automática, limite de 30 ou 60 quadros. |
| Monitor | Pausa > Medidor de desempenho. |

## Mudanças que se percebem
- Na qualidade Média a distância de visão caiu de 380 para 340 e o limite de trânsito e pessoas diminuiu um pouco (15 para 14 carros, 14 para 12 pessoas).
- Média e Baixa ficaram sem suavização de bordas (MSAA).
- A sombra vai até 45 m (Média) e 80 m (Alta).

## Custos
Abrir o jogo ficou cerca de 0,45 s mais lento (8,6 s contra 8,1 s no computador) e usa 26 MB a mais,
porque as malhas leves são preparadas na carga.

## Testes
`tests/run.gd` 50/50; `tests/audit.gd` e `tests/drive.gd` sem ocorrências. Nada foi testado em celular.
