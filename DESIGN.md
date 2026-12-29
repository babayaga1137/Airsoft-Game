# AirsoftSim: game design 0.3

## Visão
Tático de equipe em que a vantagem vem de posição, ângulo e fogo de cobertura. Um hit elimina.
Toda BB, sua ou de bot, voa pela mesma física. PvPvE: dois times mistos de pessoas e bots.

## Estado
| Parte | Situação |
|---|---|
| Classes, armas, dois modos, times com 0 a 11 e 1 a 12 bots | pronto |
| IA de time | pronto |
| Outras pessoas na partida (PvP pela rede) | não feito; as regras já tratam pessoa e bot pela mesma interface |

## Classes
| | Assault (M4) | DMR (SR-25) | Support (M249) | Sniper (M24) |
|---|---|---|---|---|
| Energia | 1,5 J | 1,9 J | 1,5 J | 2,4 J |
| BB | 0,28 g | 0,36 g | 0,28 g | 0,45 g |
| Tiro | auto, 15/s | semi, até 3,6/s | auto, 22/s | ferrolho, 1,4 s |
| Grupo de 10 tiros | 40 cm a 30 m | 45 cm a 60 m | 60 cm a 30 m | 27 cm a 60 m |
| Distância de uso | 12 a 40 m | 25 a 58 m | 15 a 45 m | 38 a 72 m |
| Carregador | 120 | 100 | 1200 | 28 |
| Limite por time | não | não | 1 | não |

### De onde vêm
- Energia: definida no projeto. É coerente com campos que usam 1,55 J para rifle e LMG, 1,9 J para DMR em semi e até 2,81 J para sniper (xtremeairsoft.net/rules/chrono).
- Cadência do M249: relatos de donos vão de 10 a 28 BBs/s; o teto comum em campos é 30.
- Grupo do Assault: relato de 30x30 a 50x50 cm por volta de 30 m com 0,30 g (airsoft-forums.uk). Grupo do DMR: relato de dono de SR-25 de "meio torso" a mais de 60 m. São relatos, não ensaios.
- Grupo do Support e do Sniper: arbitrados (1,5x o Assault; 0,6x o DMR).
- O desvio-padrão de cada classe foi calculado por Monte Carlo para dar esses grupos: `tools/calibrate.gd`.

## Modos
- **Domínio**: bandeira no centro, 1 ponto por segundo de posse, vence quem fizer 150. Volta em ondas de 15 s, no ponto da base mais longe dos adversários.
- **Eliminação**: sem volta. Rodadas curtas, em geral de 30 s a 2 min entre bots.

Ricochete não conta como hit. Fogo amigo é opcional.

## IA
**Time (`squad.gd`)**, 1 vez por segundo: junta o que todos viram e ouviram, escolhe um foco e distribui papéis.
- Suprimir: support sempre, mais quem já vê o foco.
- Flanquear: assaults, por arco de 21 a 34 m, pelo lado com menos adversários. Esperam agachados até a base de fogo atirar, por no máximo 5 s.
- Segurar: sniper e DMR, em leque, cobrindo também os lados por onde o inimigo pode contornar.
- Domínio: parte do time vai para a bandeira mesmo sob contato.
- Sem contato: avança por lances, metade anda e metade cobre.

**Indivíduo (`bot.gd`)**, 5 vezes por segundo:
- Enxerga por cone de visão, distância, postura, movimento e folhagem no caminho. Ouve tiros com posição aproximada. Não sabe onde você está sem ver, ouvir ou ser avisado (exceção: na Eliminação, com 5 ou menos em jogo e sem contato, o rádio dá uma pista com erro de até uns 16 m).
- Usa troncos, toras e barricadas; espia, recolhe, muda de abrigo.
- BB que passa perto gera supressão: recolhe mais, espia menos e erra mais. Você também sofre: a mira treme e a borda da tela escurece.
- Compensa queda e movimento do alvo com a tabela balística da própria arma, mais um erro humano conforme o nível.
- Não atira com companheiro na linha.

Medição em lote: `godot --headless --path . --fixed-fps 60 -s tools/simulate.gd -- dominio 6 Veterano 600 1`

## Em aberto
1. Como as pessoas vão se conectar (define o PvP).
2. Distância mínima de tiro para DMR e Sniper, com arma secundária, como em campos reais.
3. Eliminação em melhor de várias rodadas.
4. Calibrar os grupos com medições das suas réplicas.
