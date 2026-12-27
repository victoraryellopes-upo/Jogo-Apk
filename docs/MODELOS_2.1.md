# Etapa 2.1: veículos e personagens

![Antes e depois](../capturas/modelos21/antes_depois.jpg)

## Veículos
Gerados por código próprio (`scripts/vehicle.gd`), sem modelos externos e sem logotipos de marcas.
Carrocerias por seções curvas com sombreamento suave, inspiradas em formatos comuns no Brasil:
hatch, sedã, SUV, picape, táxi, viatura, moto de baixa cilindrada, ônibus urbano e caminhão baú.

## Personagens
Corpos e cabelos: Universal Base Characters (Quaternius, CC0). Animações: a mesma Universal Animation Library.
As roupas são desenhadas por shader (`scripts/cloth.gdshader`), com variação de cor, estampa, cabelo, barba e boné.

## Verificação (computador sem placa de vídeo)
- `tests/run.gd`: 42/42.
- `tests/audit.gd`: nenhuma árvore, poste, semáforo ou mobiliário sobre a pista.
- `tests/drive.gd`: nenhum ponto de faixa ou calçada bloqueado.
- APK exportado, assinatura v2/v3 conferida.

## Triângulos (antes do LOD)
| Modelo | Triângulos |
|---|---|
| Carros | 7,3 a 8,1 mil |
| Moto, ônibus, caminhão | cerca de 4 mil |
| Pessoa (sem cabelo) | 14,3 a 15,1 mil |

## Limites
- Não testado em celular: o desempenho (FPS) com os modelos novos é desconhecido.
- Os carros não são réplicas de modelos reais; faróis ainda simples.
- Os corpos base são atléticos e a roupa acompanha o corpo (não há tecido solto).
- Faltam animações de entrar/sair do veículo e chute.
