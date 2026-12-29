# AirsoftSim: game design 0.9

## Visão
Tático de equipe em que a vantagem vem de posição, ângulo e fogo de cobertura. Um hit elimina.
Toda BB, sua ou de bot, voa pela mesma física. PvPvE: dois times mistos de pessoas e bots.

## Estado
| Parte | Situação |
|---|---|
| Classes, armas, dois modos, times com 0 a 11 e 1 a 12 bots | pronto |
| IA de time | pronto |
| Sala com código, até 12 pessoas, mais bots (PvPvE) | pronto na versão de navegador |
| Distância mínima e pistola | pronto |

## Classes
| | Assault (M4) | DMR (SR-25) | Support (M249) | Sniper (M24) |
|---|---|---|---|---|
| Energia | 1,5 J | 1,9 J | 1,5 J | 2,4 J |
| BB | 0,25 g | 0,35 g | 0,25 g | 0,48 g |
| Chega ao torso a 35 m, sem mato / 1 m / 2 m de mato | 89 / 15 / 3% | 100 / 66 / 46% | 70 / 14 / 2% | 100 / 94 / 87% |
| Tiro | semi, até 8/s | semi, até 2/s | bursts de 8 a 22/s, pausa de 0,8 s | ferrolho, 2 s |
| Grupo de 10 tiros | 40 cm a 30 m | 45 cm a 60 m | 60 cm a 30 m | 27 cm a 60 m |
| Distância de uso | 12 a 40 m | 25 a 58 m | 15 a 45 m | 38 a 72 m |
| Mira | holográfica, anel de 65 MOA | luneta 2 a 4x | ferro, aro e massa | luneta 6 a 10x |
| Carregador | 120 | 100 | 1200 | 28 |
| Velocidade andando | 3,2 m/s | 3,0 m/s | 2,7 m/s | 2,7 m/s |
| Limite por time | não | não | 1 | não |

### De onde vêm
- Energia: definida no projeto. É coerente com campos que usam 1,55 J para rifle e LMG, 1,9 J para DMR em semi e até 2,81 J para sniper (xtremeairsoft.net/rules/chrono).
- Cadência do M249: relatos de donos vão de 10 a 28 BBs/s; o teto comum em campos é 30.
- Grupo do Assault: relato de 30x30 a 50x50 cm por volta de 30 m com 0,30 g (airsoft-forums.uk). Grupo do DMR: relato de dono de SR-25 de "meio torso" a mais de 60 m. São relatos, não ensaios.
- Grupo do Support e do Sniper: arbitrados (1,5x o Assault; 0,6x o DMR).
- O desvio-padrão de cada classe foi calculado por Monte Carlo para dar esses grupos: `tools/calibrate.gd`.

A luneta amplia só dentro da lente; o resto da visão fica normal. Todas as miras estão alinhadas ao eixo óptico, e a torre e o zero seguem valendo.

O Support só é firme deitado: em pé treme 2,2x mais e sobe mais no coice.

Fora do laboratório, só o hop-up é ajustável (F3). Energia, BB e cadência são da classe.

## Mapa
Sorteado a cada partida a partir de uma semente (`world.gd`, parâmetros no topo): tamanho (260 a 460 m de lado; "Enorme", até 590 m, só se escolhido), densidade da mata, relevo, direção dos spawns, tipo e posição dos pontos, abrigos.
Tudo é espelhado em relação ao centro, então os spawns são equidistantes e os dois times têm o mesmo terreno. Em 56 partidas simuladas na versão 0.6: Azul 26, Amarelo 30. No mapa médio há de 94 a 115 m entre pontos vizinhos e uns 155 m do spawn ao centro.

## Modos
- **Domínio**: três pontos, A, B (centro) e C. Cada ponto dominado rende 0,5 por segundo; vence quem fizer 300. Partidas simuladas de 8 x 8 duraram de 5 a 9 min.
- Volta: de 10 a 25 s, proporcional à distância entre o local do hit e a própria base.
- Spawn adversário: a menos de 30 m dele (fita vermelha e branca), 3 s para sair ou está eliminado.
- Vento: direção e força sorteadas, mudam durante a partida, iguais para todos na sala. Indicador no canto superior esquerdo.
- Informação: sem rastro, sem distâncias e sem contador de BBs. Carregador vazio tem som próprio; R recarrega.
- Tag: o minimapa só mostra adversário marcado. F marca quem está na mira e à vista; aparece para o time todo por 5 s, acompanhando o movimento. Bots do time também marcam quem veem com clareza, no máximo uma vez a cada 12 s cada um.
- Réplicas: M4, SR-25 e M249 soam como AEG (motor e estalo do pistão, mais grave quanto maior a caixa); o M24, como mola e pistão, sem motor, seguido do ferrolho. Gravações reais editadas, ver `CREDITOS.md`.
- Som: tiros e gritos perdem 6 dB a cada dobro da distância, mais a perda na mata, e os gritos ficam abafados de longe. A voz da sala segue a mesma queda e some a 45 m.
- **Eliminação**: sem volta. Rodadas curtas, em geral de 30 s a 2 min entre bots.

Ricochete não conta como hit. Fogo amigo é opcional.

## IA
**Time (`squad.gd`)**, 1 vez por segundo: junta o que todos viram e ouviram, divide os bots em grupos por ponto disputado; cada grupo tem um foco e papéis.
- Suprimir: support sempre, mais quem já vê o foco.
- Flanquear: assaults, por arco de 21 a 34 m, pelo lado com menos adversários. Esperam agachados até a base de fogo atirar, por no máximo 5 s.
- Segurar: sniper e DMR, em leque, cobrindo também os lados por onde o inimigo pode contornar.
- Domínio: parte do grupo vai para o ponto mesmo sob contato.
- Sem contato: avança por lances, metade anda e metade cobre.

**Indivíduo (`bot.gd`)**, 5 vezes por segundo:
- Enxerga por cone de visão, distância, postura, movimento e folhagem no caminho. Ouve tiros com posição aproximada. Não sabe onde você está sem ver, ouvir ou ser avisado (exceção: na Eliminação, depois de 35 s sem contato, o rádio dá uma pista com erro de até uns 16 m).
- Usa troncos, toras e barricadas; espia inclinando o corpo, recolhe, muda de abrigo.
- BB que passa perto gera supressão: recolhe mais, espia menos e erra mais. Você também sofre: a mira treme e a borda da tela escurece.
- Compensa queda e movimento do alvo com a tabela balística da própria arma, mais um erro humano conforme o nível.
- Não atira com companheiro na linha.

Medição em lote: `godot --headless --path . --fixed-fps 60 -s tools/simulate.gd -- dominio 8 Veterano 1300 1`

## Roupas
30 estampas para todas as classes e 13 ghillies para o Sniper: Novritsch (7 cores), Oak Master (4) e KTN (2). As cores do MultiCam vêm da paleta publicada na Wikipédia; as demais são aproximações minhas. Os bots sorteiam a roupa. Os times se distinguem só pelas braçadeiras.

## Distância mínima
DMR 20 m, Sniper 30 m, do cano ao impacto. Hit de mais perto não vale e o jogo avisa. As duas classes levam pistola GBB: 1,0 J, BB de 0,25 g, 24 tiros, grupo de cerca de 45 cm a 20 m (arbitrado). Teclas 1 e 2. Os bots trocam sozinhos.

## Rede (`net.gd`, `web/net.js`)
- Quem cria a sala roda a partida inteira: bots, placar e a decisão de cada hit. Os outros controlam o próprio movimento e enviam pose (25/s) e tiros; recebem o estado 20 vezes por segundo.
- A BB leva a hora do disparo. Quem hospeda a adianta para compensar o atraso, até 0,3 s.
- As poses dos outros são mostradas 0,1 s atrás, para o movimento ficar liso.
- Conexão direta entre navegadores (WebRTC). O serviço público gratuito do PeerJS só apresenta um ao outro. Ele não tem garantia de disponibilidade; para algo permanente, dá para rodar um PeerServer próprio e trocar o endereço em `web/net.js`.
- Sem proteção contra trapaça: é para jogar entre conhecidos.
- Voz: uma conexão de áudio entre cada par de jogadores, com volume e direção pela posição. O navegador pede permissão; sem ela não se entra na sala.
- Se quem criou sai, a sala acaba.

## Em aberto
1. Eliminação em melhor de várias rodadas.
2. Calibrar os grupos com medições das suas réplicas.
3. Entrar com a partida em andamento.
4. Serviço de salas próprio, se o público falhar.
