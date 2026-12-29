# AirsoftSim: game design 0.9

## Visão
Tático de equipe em que a vantagem vem de posição, ângulo e fogo de cobertura. Um hit tira de combate: sem torniquete em 30 s, a pessoa é eliminada.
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
| Chega ao torso a 35 m, sem mato / arbusto de 0,5 m / de 1 m no meio do caminho | 91 / 0 / 0% | 100 / 2 / 0% | 70 / 0 / 0% | 100 / 58 / 19% |
| Tiro | semi, até 8/s | semi, até 2/s | bursts de 8 a 22/s, pausa de 0,8 s | ferrolho, 2 s |
| Grupo de 10 tiros | 40 cm a 30 m | 45 cm a 60 m | 60 cm a 30 m | 27 cm a 60 m |
| Distância de uso | 12 a 40 m | 25 a 58 m | 15 a 45 m | 38 a 72 m |
| Mira | holográfica, anel de 65 MOA | luneta 2 a 4x | ferro, aro e massa | luneta 6 a 10x |
| Carregador | 120 | 100 | 1200 | 28 |
| Velocidade andando / correndo | 3,8 / 6,5 m/s | 3,2 / 5,4 m/s | 2,2 / 3,8 m/s | 2,7 / 4,6 m/s |
| BBs que saem na direção de um corpo a 30 m: parado / andando / correndo | 100 / 30 / 14% | 100 / 25 / 12% | 96 / 40 / 19% | 100 / 17 / 7% |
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

### Construções (`build.gd`)
| Tipo | O que tem | Onde |
|---|---|---|
| Casarão | dois andares, duas portas para fora, duas escadas, dez janelas | ponto |
| Serraria | galpão aberto, meias paredes de metal, pilhas de tábuas | ponto |
| Ruína | paredes quebradas, dois trechos de laje com escada | ponto |
| Torres | duas torres de vigia de 3,6 m, uma de cada lado do círculo | ponto; mais um ou dois pares soltos |
| Trincheira | vala de 1,3 m com rampas nas pontas e abrigo coberto no meio | ponto; versão curta em um ou dois pares soltos |
| Casebre | um cômodo, duas portas, quatro janelas | um ou dois pares soltos |

- BBs e pessoas colidem com paredes, lajes, telhados e parapeitos; passam por portas e janelas. O cano não atravessa parede fina.
- Passos soam conforme o piso em que se está (assoalho, concreto, estrado). Parede, laje e telhado abafam; pela janela o som passa livre.
- Bots usam janelas, parapeitos e trincheiras como abrigo; Sniper, DMR e, menos, Support preferem os andares altos. Para sair, descem pela escada. Granada de bot só sai se cair no mesmo nível do alvo.
- Conferência em 32 partidas simuladas de 8 x 8: Azul 15, Amarelo 17; nenhum bot preso; 7% do tempo em janela, parapeito ou trincheira.
- Peso: cerca de 2% mais triângulos que o mapa anterior, com o mesmo número de desenhos.

## Cenário "Cidade do Oriente Médio" (`city.gd`, `casa.gd`)
- Escolhido em Partida ou na sala, na opção Cenário. Cada partida sorteia um bairro novo, igual a si mesmo girado 180 graus.
- Ruas nos dois sentidos formam quadras de 20 a 26 m de frente, com cruzamentos livres de objetos; num mapa médio são 10 ruas num sentido e 6 no outro. Ruas de 4 m, com vielas de 3 m (cerca de uma em quatro), e becos de 3 a 4 m. Nas ruas estacionam carros; nas vielas, só banca, caixotes, tambores e meio muro. Sobra sempre passagem de pelo menos 1,3 m, e a boca dos becos fica livre. Muros atravessados, vans e caminhões, em lados alternados, cortam a rua: num mapa médio medido, a linha de visão ao longo dela tem mediana de 9 a 11 m, 90% até 21 m e máximo de 34 m.
- Casas de um ou dois andares, nunca mais. Casa térrea e loja têm terraço com escada; sobrado tem janelas nos dois andares; pátio murado; prédio em ruína. Têm porta na frente e nos fundos. Cerca de 1 em 5 é trancada.
- Abrigos: sedãs, picapes, carros queimados, vans, caminhões, barreiras de concreto, sacos de areia, tambores, caixotes, pneus, entulho e bancas. Passa BB por baixo dos carros.
- Pontos: Mercado, Praça e Oficina, sorteados. Área do spawn de 26 m, com a linha pintada no chão.
- Tamanhos (meia largura): pequeno cerca de 80 m, médio 95, grande 110, enorme 125.
- Peso: até cerca de 370 mil triângulos por vista, contra 440 a 780 mil na mata.
- Conferência em 12 partidas simuladas de 8 x 8: Azul 5, Amarelo 7. Quem toma os três pontos costuma manter (mediana de pontos do perdedor: 21% dos do vencedor; na mata, 73% em 8 partidas de 6 x 6). Reagrupar os bots e encurtar a volta não mudou isso.
- Cenário novo: seguir o contrato de `City` (plan() e raise()) e entrar em `World.PLACES`.

## Modos
- **Domínio**: três pontos, A, B (centro) e C. Cada ponto dominado rende 0,5 por segundo; vence quem fizer 300. Partidas simuladas de 8 x 8 duraram de 5 a 9 min.
- Volta: 5 s depois da eliminação por falta de socorro (os 30 s no chão já foram a espera). Para quem é eliminado por ficar no spawn adversário, de 10 a 25 s, proporcional à distância da própria base.
- Spawn adversário: a menos de 30 m dele (fita vermelha e branca), 3 s para sair ou está eliminado.
- Vento: direção e força sorteadas, mudam durante a partida, iguais para todos na sala. Indicador no canto superior esquerdo.
- Informação: sem rastro, sem distâncias e sem contador de BBs. Carregador vazio tem som próprio; R recarrega.
- UAV: depois de 20 s sem ninguém acertar nem atirar na direção de um adversário (até 85 m), o minimapa dos dois times pisca, se afasta e mostra todos por 1 s. Repete a cada 20 s enquanto ninguém se enfrentar. Os bots não usam essa informação.
- Fora do UAV, o minimapa só mostra adversário marcado (tag). F marca quem está na mira e à vista; aparece para o time todo por 5 s, acompanhando o movimento. Bots do time também marcam quem veem com clareza, no máximo uma vez a cada 12 s cada um.
- Réplicas: M4, SR-25 e M249 soam como AEG (motor e estalo do pistão, mais grave quanto maior a caixa); o M24, como mola e pistão, sem motor, seguido do ferrolho. Gravações reais editadas, ver `CREDITOS.md`.
- Som 3D (`sfx.gd`, `web/som.js`): a direção usa HRTF, então dá para separar frente, trás e altura com fones. O som direto perde 6 dB a cada dobro da distância, mais 0,05 dB/m de mata; o eco da mata perde só 2 dB a cada dobro, e por isso de longe se ouve mais eco que tiro. Os agudos somem com a distância. Barricada ou morro no caminho abafa (5 dB se dá para contornar por cima, 11 dB se não). O zunido sai do ponto em que a BB passou. A voz da sala usa a mesma direção, eco e corte de agudos, e some a 45 m.
- Passos: mudam com o piso (folhas secas, grama, terra, brita, madeira, metal, concreto) e com a velocidade; correr soa uns 5 dB mais alto e agachar, 7 dB mais baixo. Atravessar um arbusto farfalha. Valem para todos, até 45 m. Os bots não os ouvem.
- Arbustos: toda BB que entra num arbusto desvia, e as leves desviam mais (medianas de 13° com 0,20 g a 2,4° com 0,48 g em 1,6 m de mato). O sorteio viaja com o tiro, então o desvio é o mesmo em toda a sala.
- Volume: um limitador segura tiroteios, e o menu tem volume dos sons e das vozes. Base: Kolarik e outros, 2016 (nível, razão entre som direto e reverberante e espectro como pistas de distância). Os valores do eco, da mata e das barricadas são arbitrados.
- **Eliminação**: sem volta. Rodadas curtas, em geral de 30 s a 2 min entre bots.

Ricochete não conta como hit. Fogo amigo é opcional.

- **Tiro em movimento**: cada BB ganha um desvio extra proporcional à velocidade (4,5 mrad por m/s em cada eixo; 1,3x no DMR e no Support, 1,8x no Sniper; `Roster.move_spread`). Mirar reduz a velocidade à metade e, com ela, o desvio. Depois de parar, a arma leva até 0,8 s para firmar. A cruz da mira abre junto. Vale para pessoas e bots. Valores arbitrados.
- **Granada** (`nade.gd`, tecla G): só o Assault leva, duas por vida. Vai no máximo a 15 m de quem arremessa, contando quique e rolagem; de uma torre, perde o embalo nesse limite e cai. Quica no cenário e, 2,5 s depois do arremesso, solta 50 BBs de 0,25 g a 1,0 J em direções sorteadas. No chão, as que iriam para baixo saem para cima. Só acerta BB direta, e parede protege. Vale para quem arremessou; companheiros, só com fogo amigo. Alvo em pé, em 300 explosões por distância: 69% a 2 m, 43% a 3 m, 17% a 5 m, 7% a 8 m. Os bots arremessam contra quem está abrigado a 7 a 15 m e fogem das que caem perto.
- **Torniquete** (`match.gd`, `_care`): quem leva um hit, de BB ou de granada, fica agachado, com a mão levantada, pedindo "médico!" ou "ajuda!" a cada 3 a 5 s, com 30 s de contagem. Não anda, não atira, não conta no ponto e não leva outros tiros; só olha em volta.
  - Cada jogador tem 3 torniquetes por vida, só para companheiros. Segurar T por 5 s, a até 2,2 m e com a mira no abatido, o devolve ao jogo no mesmo lugar, com a munição que tinha. Soltar, ou ser atingido, cancela sem gastar. Durante a aplicação a contagem para e quem socorre não anda nem atira.
  - Segurar X puxa o abatido, a 45% da velocidade de quem puxa, sem correr nem atirar. Ele segue o caminho de quem o puxa, inclusive por portas e escadas. A contagem continua.
  - A contagem aparece para o abatido e, a até 20 m, para os companheiros. De mais longe, só uma cruz, também no minimapa. O adversário não vê nada disso, mas ouve os gritos.
  - Eliminação: quem não é socorrido em 30 s sai da rodada; o time perde quando não sobra ninguém de pé.
  - Bots: um por abatido, o mais próximo que chega a tempo (até 45 m), no máximo metade do time de uma vez. Defendem-se antes, puxam para um abrigo a até 8 m se o adversário vê o abatido, e sobem escadas para socorrer.
  - Em 28 partidas simuladas de 8 x 8 no Domínio: 34% dos abatidos foram socorridos; Azul 18, Amarelo 10; duração média de 6,3 min.
- **Killcam**: começa na eliminação, não no hit. A visão vira 1,3 s para quem acertou e depois acompanha essa pessoa até a volta, mesmo que ela seja eliminada. Na Eliminação, em que ninguém volta, passa para um companheiro quando ela cai.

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
- BB que passa perto gera supressão: recolhe mais, espia menos e erra mais. Você também sofre: cada raspão borra a visão e dá um tranco na mira. Conta a distância da BB ao corpo: máximo colada, zero a 1,5 m. Sniper e DMR assustam o dobro por tiro. BB que para no abrigo vale metade. Rajada soma, e a visão limpa em até 4 s. Valores arbitrados em `Roster.supp_gain`, `Roster.flinch` e `BBManager.graze`; teste em `tests/zu.tscn`.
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
- Granada: vão o ponto e a velocidade do arremesso, e cada máquina refaz o mesmo caminho. Quem hospeda decide onde e quando ela explode e manda uma semente, da qual saem as mesmas 50 BBs em todas as máquinas.
- Abatidos: cada máquina diz a quem está socorrendo ou puxando; quem hospeda decide a posição, a contagem e o desfecho, e manda a todos.
- As poses dos outros são mostradas 0,1 s atrás, para o movimento ficar liso.
- Conexão direta entre navegadores (WebRTC). Quem apresenta um ao outro é o servidor próprio (`servidor/`) ou, no arquivo avulso, o serviço público do PeerJS, que não tem garantia. Com o servidor próprio, se a conexão direta falha, os dados do jogo passam por ele.
- Sem proteção contra trapaça: é para jogar entre conhecidos.
- Voz: uma conexão de áudio entre cada par de jogadores, com volume e direção pela posição. O microfone é opcional: sem ele, a pessoa entra e só ouve.
- Se quem criou sai, a sala acaba.

## Em aberto
1. Eliminação em melhor de várias rodadas.
2. Calibrar os grupos com medições das suas réplicas.
3. Entrar com a partida em andamento.
