# AirsoftSim: game design 0.9

## Visão
Tático de equipe em que a vantagem vem de posição, ângulo e fogo de cobertura. Um hit tira de combate: sem torniquete a tempo, a pessoa é eliminada.
Toda BB, sua ou de bot, voa pela mesma física. PvPvE: dois times mistos de pessoas e bots.

## Estado
| Parte | Situação |
|---|---|
| Classes, armas, cinco modos, times com 0 a 11 e 1 a 12 bots | pronto |
| IA de time | pronto |
| Sala com código, até 12 pessoas, mais bots (PvPvE) | pronto na versão de navegador |
| Distância mínima e pistola | pronto |

## Classes
| | Assault (M4) | DMR (SR-25) | Support (M249) | Sniper (M24) |
|---|---|---|---|---|
| Energia | 1,5 J | 1,9 J | 1,5 J | 2,4 J |
| BB | 0,25 g | 0,35 g | 0,25 g | 0,48 g |
| Chega ao torso a 35 m, sem mato / arbusto de 0,5 m / de 1 m no meio do caminho | 91 / 0 / 0% | 100 / 2 / 0% | 20 / 0 / 0% | 100 / 58 / 19% |
| Tiro | semi, até 8/s | semi, até 2/s | automático, 15/s | ferrolho, 2 s |
| Grupo de 10 tiros | 40 cm a 30 m | 45 cm a 60 m | 150 cm a 30 m | 27 cm a 60 m |
| Distância de uso | 12 a 40 m | 25 a 58 m | 15 a 45 m | 38 a 72 m |
| Mira de fábrica | holográfica, anel de 65 MOA | LPVO 1 a 6x | não mira | luneta 6 a 10x |
| Carregador | 50 | 35 | 200 | 20 |
| BBs por vida, no total | 840 | 600 | 3600 | 196 |
| Carregadores extras | 16, o último com 40 | 17, o último com 5 | 17 | 9, o último com 16 |
| Velocidade andando / correndo | 3,8 / 6,5 m/s | 3,2 / 5,4 m/s | 2,2 / 3,8 m/s | 2,7 / 4,6 m/s |
| BBs que saem na direção de um corpo a 30 m: parado / andando / correndo | 100 / 30 / 14% | 100 / 25 / 12% | 58 / 33 / 18% | 100 / 17 / 7% |
| Limite por time | não | não | 1 | não |

### Trocar de classe
- Eliminado, durante a killcam, escolhe a classe com que volta (teclas 1 a 4, ou toque). Quem não escolhe volta com a mesma. Armas, munição, granadas, velocidade e roupa são as da classe nova.
- Abatido à espera de socorro não troca, e quem é socorrido segue como estava. Na Eliminação ninguém volta, então não há troca: assume-se um bot, com a classe dele.
- O limite de um Support vale entre pessoas; a escolha fica reservada até a volta. Se o Support é um bot, ele cede o lugar: na próxima volta dele, vem com a classe que a pessoa deixou. Até lá o time pode ter dois.

### De onde vêm
- Energia: definida no projeto. É coerente com campos que usam 1,55 J para rifle e LMG, 1,9 J para DMR em semi e até 2,81 J para sniper (xtremeairsoft.net/rules/chrono).
- Cadência do M249: relatos de donos vão de 10 a 28 BBs/s; o teto comum em campos é 30.
- Grupo do Assault: relato de 30x30 a 50x50 cm por volta de 30 m com 0,30 g (airsoft-forums.uk). Grupo do DMR: relato de dono de SR-25 de "meio torso" a mais de 60 m. São relatos, não ensaios.
- Grupo do Support e do Sniper: arbitrados (3,75x o Assault; 0,6x o DMR).
- O desvio-padrão de cada classe foi calculado por Monte Carlo para dar esses grupos: `tools/calibrate.gd`.

A luneta amplia só dentro da lente; o resto da visão fica normal. Todas as miras estão alinhadas ao eixo óptico, e a torre e o zero seguem valendo.

**Peças** (`parts.gd`): cada pessoa escolhe a mira, onde ela fica, o zero, o retículo, o punho e a cor de cada arma. A escolha muda só o que se vê e a geometria da mira:
- M4: só 1x (holográfica, red dot, ferro). SR-25: só LPVO 1 a 6x. M24: só luneta (6 a 10x, 3 a 9x ou 2 a 4x). Pistola: ferro ou mini red dot. A M249 segue sem mira.
- O olho fica no mesmo ponto da coronha; a mira sem aumento anda no trilho (10 a 40 cm do olho). Longe, a janela parece menor e tapa menos.
- Suporte mais alto aumenta a distância entre a mira e o cano, e com ela o erro fora do zero. A elevação é refeita para o zero escolhido.
- Energia, BB, cadência e dispersão continuam as da classe. Bots usam as de fábrica.
- Brilho da luneta (`glint.gd`): enquanto o Sniper olha por ela, quem está a até 9 graus da linha dele e a mais de 25 m vê a lente faiscar; some aos 26 graus e a 12 m. Vale para os dois times, pessoas e bots. Parede e tronco tapam; folhas, fumaça e neblina apagam. Sem sol, brilha 25% menos. Bot na linha do brilho percebe o Sniper até 3x mais rápido. [arbitrado]
- No meio da partida, a troca vale na próxima vida. Na sala, as peças vão com a pessoa e aparecem no boneco dela.

O Support só é firme deitado: em pé treme 2,2x mais e sobe mais no coice (no automático, até 2 graus).

A M249 serve para suprimir, não para acertar: atira enquanto o gatilho estiver apertado, com cadência um pouco menor que a dos bursts de antes (15 contra 22/s) e grupo 2,5x maior. Não mira pela arma: o botão de mira não faz nada, e o tiro sai sempre para o centro da tela. A caixa tem 200 BBs, que acabam em 13 s de gatilho preso; a recarga leva 6,5 s. Quanto mais tempo ela atira sem parar, mais espalha: um desvio extra cresce até 22 mrad por eixo em 4 s e, solto o gatilho, some devagar, em 6 s (`Roster.heat_spread`, `cool`). Vale para pessoas e bots. Suprimindo, os bots seguram o gatilho por 45 a 100 BBs, com pausas de 0,25 a 0,6 s, ficam mais tempo fora do abrigo, atiram também andando e insistem até 25 s depois do último contato, mesmo que a BB bata no abrigo em frente do alvo; vendo o alvo, soltam 15 a 35. De propósito, a mira deles varre em volta do alvo. Na revisão 58 (18/s, 120 cm), em 24 partidas simuladas de 8 x 8 antes e 24 depois, os bots de Support atiraram 1,8 vez mais BBs, com quase os mesmos hits (1,5 e 1,7 por partida). Na revisão 63 (caixa de 200, dispersão crescente e bots mais generosos), em 24 partidas de cada versão, atiraram 55% mais BBs sem ver o alvo, com os mesmos hits (2,2 e 2,0 por partida); a supressão total que causaram não subiu. Na revisão seguinte, com o raspão da M249 valendo o dobro, ela subiu 70% (24 partidas de cada), com os mesmos hits. Valores arbitrados. Teste: `tests/suporte.tscn`.

Fora do laboratório, só o hop-up é ajustável (F3). Energia, BB e cadência são da classe.

### Segunda arma de cada classe (revisão 78)
Pedido do Lucas. Escolhe-se na tela da partida ou em Customizar armas; no meio da partida vale na próxima vida. Bots levam as de fábrica. O que não está na tabela é igual à arma de fábrica da classe.

| Classe | Arma | Ganha | Perde |
|---|---|---|---|
| Assault | MP5 (SMG) | 30% mais stamina: 13 s de corrida, pulo mais barato | 30% menos energia: 1,05 J, 91 m/s, chão a 56 m em vez de 61 |
| DMR | Dragunov | BB 15% mais longe com a mesma energia: reta até 63 m em vez de 55 | um tiro a cada 0,8 s em vez de 0,5 |
| Support | PKM | caixa de 300 em vez de 200 | 10,5 BBs/s em vez de 15 |
| Sniper | SRS | 30% menos inércia e 20% mais stamina | ciclo do ferrolho de 2,6 s em vez de 2,0 |
| Assault | drum mag, na M4 e na MP5 | 75 BBs no carregador em vez de 50 | 30% mais inércia e 30% mais dispersão, parado e andando |

- As BBs por vida não mudam com nenhuma delas: carregador maior, menos carregadores.
- Dragunov: no modelo de voo, só perder menos rotação daria 1 a 3% de alcance. Os 15% vêm de arrasto 21% menor e metade da perda de rotação (`aero`). É um valor de jogo, não medido em réplica.
- Inércia 30% maior ou menor: o atraso máximo, o tempo de assentar e o de levar a arma ao olho mudam nessa proporção.
- Formas baseadas em fotos e medidas publicadas: MP5A3 (680 mm), SVD (1.219 mm), PKM (1.160 mm) e Desert Tech SRS com cano de 22 pol (cerca de 825 mm).
- Código: `Roster.EXTRA`, `PRIMARY` e `DRUM_*`; modelos em `kit.gd`; recarga em `recarga.gd`. Teste, com a sala: `tests/armas.tscn` (`ARMAS_IMG=1`, com xvfb, para imagens).

## Mapa
Sorteado a cada partida a partir de uma semente (`world.gd`, parâmetros no topo): tamanho (520 a 920 m de lado; "Enorme", até 1.180 m, só se escolhido), densidade da mata, relevo, direção dos spawns, tipo e posição dos pontos, abrigos.
Tudo é espelhado em relação ao centro, então os spawns são equidistantes e os dois times têm o mesmo terreno. Em 56 partidas simuladas na versão 0.6: Azul 26, Amarelo 30. No mapa médio há uns 310 a 350 m do spawn ao centro.
Desde a revisão 79 os três cenários têm o dobro da largura e do comprimento (4 vezes a área). Os objetos não mudaram de tamanho: o espaço novo tem mais ruas, quadras, lotes, construções e abrigos, e na mata há lugares iguais aos dos pontos, sem bandeira (`World.LONE`). Distâncias e partidas medidas antes dela, citadas neste documento, são dos mapas menores.

### Construções (`build.gd`)
| Tipo | O que tem | Onde |
|---|---|---|
| Casarão | dois andares, duas portas para fora, duas escadas, dez janelas | ponto |
| Serraria | galpão aberto, meias paredes de metal, pilhas de tábuas | ponto |
| Ruína | paredes quebradas, dois trechos de laje com escada | ponto |
| Torres | duas torres de vigia de 3,6 m, uma de cada lado do círculo | ponto; mais três a sete pares soltos |
| Trincheira | vala de 1,3 m com rampas nas pontas e abrigo coberto no meio | ponto; versão curta em três a sete pares soltos |
| Casebre | um cômodo, duas portas, quatro janelas | quatro a oito pares soltos |

- BBs e pessoas colidem com paredes, lajes, telhados e parapeitos; passam por portas e janelas. O cano não atravessa parede fina.
- Passos soam conforme o piso em que se está (assoalho, concreto, estrado). Parede, laje e telhado abafam; pela janela o som passa livre.
- Bots usam janelas, parapeitos e trincheiras como abrigo; Sniper, DMR e, menos, Support preferem os andares altos. Quem começou a subir termina a subida (`Bot.climbing`), mesmo com ordem nova ou o esquadrão se afastando (até 45 m); larga se vê adversário, se leva tiros perto, se o esquadrão recua ou depois de 20 s. Para sair, descem pela escada. Granada de bot só sai se cair no mesmo nível do alvo.
- Conferência em 32 partidas simuladas de 8 x 8: Azul 15, Amarelo 17; nenhum bot preso; 7% do tempo em janela, parapeito ou trincheira.
- Peso: cerca de 2% mais triângulos que o mapa anterior, com o mesmo número de desenhos.

## Cenário "Cidade do Oriente Médio" (`city.gd`, `casa.gd`)
- Escolhido em Partida ou na sala, na opção Cenário. Cada partida sorteia um bairro novo, igual a si mesmo girado 180 graus.
- Ruas nos dois sentidos formam quadras de 20 a 26 m de frente, com cruzamentos livres de objetos; num mapa médio são 24 ruas num sentido e umas 14 no outro. Ruas de 4 m, com vielas de 3 m (cerca de uma em quatro), e becos de 3 a 4 m. Nas ruas estacionam carros; nas vielas, só banca, caixotes, tambores e meio muro. Sobra sempre passagem de pelo menos 1,3 m, e a boca dos becos fica livre. Muros atravessados, vans e caminhões, em lados alternados, cortam a rua: num mapa médio medido, a linha de visão ao longo dela tem mediana de 9 a 11 m, 90% até 21 m e máximo de 34 m.
- Casas de um ou dois andares, nunca mais. Casa térrea e loja têm terraço com escada; sobrado tem janelas nos dois andares; pátio murado; prédio em ruína. Têm porta na frente e nos fundos. Cerca de 1 em 5 é trancada.
- Abrigos: sedãs, picapes, carros queimados, vans, caminhões, barreiras de concreto, sacos de areia, tambores, caixotes, pneus, entulho e bancas. Passa BB por baixo dos carros.
- Pontos: Mercado, Praça e Oficina, sorteados (lugares: ver Domínio). Área do spawn de 26 m, com a linha pintada no chão.
- Tamanhos (meia largura): pequeno cerca de 155 m, médio 180, grande 205, enorme 235.
- Peso: até cerca de 650 mil triângulos por vista. Casas e objetos só são desenhados até 160 m (`World.SIGHT`).
- Conferência em 24 partidas simuladas de 8 x 8, já com esquadrões: Azul 14, Amarelo 10. Quem toma os três pontos costuma manter (mediana de pontos do perdedor: 21% dos do vencedor; na mata, 66% em 8 partidas).
- Cenário novo: seguir o contrato de `City` (plan() e raise()), como faz `Factory`, e entrar em `World.PLACES`.

## Cenário "Fábrica abandonada" (`factory.gd`, `galpao.gd`, `predio.gd`)
- Cada partida sorteia uma fábrica nova, igual a si mesma girada 180 graus. Nunca faltam: um grande galpão, lotes de mata, construções e lotes de entulho (`Factory.NEED`). O resto dos lotes é sorteado (`MORE`).
- Galpão no centro (sempre o ponto B): de 36 x 22 m no mapa pequeno a 52 x 28 m no médio, 60 x 32 no grande e 68 x 36 no enorme (não dobrou com o mapa), atravessado ou apontado para os spawns. Seis portões, portas, janelas, pilares que servem de abrigo, telhado em dentes de serra com telhas faltando e, em dois cantos opostos, uma sala com mezanino e escada. Por dentro, um de três temas: produção, depósito ou desmonte.
- Em volta, ruas de 4 m nos dois sentidos separam os lotes: mata, prédios (almoxarifado, escritório, subestação, ruína, telheiro, casebre, torre), entulho, pátio de carga e tanques. Muros quebrados e caminhões cortam as ruas: num mapa médio medido, a vista ao longo delas tem mediana de 9 a 10 m, 90% até 20 m e máximo de 27 m.
- Pontos A e C: Silos, Pátio de Carga, Ferro-velho ou Caldeiras, sorteado e igual dos dois lados.
- Todo cover baixo tem de 1,10 a 1,42 m. As faces dos objetos encostam na malha dos caminhos (`Factory._settle`), senão os bots atravessariam as quinas.
- Meia largura: pequeno cerca de 144 m, médio 172, grande 200, enorme 232. Peso: até cerca de 1,4 milhão de triângulos por vista (mata, 810 mil).
- Partidas simuladas de 8 x 8: no Domínio, 24 (8 por tamanho), 12 vitórias para cada time, o perdedor com mediana de 55% dos pontos do vencedor; na Posse, já com zonas de 50 m, 36 de 10 min, Azul 15 e Amarelo 21 (compatível com acaso), mas quem domina costuma ganhar de muito: o perdedor fica com mediana de uns 15% dos pontos do vencedor. Nenhum bot preso nessas 60 partidas.

## Clima (`clima.gd`, `glare.gd`)
- Opção Clima em Partida e na sala: Sol, Nublado, Chuva, Neve, Neblina ou Sorteado (35, 25, 15, 10 e 15%). O sorteio sai da semente e é igual em toda a sala. O clima é o mesmo do começo ao fim e não muda o mapa nem a balística da BB.
- Céu: nuvens que andam com o vento da partida (soltas no sol; no nublado, camada larga e macia com poucas aberturas de azul; fechada na chuva e na neve); sol a 30 a 42 graus, de lado para a linha entre os spawns, para nenhum time jogar contra ele.
- Sol: halo, raios e reflexos de lente. Olhar para ele (até 22 graus do centro da visão, máximo a 5) clareia a imagem até 62%, 85% pela luneta; some em 1 a 3 s e deixa uma mancha por até 2,6 s. Parede, tronco, copa, folhas e pessoas tapam. O HUD não é afetado e os bots não se ofuscam.
- Neblina: extinção de 0,045/m. Pelo critério da OMM (contraste de 5%), o alcance visual é de 67 m; chuva, 214 m; neve, 176 m. Os bots seguem a mesma conta: além do alcance não veem, e antes dele demoram mais para perceber.
- Chuva e neve não caem sob telhado; o chão a céu aberto fica molhado, com poças, ou nevado. A chuva tem som, abafado em lugar coberto. Passos não mudam de som na neve.
- Chances, cores e tempos são arbitrados.

## Modos
- **Domínio**: três pontos, A, B e C. Cada ponto dominado rende 0,5 por segundo; vence quem fizer 300.
  - Lugares sorteados em triângulo, nunca em linha: A do lado do Azul, C no reflexo dele do lado do Amarelo e B no meio, à mesma distância das duas bases. Em linha reta, as distâncias dos dois times são iguais (até 1,2 m de arredondamento na mata). A é sempre mais perto da base do Azul que B.
  - O terreno segue igual a si mesmo girado 180 graus: cada ponto fora do centro tem do outro lado uma cópia da construção, sem bandeira (`World.set_flags`, `sites`). Como o reflexo não é o giro, o caminho a pé difere um pouco entre os times: em 96 mapas, mediana de 2% na mata, 5% na cidade e 3% na fábrica, máximo de 16%.
  - Mata: qualquer lugar, com B a até 24% da meia largura do centro (`World._triangle`). Cidade: quadras (`City._triangle`). Fábrica: lotes, com B sempre no galpão. Na cidade e na fábrica, no Domínio, a base fica no meio da borda; os outros modos têm os mapas de antes.
  - 45 partidas simuladas de 8 x 8 (15 por cenário, três tamanhos), medidas sobre a revisão 48: Azul 25, Amarelo 20 (compatível com acaso), de 4 a 8 min, nenhum bot preso. Pontos do perdedor em relação aos do vencedor, mediana: mata 53%, cidade 52%, fábrica 55%.
  - Teste: `tests/pontos.tscn`.
- Volta: 5 s depois da eliminação por falta de socorro (o tempo no chão já foi a espera). Para quem é eliminado por ficar no spawn adversário, de 10 a 25 s, proporcional à distância da própria base.
- Spawn adversário: a menos de 30 m dele (fita vermelha e branca), 3 s para sair ou está eliminado.
- Vento: direção e força sorteadas, mudam durante a partida, iguais para todos na sala. Indicador no canto superior esquerdo.
- Informação: sem rastro, sem distâncias e sem contador de BBs. Carregador vazio tem som próprio; R recarrega.
- UAV: depois de 20 s sem ninguém acertar nem atirar na direção de um adversário (até 85 m), o minimapa dos dois times pisca, se afasta e mostra todos por 1 s. Repete a cada 20 s enquanto ninguém se enfrentar. Os bots não usam essa informação.
- **Mapa e caixa de suprimentos** (`mapa.gd`, `caixa.gd`): M abre o mapa inteiro, parado, com o próprio spawn embaixo (no toque, tocar no minimapa). Mostra o mesmo que o minimapa, sem revelar adversários a mais. A partida segue e a pessoa fica parada enquanto olha.
  - Um clique marca o lugar e o botão chama a caixa, que cai de paraquedas em 10 s. Uma por time a cada 6 min, a primeira já no começo. Só pousa no chão, a céu aberto e fora do spawn adversário; se o ponto não serve, vai para o mais próximo, a até 14 m.
  - A até 2,2 m dela, 3 s sem atirar nem recarregar enchem todas as BBs da principal e da pistola. Granadas, fumaças e torniquetes, não. Serve só ao time que chamou, quantas vezes quiser, por 2 min; depois some. No chão é sólida e segura BB.
  - O adversário não é avisado, mas vê o paraquedas. Bots não chamam nem vão até ela; os do time que passam ali também se enchem.
  - Na sala, quem hospeda decide e a posição sai do relógio da partida, igual para todos. Só os 6 min vieram do pedido; os outros valores são arbitrados. Teste: `tests/caixa.tscn`.
- **Local indicado** (botão do meio, `Hud._pings`): a marca aparece na visão dos membros do esquadrão de quem indicou, no ponto exato, por 12 s, com nome e distância; não aparece no mapa nem no minimapa. Vê-se através de paredes; fora da vista, uma seta na borda aponta o lado; pela luneta, a marca segue a imagem ampliada. Uma por pessoa: indicar de novo muda a anterior de lugar. Vale quem está de pé ou abatido, a até 300 m. Os bots do esquadrão tratam o lugar como suspeito por 20 s. Na sala, quem hospeda repassa só às pessoas do esquadrão. Os valores são arbitrados. Teste: `tests/indica.tscn`.
- Fora do UAV, o minimapa só mostra adversário marcado (tag). F marca quem está na mira e à vista; aparece para o time todo por 5 s, acompanhando o movimento. Bots do time também marcam quem veem com clareza, no máximo uma vez a cada 12 s cada um.
- Réplicas: M4, SR-25 e M249 soam como AEG (motor e estalo do pistão, mais grave quanto maior a caixa); o M24, como mola e pistão, sem motor, seguido do ferrolho. Gravações reais editadas, ver `CREDITOS.md`.
- Som 3D (`sfx.gd`, `web/som.js`): a direção usa HRTF, então dá para separar frente, trás e altura com fones. O som direto perde 6 dB a cada dobro da distância, mais 0,05 dB/m de mata; o eco da mata perde só 2 dB a cada dobro, e por isso de longe se ouve mais eco que tiro. Os agudos somem com a distância. Barricada ou morro no caminho abafa (5 dB se dá para contornar por cima, 11 dB se não). O zunido sai do ponto em que a BB passou. A voz da sala usa a mesma direção, eco e corte de agudos, e some a 45 m.
- Granada: estalo seco e agudo, em 3D. Acerto: duas batidas de metal a 0,2 s uma da outra, a segunda com um grave curto, e o tinido que some em menos de 1 s; só para quem derrubou o adversário, na hora do hit, com qualquer arma; dois de uma vez saem em sequência. Os dois são sintetizados em `sfx.gd` (`_crack`, `_confirm`), sem áudio de outros jogos. Teste: `tests/zb.tscn`.
- Passos: mudam com o piso (folhas secas, grama, terra, brita, madeira, metal, concreto) e com a velocidade; correr soa uns 5 dB mais alto e agachar, 7 dB mais baixo. Atravessar um arbusto farfalha. Valem para todos, até 45 m. Os bots não os ouvem.
- Arbustos: toda BB que entra num arbusto desvia, e as leves desviam mais (medianas de 13° com 0,20 g a 2,4° com 0,48 g em 1,6 m de mato). O sorteio viaja com o tiro, então o desvio é o mesmo em toda a sala.
- Volume: um limitador segura tiroteios, e o menu tem volume dos sons e das vozes. Base: Kolarik e outros, 2016 (nível, razão entre som direto e reverberante e espectro como pistas de distância). Os valores do eco, da mata e das barricadas são arbitrados.
- **Posse da maleta** (`maleta.gd`, `Match._possess`): uma maleta no centro do mapa. Ao fim do tempo, vence o time com mais pontos; pontos inteiros iguais são empate.
  - Pontos: o time que está com a maleta ganha 0,5 por segundo, só enquanto quem a carrega está dentro da Hot Zone do próprio time; fora dela, não ganha nem perde. Quem está sem ela perde 0,25 por segundo, também quando ela está no chão. Cada adversário eliminado (sem socorro a tempo) vale 2 pontos; o hit sozinho não vale.
  - Piso: a cada dezena alcançada (10, 20, 30...), esse valor vira o novo limite inferior do time.
  - Hot Zones (`hot.gd`): uma por time, círculo de 50 m de raio (40 m na fábrica e 30 m na cidade) na cor dele, que anda a 1 m/s por onde dá para passar (0,5 antes de os mapas dobrarem). Começam espelhadas, aos lados do centro do mapa. Aparecem no terreno, na tela com a distância e no mapa com o rumo. Quem hospeda as move, e a posição e as camadas vão a todos.
  - Camadas: para cada time, o mapa é dividido em anéis a partir do spawn dele, 4 se os spawns ficam a mais de 200 m um do outro (todos os mapas atuais) e 3 nos outros. A cada 45 s com a maleta, a zona do time perde a camada mais próxima do próprio spawn e se afasta; a cada 45 s sem ela, perde a mais distante e volta. Quando a posse troca, as duas zonas invertem o rumo na hora, a 2 m/s no primeiro trecho, e a exclusão recomeça do outro lado, de onde estava: quem foi até a última camada perde primeiro a última. A partida começa no meio da escala. Com a maleta no chão, a contagem para. Uma zona pega numa camada recém-excluída sai dela a 3 m/s, pelo lado liberado. A camada vale para o centro da zona. O limite aparece tracejado no mapa; avisos na tela dizem quando a zona inverte o rumo e quando perde uma camada.
  - Spawn adversário: a borda da zona fica a pelo menos 10 m da área dele. Nos mapas em que isso não cabe (cidade e fábrica pequenas, principalmente), o centro fica a pelo menos 45% da distância entre os spawns.
  - Pegar: passar a até 1,5 m. Soltar: B, ou SOLTAR no toque; quem soltou só pega de novo depois de se afastar 2,5 m. Quem é atingido a larga onde caiu.
  - Quem a carrega não corre, mas atira, arremessa e socorre.
  - Bip: a cada 3 s, com alguém ou no chão, ela pisca no mapa dos dois times e emite um bip em som 3D. Entre os bips, o mapa mostra o último lugar.
  - A maleta não entra nas áreas de spawn, onde ninguém pode ser atacado: volta ao centro. Também volta depois de 45 s esquecida no chão.
  - Bots: o mais próximo a busca; quem a carrega não é escalado para socorrer; o esquadrão de quem a carrega a leva para a zona do time e a acompanha, e o outro fica entre a zona e o adversário. O time sem ela só sabe onde foi o último bip; o esquadrão mais perto da zona adversária espera lá, se a maleta ainda não chegou.
  - 36 partidas simuladas de 8 x 8, de 10 min, em mapas médios, metade com camadas e metade sem, com os mesmos sorteios. Pontos do perdedor em relação aos do vencedor (medianas): 38% com camadas e 15% sem; na mata 42% e 10%, na fábrica 51% e 9%, na cidade 29% e 67% (6 partidas por mapa, muita variação). Quem pegou a maleta primeiro venceu 10 de 18 com camadas e 13 de 18 sem. Ainda há goleadas: em 5 de 18 o perdedor terminou com zero. Depois que a zona passou a voltar na hora e a evitar o spawn adversário (revisão 56), outras 18 partidas deram mediana de 32%, e quem pegou a maleta primeiro venceu 7.
  - Teste: `tests/zj.tscn`. Os valores são arbitrados.
- **Dominação em sequência** (`Match._chain`, `sequencia.gd`): cinco zonas em ordem, de A a E. Os dois times disputam o mesmo caminho, cada um a partir do seu lado: o Azul toma de A a E; o Amarelo, de E a A. Quem toma a última ganha na hora. Se o tempo acaba, ganha quem tem mais zonas; números iguais são empate.
  - Ordem: cada time só pode tomar uma zona por vez, a primeira da sua ordem que não é dele (`front`). Perder uma zona o faz voltar a ela. Tomar a do adversário passa por neutralizá-la, e enquanto está neutra o adversário precisa retomá-la antes de voltar a avançar.
  - Captura: conta quem está de pé dentro do círculo, maior que o do Domínio (9 m): 18 m na mata e 13 m na cidade e na fábrica, onde as zonas ficam mais próximas (`World.CHAIN_R`). O tempo cresce com o lugar da zona na ordem de quem toma (`chain_time`): de neutra a dominada, uma pessoa leva 14, 22, 30, 38 e 46 s da primeira à última; três ou mais, um terço disso; tomar a do adversário leva o dobro. Por isso a mesma zona demora tempos diferentes para cada time, e o tamanho é igual em todas: a última de um é a primeira do outro. Com gente dos dois times dentro, nada muda. Sem ninguém disputando, o que ficou pela metade se desfaz em até 40 s.
  - Caminho sorteado (`World.chain`): a zona seguinte é sempre a mais próxima das que faltam, os trechos têm tamanhos parecidos e não há curva fechada. C fica no centro, e D e E são B e A giradas 180 graus, como o terreno, então os dois times têm o mesmo caminho. Mapa pequeno de cidade ou fábrica que não comporta cinco zonas é sorteado de novo.
  - Na tela: as cinco zonas em linha, com destaque para a que se ataca (laranja) e a que se defende (branco), o que cada esquadrão de bots do time está fazendo e, dentro da zona que se ataca, quantos segundos faltam ou que há adversário dentro.
  - Comando dos bots, uma vez por segundo (`weigh`): sem nada a perder, um esquadrão toma a zona e os outros já vão à seguinte. Depois, calcula que parte do time deve atacar. Parte de 80%. Sobe com superioridade de gente, se a zona atacada é a última deles ou se o time neutraliza a deles antes de eles neutralizarem a sua (distância de quem está mais perto e o que já foi feito em cada uma). Desce por adversário visto perto da zona a defender, se ela está sendo tomada ou se é a última do time. Nos 150 s finais, quem tem mais zonas defende e quem tem menos ataca. Com 8 por time são dois esquadrões, então a conta dá os dois no ataque, um em cada lado ou os dois na defesa; com 12, são três.
  - O ataque sai com 60% da sua gente de pé e os esquadrões a até 55 m um do outro, ou depois de 20 s. Com menos de 35%, para e se reúne na zona que o time defende. Esquadrão de uma pessoa vai aonde ela vai, e os de bots completam.
  - 48 partidas simuladas de 8 x 8 em mapa médio, de até 15 min, com um time sob esse comando e o outro sempre todo no ataque: 27 vitórias a 20, um empate (favorável, mas compatível com acaso). Azul 23, Amarelo 24. Acabaram na última zona 16 de 16 na cidade, 13 de 16 na fábrica e 5 de 16 na mata; o resto, por tempo. Nenhum bot preso.
  - As 48 partidas acima são de antes das zonas maiores e da captura progressiva. Com elas, em 24 partidas iguais: 14 a 10 para o comando, Azul 10, Amarelo 14. Acabaram na última zona 7 de 8 na fábrica, 4 de 8 na cidade e 3 de 8 na mata. Nenhum bot preso.
  - Medido antes de fixar os valores: dividir o time ao meio por padrão perdeu de 18 a 6 para o que só ataca. Se a captura valesse por maioria, e não com a zona livre de adversários, defender não compensava (51 a 69 em 120 partidas).
  - Teste: `tests/sequencia.tscn`.
- **Zona única** (`hot.gd`, `Match._zone`): uma zona só, do mesmo tamanho das Hot Zones da Posse, que anda pelo mapa. Quem é eliminado volta. Ao fim do tempo, vence o time com mais pontos; pontos inteiros iguais são empate.
  - Pontos: 0,5 por segundo para o time com mais gente de pé dentro dela, qualquer que seja a diferença. Empate ou zona vazia não rende nada, e ninguém perde pontos. Abatido não conta, nem quem está numa área de spawn.
  - Começa na faixa do meio, à mesma distância dos dois spawns. Camadas como na Posse: a cada 45 s de domínio, ela perde a camada mais próxima do spawn de quem domina, que é a mais distante do outro, e vai na direção do adversário. Quando o outro time tem a maioria por 5 s seguidos, ela inverte o rumo na hora. Em empate ou vazia, a contagem para.
  - A borda não entra nas áreas de spawn; nos mapas pequenos o centro fica a pelo menos 30% da distância entre os spawns.
  - Na tela: quantos de cada time estão dentro e quem pontua. A zona tem a cor de quem pontua, branca se ninguém.
  - Bots: todos os esquadrões entram. Em maioria, abrem-se em arco do lado do adversário e acompanham a zona; em minoria, vão para o meio dela. Em combate, quem está dentro não sai.
  - 12 partidas simuladas de 8 x 8, de 10 min, 4 por cenário: Azul 7, Amarelo 5; o perdedor fez 54% dos pontos do vencedor (mediana). Uns 5 dos 8 de cada time ficam dentro em média. Nenhum bot preso.
  - Os valores são arbitrados. Teste: `tests/zona.tscn`.
- **Eliminação**: sem volta. Rodadas curtas, em geral de 30 s a 2 min entre bots.
  - Assumir um bot (`assumir.gd`, `Match.take_bot`): quem foi eliminado escolhe um bot de pé do próprio time (A e D, ou setas) e joga no lugar dele (Espaço; no toque, os quadros). Recebe o corpo como está: lugar, postura, classe, roupa, munição, granadas, torniquetes, quedas e supressão. A pistola vem com os carregadores reserva completos, porque o bot não os conta.
  - O bot sai da rodada, então o time não ganha ninguém. A pessoa entra no esquadrão dele e passa a conduzi-lo. Quem mirava ou tinha marcado o bot continua com a mesma informação.
  - Vale quantas vezes for preciso, enquanto houver bot de pé. Abatido, à espera de socorro, ainda não troca. Os bots adversários e os abatidos não podem ser assumidos.
  - A escolha aparece 1,3 s depois da eliminação. A câmera fica até 4 s com quem acertou e passa para o bot escolhido; mudar de bot a leva na hora.
  - Na sala, quem hospeda confirma; se duas pessoas pedem o mesmo bot, fica com a primeira. Teste: `tests/assumir.tscn`.

Ricochete não conta como hit. Fogo amigo é opcional.

- **Tiro em movimento**: cada BB ganha um desvio extra proporcional à velocidade (4,5 mrad por m/s em cada eixo; 1,3x no DMR e no Support, 1,8x no Sniper; `Roster.move_spread`). Mirar reduz a velocidade à metade e, com ela, o desvio. Depois de parar, a arma leva até 0,8 s para firmar. Não há cruz na tela: para precisão, a mira da própria arma. Vale para pessoas e bots. Valores arbitrados.
- **Stamina** (`stamina.gd`; barra embaixo, no centro): correr gasta a barra inteira em 10 s. Depois de 3 s sem correr ela começa a voltar, e leva 10 s de vazia a cheia. Cada raspão recomeça os 3 s de espera. Cada pulo gasta 1/4. Vale para pessoas e bots, em todos os modos e no estande. A pessoa só corre para a frente (Shift + W): de lado, de costas ou na diagonal, Shift não muda nada, e ela anda sem gastar. No toque, o direcional corre até uns 25 graus do reto (`Player.RUN_CONE`).
  - Regras arbitradas: com menos de 1/4 não se pula; transpor um obstáculo sem pular não custa; depois de zerar, só se corre de novo com 10% da barra (4 s depois). Quem volta do spawn vem com ela cheia; o abatido descansa; quem assume um bot recebe a dele.
  - Bots: longe do contato correm até sobrar 40% e andam até encher; em contato, socorrendo, fugindo de granada ou buscando a maleta, usam tudo. Com pressa e sem fôlego, andam no passo de uma pessoa (3,2 m/s vezes a classe). Uma dupla com menos de 30% espera até 5 s antes do próximo lance.
  - Ofegante: com 25% da barra ou menos, mirar faz a mira subir e descer no ritmo da respiração (42 por minuto), até a barra voltar a 30%. Oscila até 0,9 grau em pé, 0,6 agachado e 0,4 deitado com a barra vazia, e 60% disso perto dos 30%. Não dá para prender o ar nesse estado, e ouve-se a respiração. Bots ofegantes erram 1,6 vez mais a mira. Valores arbitrados em `Player.GASP`.
- **Pulo e transposição** (`vault.gd`, Espaço; PULAR no toque): o pulo sobe uns 45 cm. Com um obstáculo de 0,45 a 1,25 m de altura e até 1,5 m de espessura logo à frente (tora, sacos de areia, mureta, barreira, caixote), a pessoa passa por cima em 0,5 a 0,8 s. Quem pula correndo um pouco antes ainda o agarra.
  - Precisa caber do outro lado, que pode ficar até 1 m mais baixo. Não passa por janelas nem por cima de carros.
  - Na transposição a arma baixa: não atira, não mira nem arremessa. No ar dá para atirar, com a dispersão de quem corre. A queda faz barulho.
  - Quem socorre ou puxa não pula. Quem é atingido no ar cai no chão livre mais próximo. Bots não pulam. Valores arbitrados.
- **Tiro sem mirar**: a BB nasce na ponta visível do cano e vai para o ponto que está no centro da tela, perto ou longe. A queda é compensada só até a distância do zero da réplica; além dela, a BB cai como na mira. A dispersão continua. A torre (setas) só vale na mira. Com parede no caminho do cano, a BB nasce deste lado.
- **Granada** (`nade.gd`, tecla G): só o Assault leva a de BBs, duas por vida. Vai no máximo a 20 m do ponto do arremesso, contando quique e rolagem; de uma torre, perde o embalo nesse limite e cai. Quica no cenário e, 2 s depois do primeiro toque em algo (chão, parede, árvore), solta 50 BBs de 0,25 g a 1,0 J em direções sorteadas. No chão, as que iriam para baixo saem para cima. Elas quicam e só somem meio segundo depois de parar no chão; o ricochete não vale hit. Só acerta BB direta, e parede protege; quem está em cima dela é sempre atingido. Vale para quem arremessou; companheiros, só com fogo amigo. Alvo em pé, em 400 explosões por distância: 71% a 2 m, 45% a 3 m, 22% a 5 m, 10% a 8 m. Os bots arremessam contra quem está abrigado a 7 a 20 m e fogem das que caem perto.
- **Fumaça** (`smoke.gd`, tecla G): só o Support leva, duas por vida, no lugar da pistola. Mesmo arremesso da outra granada; em vez de BBs, 2,5 s depois do arremesso abre uma nuvem de uns 9 m de largura e 4 m de altura em 2 s, que dura 25 s e se desfaz nos últimos 6 (valores arbitrados). Não passa por paredes, e as BBs a atravessam.
  - Vista: para a pessoa, a nuvem encobre no máximo 80% da imagem. Para os bots, a vista na linha que cruza a fumaça cai até 20% do normal (`Smoke.FLOOR`), pela mesma conta do desenho; duas nuvens não passam disso. O que o bot já tinha percebido cai na mesma medida: ele perde o alvo e precisa achá-lo de novo. Fora dessa linha nada muda.
  - Os bots de Support a jogam para cegar o adversário que vê um abatido, um companheiro que atravessa em campo aberto ou alguém sob fogo sem abrigo (`Bot._screen`). Ela cai na linha entre os dois, a 4 m do adversário ou, se o braço não alcança, a no máximo 16 m dele. Nunca cai a menos de 8 m de alguém do próprio time, contando para onde ele corre. Valores arbitrados.
  - Na sala vai a mesma semente da granada, e a nuvem é igual em todas as máquinas.
- **Torniquete** (`match.gd`, `_care`): quem leva um hit, de BB ou de granada, fica agachado, com a mão levantada, pedindo "médico!" ou "ajuda!" a cada 11 a 15 s. A contagem cai a cada queda: 30 s, 20 s, 10 s e, da quarta em diante, 5 s (`Match.BLEED`). A conta zera na volta à base; para valer pela partida inteira, `Match.FALLS_RESET = false`. Não atira, não conta no ponto e não leva outros tiros. Olha em volta e se arrasta a 0,4 m/s (`Match.CRAWL`), 0,6 s depois da queda, menos enquanto é puxado ou recebe o torniquete.
  - Cada jogador tem 3 torniquetes por vida, só para companheiros. Segurar T por 5 s, a até 2,2 m e com a mira no abatido, o devolve ao jogo no mesmo lugar, com a munição que tinha. Soltar, ou ser atingido, cancela sem gastar. Durante a aplicação a contagem para e quem socorre não anda nem atira.
  - Segurar X puxa o abatido, a 45% da velocidade de quem puxa, sem correr nem atirar. Ele segue o caminho de quem o puxa, inclusive por portas e escadas. A contagem continua.
  - A contagem aparece para o abatido e, a até 20 m, para os companheiros. De mais longe, só uma cruz, também no minimapa. O adversário não vê nada disso, mas ouve os gritos.
  - Eliminação: quem não é socorrido a tempo sai da rodada; o time perde quando não sobra ninguém de pé.
  - O bot abatido se arrasta para trás da cobertura (`Bot._pick_den`, `Bot.refuge`): um lugar a até 9 m em que nada do corpo apareça para quem o derrubou nem para os adversários conhecidos, e com espaço escondido ao lado para quem vem socorrer. Prefere o mais perto, a cobertura melhor (`Nav.TIERS`) e o lado dos companheiros. Se nenhum dá tempo, vai na direção do mais próximo. Já escondido, fica parado; também para quando o socorrista chega a 2,5 m, que então o puxa até uns 6 m para um lugar assim, se ainda estiver à vista. Em andar de cima, não sai do lugar.
  - Medido no Domínio 8 x 8, antes e depois: dos que caem à vista de quem os derrubou, saem dela sozinhos de 22% para 57% na mata e de 47% para 78% na cidade; abatidos socorridos, de 37% para 42% na mata e de 45% para 51% na cidade; socorristas atingidos durante a ida ou até 5 s depois, cerca de 30% em todos os casos.
  - Na sala, a pessoa manda a própria posição e quem hospeda limita o ritmo.
  - Bots: um por abatido, do mesmo esquadrão (até 50 m), e os outros fecham em volta. Antes de ir, cada um dos quatro mais próximos avalia o risco (`Bot.aid_cost`): tempo até chegar, metros do caminho à vista de adversário visto ou ouvido nos últimos 10 s, se quem derrubou ainda vê o abatido e quantos companheiros dão cobertura. Se o caminho direto é exposto, tenta dois desvios por trás. Com tempo de sobra, espera uma chance melhor; perto do fim, aceita mais risco. Em menor número, primeiro equilibra a luta. Vai até onde o abatido que se arrasta vai estar. Vai o de menor risco; se nenhum serve, o time segue lutando e refaz a conta a cada segundo. No caminho, larga o socorro se fica sob fogo ou se um adversário próximo o encara sem cobertura. Outro esquadrão só ajuda se o dele não pode, a até 25 m (40 m se o dele caiu inteiro). Puxam o abatido à vista para trás de uma cobertura próxima (até uns 5 s de puxada), só se os dois ficam menos tempo expostos do que aplicando ali mesmo. Quem puxa segue além da cobertura (`Bot._tow`), porque o abatido vem 1 m atrás; sem lugar para puxar, dá a volta para aplicar do lado escondido. Escondido com o abatido e sem tiros passando perto, termina mesmo com adversário à vista. Os companheiros atiram primeiro onde acham que está quem derrubou o abatido (`Squad.aid_fire`). Sobem escadas para socorrer.
  - Medido no teste `zq`, abatido à vista com cobertura ao lado: os dois escondidos durante o torniquete em 0 de 6 casos antes e 5 de 6 depois. Em 84 partidas de 8 x 8 no Domínio (mata, cidade e fábrica), a IA nova contra a anterior na mesma partida: idas que terminam em socorro, 52% contra 50%; abatidos socorridos, 52% contra 54%; socorrista atingido no caminho, puxando ou aplicando, 9,9% contra 8,1%; vitórias, 39 a 45. A anterior contra ela mesma varia de 8,0% a 8,5% em socorristas atingidos e de 52% a 57% em socorridos: no conjunto da partida, a diferença é pequena ou nenhuma. Ficar escondido com ele uns segundos depois do torniquete, sem lutar, pareceu piorar as vitórias (medida menos confiável) e saiu.
  - Partidas simuladas de 8 x 8 no Domínio, antes e depois da avaliação de risco (12 na mata e 8 na cidade): o socorrista era atingido durante a ida ou até 5 s depois em 64% e 60% das idas, e passou a 28% nos dois cenários. Os socorridos ficaram estáveis: de 35% a 47% antes, de 36% a 44% depois.
- **Killcam**: começa na eliminação, não no hit. A visão vira 1,3 s para quem acertou e depois acompanha essa pessoa até a volta, mesmo que ela seja eliminada. Na Eliminação, em que ninguém volta, passa para o bot que pode ser assumido depois de 4 s, ou para um companheiro quando ela cai.

### Repetir a partida
- No fim, o menu oferece "Repetir a partida": mesmo mapa (mesma semente), modo, tempo, classe e tamanho dos times. O placar zera e os bots são sorteados de novo.
- Na sala, todos voltam ao saguão e quem hospeda vê o botão ao lado de "Começar". Vale a classe e o time que cada um tiver escolhido ali; as regras são as da última partida. "Começar" sorteia outro mapa.

## IA
**Time (`squad.gd`)**: junta o que todos viram e ouviram e se divide em esquadrões fixos de 4 (Alfa, Bravo, Charlie). O último fica com o resto, e ninguém fica sozinho (5 = 3 + 2). As classes se misturam, e na sala cada pessoa escolhe o seu (abaixo). A divisão sai da lista de jogadores, então é igual em todas as máquinas.
- Quem conduz: a pessoa do esquadrão, se está de pé; senão, um bot. O esquadrão de uma pessoa vai aonde ela vai; o de bots escolhe um ponto, de preferência sem outro esquadrão do time.
- Em marcha: dois aos lados, a uns 4 m, e um na retaguarda; em rua estreita, em fila por onde passou quem conduz. Cada um olha para um lado. Bot que conduz anda ou espera quando alguém fica para trás.
- Parado: fecham um círculo de 4 a 5 m, cada um com um setor, e usam o abrigo mais próximo.
- Perto do adversário, ou de um objetivo dele, avança por lances (`_hop`): a dupla de trás escolhe o próximo abrigo antes de sair, corre até ele e para; a outra dupla cobre, já abrigada. Só então trocam. Cada lance passa 13 m da dupla da frente, ou 8 m com o adversário a menos de 42 m.
- Antes do lance, compara o caminho direto com um desvio para cada lado e conta os metros à vista de quem se sabe onde está. Mais de 4 m descobertos (8 m com fogo de cobertura) e a dupla espera, por até 9 s. Quem espera segura ou suprime o foco.
- A regra vem do manual FM 7-8 do Exército dos EUA, capítulo 4: escolher o próximo abrigo antes de se mover, corridas curtas e uma parte cobrindo a outra. As distâncias acima são arbitradas.
- **Avançar, segurar ou recuar** (`_judge`, uma vez por segundo, para o esquadrão inteiro): compara a força dos dois lados perto do contato (`_odds`). Conta gente a até 35 m e adversários que o time viu ou ouviu, supondo que onde há um há até três. Vale mais quem está abrigado ou mais alto, e menos quem está sob supressão ou atacado por dois lados.
  - Força de 1,2 ou mais: avança. Com 1,5, vai por lances até 20 m do adversário. Entre 0,6 e 1,2: segura, todos em volta do mesmo ponto, com metade suprimindo e metade nos lados e nas costas, sem abrigo mais de 6 m à frente. Abaixo de 0,6: recua uns 24 m por lances, uma dupla cobrindo a outra, até outro esquadrão, uma bandeira do time ou a base. A menos de 13 m do adversário não recua.
  - Aceita menos força quem defende o que já é do time, quem disputa a maleta, quem está atrás nas bandeiras e quem já segura há mais de 15 s, para a partida não travar. Fora do Domínio, um esquadrão desfalcado espera pelos seus até 25 s, e na Eliminação até 60 s em minoria.
  - Não vale para o esquadrão de uma pessoa (os bots a seguem), para quem vai socorrer alguém nem para quem carrega a maleta. Limites arbitrados em `Squad.PUSH`, `GIVE`, `STRONG` e `PRESS`.
  - Medido em 120 partidas de 8 x 8 contra a IA anterior: em minoria, foi para cima em 26% do tempo (antes, 32%), recuou em 23% (antes, 15%) e teve alguém isolado em 12% (antes, 17%). Vitórias empatadas, 64 a 56. Teste: `tests/julga.tscn`.
- Chegando à distância de combate, o esquadrão se desloca em bloco e cada um luta a até 13 m do centro. Support e quem já vê o foco suprimem; quem segura cobre o foco, os lados e as costas. O flanco em dupla é raro e não existe na Posse nem na defesa; quem flanqueia é um esquadrão inteiro (ver Manobra).
- **Esquadrão aberto**: ao escolher abrigo, cada bot evita o que fica a menos de 11 m de um companheiro (`Squad.GAP`) e prefere o que vê a ameaça de outro ângulo, até 16 m dos seus. Só vale entre abrigos que servem: sem outro, fica perto. No lance, cada um da dupla corre para um lado. Se alguém já cobre o foco, os outros vigiam os lados e as costas.
- **Manobra** (`_maneuver`): dois esquadrões contra o mesmo adversário, ou a caminho do mesmo lugar pelo mesmo lado. Um o fixa e o outro vai inteiro até uns 30 m do lado dele, por até 60 s, e ataca assim que os dois estão a mais de 60 graus. Quem fixa pode ser o esquadrão de uma pessoa.
  - Só sai se quem fixa tem pelo menos 3 de pé e não está em desvantagem, e se há um caminho de até 90 m (45 na Posse) com no máximo 20 m à vista de quem se conhece. Na Posse, só contra quem está com a maleta. Um esquadrão de cada vez.
  - Medido em 256 partidas de 8 x 8 contra a IA anterior: companheiro mais próximo a 8,5 m (antes, 7,5); dois esquadrões a mais de 50 graus um do outro em 41% do tempo (antes, 36%); exposição igual. Vitórias 122 a 134, compatível com acaso (metade delas com o lance mais largo, depois estreitado; só com os valores atuais, 57 a 71). Dois terços das manobras chegam ao lado.
  - Espalhar mais a marcha e afastar os postos de tiro perdia partidas e não abria o esquadrão. Teste: `tests/manobra.tscn`.
- Com uma pessoa conduzindo e contato recente, os bots a acompanham de abrigo em abrigo, junto do lugar que lhes cabe.
- O estudo do lance olha um abrigo por quadro, para não travar a imagem.
- **Rota alternativa** (`_detour`): o time lembra por 90 s onde os seus caíram e de onde veio o disparo, que o próprio abatido avisa. Se um terço do time (2 de 4, 3 de 8, 4 de 12) caiu a até 13 m de um ponto do trajeto, um esquadrão inteiro contorna esse ponto e chega pelo lado de quem atirava, a uns 32 a 44 m dele. Vai em marcha, enquanto o outro, se vai ao mesmo objetivo, segura a frente e espera. Só contorna quem tem pelo menos três juntos e quando a rota, somando metros, quedas e adversários conhecidos, sai melhor que a direta. Com uma pessoa conduzindo, quem escolhe o caminho é ela. Valores arbitrados. Teste: `tests/zo.tscn`.
- Quem volta do spawn espera até 7 s por um companheiro que também vai voltar e corre até o esquadrão; se a maioria está longe, os outros esperam.
- Na tela: painel com nome, classe, direção e situação dos seus, que aparecem em verde no terreno e no minimapa. O Tab mostra o esquadrão de cada um.
- Em 32 partidas simuladas de 8 x 8: 97% do tempo a até 20 m do centro do esquadrão (sem os esquadrões, 66% na mata e 78% na cidade) e cerca de 250 graus do horizonte vigiados pelo grupo (antes, 145). Azul 17, Amarelo 15. Teste: `tests/ze.tscn`.

**Indivíduo (`bot.gd`)**, 5 vezes por segundo:
- Enxerga por cone de visão, distância, postura, movimento e folhagem no caminho. Ouve tiros com posição aproximada. Não sabe onde você está sem ver, ouvir ou ser avisado (exceção: na Eliminação, depois de 35 s sem contato, o rádio dá uma pista com erro de até uns 16 m).
- Escolhe o abrigo em três níveis (`Nav.TIERS`): 1, construção (quina, janela, parapeito, trincheira); 2, objeto firme (veículo, contêiner, muro, concreto, sacos de areia); 3, o que cobre pouco (paletes, tábuas, caixotes, toras, árvores). Por um nível 1 anda até 11 m a mais do que por um nível 3; sob fogo, metade disso. Só serve o que de fato tapa a linha até a ameaça, e arbusto não conta. Espia inclinando o corpo e recolhe. Teste: `tests/zi.tscn`.
- BB que passa perto gera supressão: recolhe mais, espia menos e erra mais. Você também sofre: cada raspão borra a visão e dá um tranco na mira. Conta a distância da BB ao corpo: máximo colada, zero a 1,5 m. Sniper, DMR e a M249 assustam o dobro por tiro (a M249, sem aumentar o tranco na mira). BB que para no abrigo vale metade. Rajada soma, e a visão limpa em até 4 s. Valores arbitrados em `Roster.supp_gain`, `Roster.flinch` e `BBManager.graze`; teste em `tests/zu.tscn`. Enquanto durar a supressão, a mira do jogador também treme (`Player.SHAKE`): cerca de 1,3 grau eficaz em pé e 0,6 deitado, no máximo de supressão; deitar e prender o ar só reduzem. Medida em `tests/mira.tscn`.
- Compensa queda e movimento do alvo com a tabela balística da própria arma, mais um erro humano conforme o nível.
- Agachado, o topo da cabeça fica a 1,00 m e os olhos a 0,85 m, no desenho e na área de acerto, para bots e pessoas (`Player.LOW`, `Player.EYE`). Os covers baixos têm pelo menos 1,10 m (`World.COVER`), então nada da cabeça aparece. Teste: `tests/zg.tscn`.
- Fogo de supressão (`_guess`): sem ver ninguém, atira onde acha que o adversário está ou vai aparecer. Usa só o que o time viu ou ouviu: o último lugar conhecido, para onde ele ia, as bordas dos abrigos que ele alcançaria desde então ou, com tudo tapado, o ponto visível mais próximo. Se o lugar está à vista e vazio há mais de 3 s, procura outro. Os companheiros repartem os pontos, e cada um troca a cada 1,5 a 3 s.
  - Quem suprime atira até 14 s depois do último contato (Support 25, DMR 6, Sniper 4); quem segura uma posição, até 8 (20, 5 e 4). Guarda um carregador para quando vir alguém. Valores arbitrados em `Bot.BLIND`. Teste: `tests/za.tscn`.
- Não atira com companheiro na linha.

**Dificuldade**: o jogo só tem a Realista. Recruta, Veterano e Elite saíram do menu e ficam como régua e para testes: dão a todos os bots a mesma habilidade (erro de mira, reação, visão, recuperação da supressão, leitura do vento e rapidez do giro). Teste: `tests/zl.tscn`.
- **Realista**: cada bot sorteia a sua numa curva normal, com média no Veterano. Metade fica perto dele, uns 5% abaixo do Recruta e uns 5% acima do Elite; ninguém passa de 2 desvios. O sorteio não equilibra os times. Desvio arbitrado (`Roster.REAL_SD`).
- **Highlander**, só na Realista: 1 ou 2 bots por time (no máximo 1 com menos de 4 bots), sorteados à parte da habilidade. Não acusa o hit e grita "não pegou, hein!"; só cai com 3 hits dentro de 2 s, de qualquer adversário, contando BB de granada. Daí em diante é um abatido como os outros. O hit não acusado o assusta como um raspão colado no corpo e não dá ponto nem som de acerto; quem acertou lê o grito na tela. O jogo não diz quem é highlander. Cada um mantém a mesma voz na partida, diferente da dos outros.

Medição em lote: `godot --headless --path . --fixed-fps 60 -s tools/simulate.gd -- dominio 8 Realista 1300 1`

## Roupas
30 estampas para todas as classes e 13 ghillies para o Sniper: Novritsch (7 cores), Oak Master (4) e KTN (2). As cores do MultiCam vêm da paleta publicada na Wikipédia; as demais são aproximações minhas. Os bots sorteiam a roupa. Os times se distinguem só pelas braçadeiras.

## Recarga (`recarga.gd`)
Cada arma recarrega segundo a mecânica dela, na primeira pessoa e no boneco, na duração de `Roster` (que não mudou):
- **M4** (2,4 s): a esquerda tira o carregador, busca o novo no colete, encaixa, dá um tapa na base e bate na trava do ferrolho.
- **SR-25** (2,8 s): troca o carregador e puxa a alavanca de manejo para trás.
- **M249** (6,5 s): abre a tampa, troca a caixa, deita a fita na bandeja, fecha a tampa e puxa o ferrolho com a direita.
- **MP5** (2,4 s): prende a alavanca atrás, troca o carregador e solta a alavanca com um tapa.
- **Dragunov** (2,8 s): troca o carregador com a esquerda e puxa o ferrolho com a direita.
- **PKM**: como a M249, com a fita entrando pela direita. **SRS**: como o M24, com a arma à frente, porque o carregador fica atrás do punho.
- **M24** (3,2 s): a direita abre o ferrolho e o segura atrás, a esquerda troca o carregador, a direita fecha.
- **Pistola** (1,8 s): o carregador vazio cai sozinho, a esquerda traz o novo e puxa o ferrolho.
- Quem recarrega mirando sai da mira e volta a ela no fim. Perto da parede, recarrega com a arma erguida. Agachado ou deitado, o cano do boneco não sobe. Interrompida (troca de arma, torniquete, hit), as mãos voltam em 0,15 s.
- Som: um por gesto (`Recarga.SOUND`), disparado quando o movimento chega nele; montados por `tools/recarga.py`. Os outros ouvem em 3D, cada vez menos com a distância e com paredes no caminho. Interrompida, a recarga se cala. Os bots não reagem a esse som.
- Na sala vai só um bit, "está recarregando"; cada máquina faz o movimento.
- Teste: `tests/zd.tscn` (`ZD_SALA=1`, sem `--fixed-fps`, para a sala; `ZD_IMG=1` para imagens).

## Peso das armas (`heft.gd`)
A arma segue o olhar por uma mola amortecida: fica para trás no giro, passa um pouco do ponto e assenta. Também fica para trás quando o corpo arranca, para, pula ou cai. Da mais leve à mais pesada: Assault, DMR, Sniper, Support (a pistola é a mais leve de todas). [arbitrado]

| Giro de 40 graus em 0,15 s | Assault | DMR | Sniper | Support |
|---|---|---|---|---|
| Maior atraso | 3,0° | 4,7° | 6,8° | 10,0° |
| Passa do ponto | 0,08° | 0,41° | 1,06° | 2,17° |
| Assenta (menos de 0,1°) em | 0,10 s | 0,35 s | 0,68 s | 1,07 s |
| Levar ao olho | 0,20 s | 0,25 s | 0,28 s | não mira |

- O olhar não tem atraso: só a arma. A BB sai para onde o cano aponta, e a mira, o retículo e a imagem da luneta acompanham a arma.
- Com luneta o mouse já gira menos (dividido pelo aumento), e o atraso diminui junto.
- Vale para o jogador. Os bots têm tempos de reação e de mira próprios, que não mudaram. Os outros não veem o atraso no boneco.
- Teste: `tests/peso.tscn`.

## Escolher o esquadrão na sala (revisão 85)
- No saguão, cada pessoa escolhe Alfa, Bravo ou Charlie: no mesmo, jogam juntas; em esquadrões diferentes, cada uma conduz os seus bots. A lista mostra quem está em cada um e quantos bots o completam.
- Até 4 pessoas por esquadrão. Quem entra vai para o Alfa; cheio, para o seguinte. Ao trocar de time, fica no de mesmo nome, se há vaga.
- A escolha das pessoas vem antes da divisão em 4: dois separados sem bots ficam um em cada; três separados com 5 bots, 3 + 3 + 2. Só existem os esquadrões usados.
- Muda no saguão, não no meio da partida, e continua valendo nas seguintes.
- Na rede: `squad` em cada pessoa e no plano da partida; quem hospeda confere a vaga. Teste: `tests/escolha.tscn`.

## FOB, base avançada (revisões 83 e 87)
- Montada pelo mapa (M), na hora, a até 100 m da última zona que o time tomou e ainda é dele. Sem nenhuma, ou nos modos sem zonas a tomar (Posse e Zona única), conta do próprio spawn. Não existe na Eliminação, em que ninguém volta.
- Uma por time a cada 4 min, a primeira já no começo. Só há uma no campo: a nova substitui a anterior. Só no chão, a céu aberto e com passagem de um lado; se o ponto não serve, vai para o mais próximo, a até 14 m.
- 100 tiros do adversário a destroem. Não contam granada, ricochete nem tiro do próprio time. Destruir não adianta a próxima. O dono é avisado do ataque; quem mira nela vê quanto resta.
- O adversário só a vê no mapa depois de localizá-la: alguém do time a vê a até 90 m, ou três voltas nela a denunciam. Vale igual para pessoas e bots, e o time é avisado.
- Eliminado, a pessoa escolhe base (B) ou FOB (F), e a escolha vale até ser mudada. O tempo de espera é o mesmo. Se ela cai durante a espera, volta na base.
- Os bots sempre renascem nela. No time com uma pessoa, só pessoas a montam; time só de bots monta a sua. Sem contato por perto, até três bots que a vejam a menos de 70 m param a 38 m e atiram até ela cair; o Sniper não.
- A FOB entra na escolha dos esquadrões de bots (`Squad.raid_worth`, `guard_worth`). No Domínio concorre com cada bandeira, e um segundo esquadrão só vai junto quando não há zona a tomar que valha mais; nos outros modos, com o objetivo do modo, no máximo um esquadrão por FOB e sempre sobra um no objetivo. Ir destruir a deles vale mais se ela está localizada, perto do caminho, sendo usada, danificada ou com o adversário em menor número; vale menos se está longe ou guardada. Quem passa 75 s sem acertar desiste por outros 75 s. Defender a própria só entra enquanto atiram nela: guarda por precaução custava partidas.
- Medido, 8 x 8, 10 min, contra a IA da revisão 83, trocando de lado: a versão final fez 10 vitórias, 1 empate e 5 derrotas em 16. Com base 0,7 em vez de 0,5 eram 5, 1 e 10: os bots largavam o objetivo. Amostra pequena; não prova que joga melhor.
- Na sala, quem hospeda decide; a posição e a destruição vão por aviso, e os tiros levados, no estado.
- Vieram do pedido: 100 m, 4 min, 100 tiros, a escolha ao morrer e a preferência dos bots. O resto é arbitrado. Teste: `tests/fob.tscn`.

## Campo de visão (revisão 80)
- Padrão de 95° na horizontal em tela 16:9 (63° na vertical). Antes era fixo: 102° (70°). O menu ajusta de 80° a 110°, na hora, e guarda no aparelho.
- Mirar aproxima na mesma proporção em qualquer campo. O aumento dentro da luneta não muda; só o tamanho da lente na tela.
- Sensibilidade, peso da arma e balística não dependem dele. A câmera de quem foi eliminado também não.
- Teste: `tests/fov.tscn`.

## Distância mínima
DMR 20 m, Sniper 30 m, do cano ao impacto. Hit de mais perto não vale e o jogo avisa. Todas as classes, menos o Support, levam pistola GBB: 1,0 J, BB de 0,25 g, 24 tiros, grupo de cerca de 45 cm a 20 m (arbitrado). Teclas 1 e 2. Os bots trocam sozinhos: DMR e Sniper dentro da distância mínima; o Assault, quando o carregador da M4 acaba com o adversário visto a menos de 16 m (arbitrado).

## Rede (`net.gd`, `web/net.js`)
- Quem cria a sala roda a partida inteira: bots, placar e a decisão de cada hit. Os outros controlam o próprio movimento e enviam pose (25/s) e tiros; recebem o estado 20 vezes por segundo.
- A BB leva a hora do disparo. Quem hospeda a adianta para compensar o atraso, até 0,3 s.
- Granada: vão o ponto e a velocidade do arremesso, e cada máquina refaz o mesmo caminho. Quem hospeda decide onde e quando ela explode e manda uma semente, da qual saem as mesmas 50 BBs em todas as máquinas.
- Caixa de suprimentos: vão o lugar e a hora da chamada; cada máquina calcula a descida e enche a munição da própria pessoa.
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
