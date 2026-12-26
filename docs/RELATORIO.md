# Relatório da remasterização

## 1. Auditoria do projeto original (Three.js + WebView)
| Área | Problema encontrado |
|---|---|
| Crítico | Nunca testado em aparelho Android; rodava dentro de um WebView |
| Visual | Personagens montados com esferas e cilindros; veículos e construções muito simples |
| Jogabilidade | Animações geradas por código; o procurado podia zerar antes de chegar viatura |
| Desempenho | Sem níveis de detalhe |
| Reconstruir | Renderização, personagens, veículos, interface, áudio |
| Aproveitar | Mapa do OpenStreetMap, história (8 missões, 2 finais), economia e regras |
| Expansão | Interiores, mais atividades, detalhe por bairro |

## 2. O que foi reconstruído
- Jogo refeito em Godot 4.8, com as regras e a história portadas.
- Personagens com esqueleto e animações reais (andar, trotar, correr, pular, socar, mirar, dirigir, conversar, cair).
- Veículos novos com rodas que giram e esterçam, inclinação em curva e freada, luz de freio, fumaça e derrapagem.
- Fachadas, asfalto, calçadas, telhados e vidros por material procedural; letreiros legíveis; água animada.
- Ciclo de dia, pôr do sol e noite, janelas acesas, postes, chuva com pista escorregadia.
- Ponte Estaiada com mirante, cabos e luzes; Ponte Metálica; São Benedito; Karnak; Theatro; Mercado; Albertão; praças e parques.
- Interface de toque com multitoque, minimapa, mapa com rota, inventário, pausa, tamanho dos controles e sensibilidade.
- Áudio sintetizado (motor, sirene, chuva, cidade, forró).

## 3. O que foi testado (num computador, sem placa de vídeo)
- 42 testes automáticos de regras: missões 1 a 8 com os dois finais, lojas, imóveis, direção,
  mototáxi, território, polícia, hospital, salvamento e GPS. Nas missões, o teste teleporta o
  jogador e derrota os inimigos por código: prova o encadeamento, não a dificuldade nem o trajeto.
- Capturas de tela de dia, noite, direção e ponte.
- O APK tem assinatura verificada e o conteúdo empacotado abre no Godot de computador.

## 4. O que NÃO foi testado
- **O APK não foi instalado em nenhum celular.** Toque, FPS, memória, áudio e botão voltar precisam de teste real.
- O áudio não foi ouvido.
- Prisão (fiança), garagem, repintura e combate com armas não têm teste próprio.

## 5. Limitações e pedidos não atendidos
- Visual ainda é estilizado em baixo polígono, não realista.
- Mixamo não foi usado (exige conta Adobe); usei animações CC0.
- Veículos, prédios e marcos são gerados por código, não são modelos artísticos.
- Não usei fotos nem imagens de satélite: os marcos são interpretações simplificadas.
- Sem interiores, sem occlusion culling, sem texturas PBR, sem vozes gravadas.
- Sem novas missões ou regiões. A identidade de cada bairro ainda é básica.
- Motoristas freiam, mas não contornam obstáculos. Não há animação de entrar no carro.
- Posição dos botões não é ajustável, apenas o tamanho.
- Relevo plano; ruas residenciais não importadas; escala 0,3.
- Entre 550 e 870 mil triângulos por quadro nas cenas medidas (gráficos Médios): pode pesar em aparelhos fracos.

## 6. Próximos passos sugeridos
1. Testar no celular e informar modelo, FPS (Pausa → Mostrar FPS) e o que falhou.
2. Otimizar com base nesses números.
3. Melhorar os bairros e criar interiores.
