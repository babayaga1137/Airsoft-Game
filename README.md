# AirsoftSim 0.11

Simulador de airsoft em Godot 4.8 com balística de BB calculada por forças, não por animação.

## Abrir
1. Baixe o Godot 4.8 (versão padrão, sem .NET) em godotengine.org.
2. Importar > escolha `project.godot` desta pasta > F5.

## Partida
Menu > Partida: cenário (mata, cidade do Oriente Médio ou fábrica abandonada), clima (sol, nublado, chuva, neve, neblina ou sorteado), classe, tamanho dos times, roupa, tamanho do mapa e modo. A dificuldade é uma só, a Realista. O design completo está em `DESIGN.md`.
A sensibilidade do mouse (10% a 300%; 100% é a original) fica no menu, que abre também no meio da partida com Esc, e é guardada no navegador. Com luneta, o giro continua dividido pelo zoom.
O campo de visão (FOV) também fica no menu: 80° a 110° na horizontal, em tela 16:9. O padrão é 95° (até a revisão 79 era 102°, fixo).
No estande, as teclas 1 a 5 trocam de arma. Q e E inclinam o corpo, Espaço pula ou passa por cima de obstáculos baixos, 2 saca a pistola (todas as classes, menos o Support), M abre o mapa inteiro, de onde se chama a caixa de suprimentos e se monta a FOB, G arremessa granada na partida (Assault) ou fumaça (Support), B solta a maleta (modo Posse), T (segurar) põe o torniquete no companheiro abatido e X (segurar) o puxa, F3 abre o hop-up com a simulação do voo (altura, alcance e desvio pelo vento, atualizados a cada ajuste) e F4 mostra o desempenho. Na Eliminação, quem foi eliminado assume um bot do time: A e D escolhem, Espaço assume.
Cada classe tem duas armas: M4 ou MP5, SR-25 ou Dragunov, M249 ou PKM, M24 ou SRS; M4 e MP5 aceitam drum mag.
Menu > Customizar armas (ou o botão embaixo da arma, na tela da partida): mira de cada arma (M4: ferro, red dot ou holográfica; SR-25: LPVO; M24: lunetas, que brilham para quem está longe), distância dela até o olho, altura do suporte, distância do zero, retículo, punho e cor, com a vista pela mira ao lado. Fica guardado neste aparelho.
Quando a partida acaba, "Repetir a partida" começa outra no mesmo mapa e com as mesmas regras. Na sala, o botão aparece no saguão para quem hospeda.

## Jogar com amigos
Na versão de navegador: menu > Jogar com amigos > Criar sala, e passe o código de 5 letras. Quem entra pode colar o código com Ctrl+V (Cmd+V no Mac), mesmo copiado junto com a mensagem.
Todos abrem o mesmo endereço (servidor próprio, abaixo) ou o mesmo arquivo `servidor/AirsoftSim.html`, no Firefox ou no Chrome. Quem cria deve manter a janela visível.
No saguão, cada um escolhe o esquadrão (Alfa, Bravo ou Charlie, até 4 pessoas): o mesmo para jogar junto, outro para ir separado. Os bots completam as vagas.
Se a conexão falhar, uma faixa no alto mostra a etapa e o botão "Copiar detalhes".
O microfone é opcional: sem ele, a pessoa joga e ouve os outros. Com ele, fica aberto no saguão e na partida. Na partida, a voz perde volume com a distância e some a 45 m, para os dois times.

## Celular e tablet
Na horizontal, com controles de toque: o polegar esquerdo anda (até o fim, corre), o direito olha. O jogo entra sozinho no modo leve: resolução limitada, sem sombras e com neblina mais próxima. O mapa e a física são os mesmos.

## Versão para navegador
`servidor/AirsoftSim.html` abre com dois cliques no Firefox ou no Chrome, sem instalar nada. Aberto assim, usa o serviço público de salas do PeerJS.
Depois de mudar o jogo, `web/som.js` ou `web/net.js`, gere de novo, com o Godot 4.8 e os modelos de exportação instalados:

```
godot --headless --path . --import
mkdir -p /tmp/web
godot --headless --path . --export-release Navegador /tmp/web/index.html
python3 tools/monta_html.py /tmp/web servidor/AirsoftSim.html
```

## Servidor próprio (Railway)
`servidor/` entrega a página, junta os jogadores pelo código da sala e, se as duas redes não se ligam direto em 7 s, passa os dados do jogo. A voz é sempre direta entre os navegadores: em redes bloqueadas ela pode não funcionar.

Testar no computador: `cd servidor && npm ci && npm start` e abra http://localhost:8080.

No Railway:
1. New Project > Deploy from GitHub repo > este repositório. O `Dockerfile` da raiz é detectado sozinho.
2. Settings > Networking > Generate Domain. Esse é o endereço para mandar aos amigos.
3. Settings > Deploy > Healthcheck Path: `/saude`.
4. Mantenha uma réplica só, porque as salas ficam na memória. Cada nova publicação derruba as partidas em andamento.

Nenhuma variável é obrigatória: `PORT` vem do Railway e `MAX_CONN` (padrão 300) limita as conexões.

## O que a física calcula
Cada BB é uma esfera rígida com posição, velocidade e rotação, integrada por Runge-Kutta 4 (laboratório a 240 Hz; suas BBs a 120 Hz; BBs de bots a 30 Hz, com erro abaixo de 0,1 mm).

| Efeito | Modelo | Base |
|---|---|---|
| Arrasto | Cd varia com o Reynolds | Curva padrão da esfera (Clift, Grace e Weber, 1978) |
| Hop-up (Magnus) | Cl e aumento do Cd conforme w·r/v e Reynolds | Sareen, Hourigan e Thompson, 2024, Fig. 5, doi 10.1016/j.ijheatfluidflow.2024.109501 |
| Perda de rotação | Torque viscoso de camada limite laminar | Estimativa teórica |
| Ar | Densidade por altitude, temperatura e umidade; viscosidade | ISA, Tetens, Sutherland |
| Vento | Perfil com a altura e rajadas | Lei de potência 0,2. Na partida: um vento sorteado, trocado a cada 5 min, com rajada de até 10% |
| Impacto | Restituição, atrito de Coulomb e troca com a rotação | Esfera rígida |
| Folhagem | Todo arbusto no caminho desvia a BB. O ângulo cai com a quantidade de movimento e com o peso, e cresce com o caminho dentro do mato | Valores arbitrados: em média 4,6° para 0,25 g em 1 m de mato |
| Esteira | Força lateral aleatória | Valor arbitrado |

## Laboratório de balística
Menu inicial > Laboratório de balística. Usa o mesmo motor das partidas.

- Esquerda: parâmetros de lançador, projétil, ambiente e calibração. O "?" explica cada um, e a etiqueta diz se o valor é conhecido, medido ou estimado.
- Centro: vista 3D (arrastar gira, botão direito move, roda aproxima, clique no traço vai àquele ponto), linha do tempo e gráficos.
- Direita: telemetria, cenários (JSON e CSV), dispersão (Monte Carlo) e método com validação.
- "Usar no jogo" leva o hop e o ar do cenário para o estande. Energia, BB e cadência são fixas por classe fora do laboratório.
- Espaço reproduz ou pausa. Esc volta ao menu.

O CSV usa ponto e vírgula e vírgula decimal, para abrir direto no Excel em português.

## Onde ainda não é medido
- Cl e Cd foram lidos do gráfico, com erro de leitura estimado em 0,01 a 0,02. São de esfera lisa em canal de água, não de BB.
- Entre Re 1.000 e 27.500 (BB abaixo de uns 70 m/s) os coeficientes são interpolados.
- A escala "hop %" é uma convenção: o que vale fisicamente é a rotação em rpm mostrada no painel.
- Dispersão, folhagem e quique têm valores plausíveis, não medidos.

- Efeito Magnus inverso (Re perto de 100.000) e precessão de BB desbalanceada não são simulados.

Para calibrar com a sua réplica: Laboratório > Modo avançado > Calibração. Informe a altura do impacto em três distâncias
(por exemplo 30, 50 e 65 m), sem vento, com a velocidade do cronógrafo já configurada.

## Código
- `air.gd` atmosfera; `loadout.gd` réplica e munição; `bb.gd` física da BB; `solver.gd` previsão, zero e hop automático
- `bb_manager.gd` BBs em voo e colisões; `world.gd` cenários; `player.gd`, `bot.gd`, `hud.gd`, `hop.gd` e `hop_sim.gd` (F3), `panel.gd`, `main.gd`
- `lab.gd` interface do laboratório; `lab_view.gd` vista 3D; `chart.gd` gráficos; `params.gd` controles e explicações
- `scenario.gd` cenário e JSON; `track.gd` telemetria; `monte_carlo.gd` séries; `fit.gd` calibração; `validation.gd` testes
- Partida: `roster.gd` classes; `match.gd` regras; `squad.gd` IA do time; `bot.gd` IA individual; `nav.gd` caminhos e abrigos; `kit.gd` modelos 3D; `setup.gd` tela de preparação
- Peso e inércia da arma: `heft.gd` (valores por classe) e `player.gd` (`_heft_tick`, `aim_dir`). Teste: `godot --headless --path . --fixed-fps 60 tests/peso.tscn` (`PESO_IMG=1`, com xvfb, para imagens)
- Recarga de cada arma: `recarga.gd` (tempos e caminho das mãos). Teste: `godot --headless --path . --fixed-fps 60 tests/zd.tscn`
- Roupas: `wear.gd`, estampas em `camo/` geradas por `tools/camos.py`. Gritos em `audio/`, gerados com o modelo de voz Chatterbox (Resemble AI, licença MIT) por `tools/gritos.py` e `tools/abafa.py` (versão distante): para usar gravações próprias, troque os WAV mantendo os nomes.
- Sons das réplicas: `tools/tiros.py`, a partir de `tools/fontes/`. Autores e licenças em `CREDITOS.md`
- Som 3D: `sfx.gd` calcula distância, obstáculo e atraso; no navegador, `web/som.js` faz direção, eco e limitador. Teste: `godot --headless --path . tests/zt.tscn`
- Passos e folhagem: `steps.gd` (quando tocam), `World.surface()` (em que piso), `tools/passos.py` (montagem). Teste: `godot --headless --path . --fixed-fps 60 tests/zp.tscn`; em sala: `tests/zn.tscn`
- Granada: `nade.gd`. Teste de granada, killcam, dispersão em movimento e velocidades: `godot --headless --path . --fixed-fps 60 tests/zk.tscn`
- Explosão sem travar (nuvem e fumaça preparadas no começo da partida): `nade.gd` (`puff`, `warm`). Um material criado e solto a cada efeito é recompilado pela placa de vídeo toda vez: guarde-o em `static`. Teste, em sala: `godot --headless --path . --fixed-fps 60 tests/trava.tscn`
- Pistola nas classes e fumaça do Support: `smoke.gd` (nuvem e vista através dela), `match.gd` (`veil`), `bot.gd` (`_try_smoke`, `_quick_draw`). Teste: `godot --headless --path . --fixed-fps 60 tests/fumaca.tscn` (`FUMACA_R=0` só uma partida de bots; `FUMACA_IMG=mata` para imagens, com xvfb)
- Munição por classe: `roster.gd` (`mag`, `spare`, `last`). Teste: `godot --headless --path . --fixed-fps 60 tests/municao.tscn`
- FOB (base avançada): `fob.gd`, `match.gd` (`fob_spot`, `call_fob`, `fob_shot`, `fob_spawn`), `troca.gd` (base ou FOB) `squad.gd` (`raid_worth`, `guard_worth`) e `bot.gd` (`_siege`). Teste, sozinho, com bots e em sala: `godot --headless --path . --fixed-fps 60 tests/fob.tscn` (`FOB_PARTE=solo`, `lugares`, `bots`, `decide` ou `sala` para uma parte; `FOB_IMG=1`, com xvfb, para imagens)
- Mapa (M) e caixa de suprimentos: `mapa.gd`, `caixa.gd` e `match.gd` (`crate_spot`, `call_crate`, `_crates`). Teste, sozinho e em sala: `godot --headless --path . --fixed-fps 60 tests/caixa.tscn` (`CAIXA_IMG=mata`, com xvfb, para imagens)
- Stamina: `stamina.gd` (tempos), `player.gd`, `bot.gd` (`_can_dash`, `RESERVE`). Teste: `godot --headless --path . --fixed-fps 60 tests/stamina.tscn`
- Pulo e transposição: `vault.gd` (o que dá para passar) e `player.gd` (`jump`, `_vault_tick`); ponta do cano: `player.gd` (`muzzle`, `barrel`). Teste: `godot --headless --path . --fixed-fps 60 tests/zy.tscn`; a parte da sala, com `ZY_PARTE=4` e sem `--fixed-fps`
- Arma erguida por falta de espaço: `reach.gd`, `player.gd` (`_room_tick`) e `bot.gd` (`_room`). Teste: `godot --headless --path . --fixed-fps 60 tests/zx.tscn`
- Posse da maleta: `maleta.gd`, `hot.gd` (as Hot Zones, que andam pelo mapa) e `match.gd` (`_possess`). Teste: `godot --headless --path . --fixed-fps 60 tests/zj.tscn`; a parte da sala, com `ZJ_PARTE=3` e sem `--fixed-fps`
- Dominação em sequência: `world.gd` (`chain`, `set_chain`), `match.gd` (`front`, `_chain`) e `sequencia.gd` (quantos esquadrões atacam e defendem). Teste, com a sala: `godot --headless --path . --fixed-fps 60 tests/sequencia.tscn` (`SEQ_PARTE=mapas`, `regras`, `ia` ou `sala` roda só uma parte; `SEQ_IMG=mata`, com xvfb, para imagens)
- Zona única: `hot.gd` (`single`), `match.gd` (`_zone`) e `squad.gd` (`_split_zone`). Teste: `godot --headless --path . --fixed-fps 60 tests/zona.tscn`; a parte da sala, com `ZONA_PARTE=3` e sem `--fixed-fps` (`ZONA_IMG=1`, com xvfb, para imagens)
- Esquadrões: `squad.gd` (divisão, ordens) e `bot.gd` (formação). Teste: `godot --headless --path . --fixed-fps 60 tests/ze.tscn`
- Escolher o esquadrão na sala: `net.gd` (`choose_squad`), `setup.gd` (`_show_squads`) e `squad.gd` (`used`, `assign`). Teste: `godot --headless --path . --fixed-fps 60 tests/escolha.tscn`
- Abrigos e avanço por lances: `nav.gd` (`TIERS`, quinas), `bot.gd` (`_seek`, `bound`), `squad.gd` (`_hop`, `_study`). Teste: `godot --headless --path . --fixed-fps 60 tests/zi.tscn`
- Avançar, segurar ou recuar em esquadrão: `squad.gd` (`_judge`, `_odds`, `_hold`, `_fallback`). Teste: `godot --headless --path . --fixed-fps 60 tests/julga.tscn`
- Esquadrão aberto e manobra entre esquadrões: `squad.gd` (`_maneuver`, `_side_of`, `GAP`) e `bot.gd` (`_seek`). Teste: `godot --headless --path . --fixed-fps 60 tests/manobra.tscn`
- Fogo de supressão dos bots: `bot.gd` (`_guess`, `BLIND`). Teste: `godot --headless --path . --fixed-fps 60 tests/za.tscn`
- Rota alternativa depois de muitas baixas: `squad.gd` (`lost`, `killzone`, `_detour`). Teste: `godot --headless --path . --fixed-fps 60 tests/zo.tscn`
- Abatido, torniquete e puxar: `match.gd` (`_care`), `player.gd`, `bot.gd` (`_help`), `squad.gd` (`_medics`). Gritos de socorro: `tools/socorro.py`. Teste local, com bots e em sala: `godot --headless --path . --fixed-fps 60 tests/zq.tscn`
- Trocar de classe ao morrer: `troca.gd` (tela), `match.gd` (`pick_class`, `_change`), `become` em `player.gd` e `bot.gd`. Teste, sozinho e em sala: `godot --headless --path . --fixed-fps 60 tests/troca.tscn`
- Dificuldade Realista e highlanders: `roster.gd` (`draw_level`, `draw_hard`), `bot.gd` (`trait_of`), `match.gd` (`_deny`). Gritos: `tools/negou.py`. Teste: `godot --headless --path . --fixed-fps 60 tests/zl.tscn`
- Construções: `build.gd` (casas, torres, trincheiras; pisos em vários níveis e postos dos bots). Teste: `godot --headless --path . --fixed-fps 60 tests/zc.tscn`
- Fábrica abandonada: `factory.gd` (lotes, objetos, mata), `galpao.gd` (o galpão) e `predio.gd`. Teste: `godot --headless --path . --fixed-fps 60 tests/zfa.tscn`
- Clima: `clima.gd` (luz, céu, neblina, chuva, neve, sorteio) e `glare.gd` (brilho do sol e ofuscamento). Teste: `godot --headless --path . --fixed-fps 60 tests/clima.tscn`; imagens com `CLIMA_IMG=mata` (só alguns climas e o céu: `CLIMA_SO=nublado,chuva`)
- Pontos do Domínio: `world.gd` (`_triangle`, `set_flags`), `city.gd` e `factory.gd`. Teste: `godot --headless --path . --fixed-fps 60 tests/pontos.tscn`
- Segunda arma de cada classe (MP5, Dragunov, PKM, SRS) e drum mag: `roster.gd` (`EXTRA`, `PRIMARY`, `DRUM_*`). Teste, com a sala: `godot --headless --path . --fixed-fps 60 tests/armas.tscn` (`ARMAS_IMG=1`, com xvfb, para imagens)
- Peças das armas: `parts.gd` (o que existe e o que cada uma muda), `armory.gd` (tela), `reticle.gd`, modelos em `kit.gd` (`_optic`). Teste: `godot --headless --path . --fixed-fps 60 tests/pecas.tscn` (`PECAS_IMG=1`, com xvfb, para imagens)
- Brilho da luneta do Sniper: `glint.gd`. Teste: `godot --headless --path . --fixed-fps 60 tests/brilho.tscn` (`BRILHO_IMG=1`, com xvfb, para imagens)
- Repetir a partida: `main.gd` (`last`, `_repeat`) e `setup.gd` (`restore`). Teste, sozinho e em sala: `godot --headless --path . --fixed-fps 60 tests/repetir.tscn`
- Toque: `touch.gd`
- Voz e sala: `net.gd` e `web/net.js`; servidor: `servidor/server.js`
- Verificação: `godot --headless --path . -s tests/test_ballistics.gd`
