# AirsoftSim 0.10

Simulador de airsoft em Godot 4.8 com balística de BB calculada por forças, não por animação.

## Abrir
1. Baixe o Godot 4.8 (versão padrão, sem .NET) em godotengine.org.
2. Importar > escolha `project.godot` desta pasta > F5.

## Partida
Menu > Partida na mata: classe, tamanho dos times, roupa, tamanho do mapa, nível da IA e modo. O design completo está em `DESIGN.md`.
No estande, as teclas 1 a 5 trocam de arma. Q e E inclinam o corpo, F3 abre o hop-up e F4 mostra o desempenho.

## Jogar com amigos
Na versão de navegador: menu > Jogar com amigos > Criar sala, e passe o código de 5 letras.
Todos usam o mesmo `AirsoftSim.html`. Quem cria deve manter a janela visível.
O microfone é obrigatório e fica aberto no saguão e na partida. Na partida, a voz perde volume com a distância e some a 45 m, para os dois times.

## Celular e tablet
Na horizontal, com controles de toque: o polegar esquerdo anda (até o fim, corre), o direito olha. O jogo entra sozinho no modo leve: resolução limitada, sem sombras e com neblina mais próxima. O mapa e a física são os mesmos.

## Versão para navegador
`AirsoftSim.html` abre com dois cliques no Chrome ou Edge, sem instalar nada. Para gerar de novo:
Projeto > Exportar > Navegador (o Godot pede para baixar os modelos de exportação) e sirva a pasta por HTTP.

## O que a física calcula
Cada BB é uma esfera rígida com posição, velocidade e rotação, integrada por Runge-Kutta 4 (laboratório a 240 Hz; suas BBs a 120 Hz; BBs de bots a 30 Hz, com erro abaixo de 0,1 mm).

| Efeito | Modelo | Base |
|---|---|---|
| Arrasto | Cd varia com o Reynolds | Curva padrão da esfera (Clift, Grace e Weber, 1978) |
| Hop-up (Magnus) | Cl e aumento do Cd conforme w·r/v e Reynolds | Sareen, Hourigan e Thompson, 2024, Fig. 5, doi 10.1016/j.ijheatfluidflow.2024.109501 |
| Perda de rotação | Torque viscoso de camada limite laminar | Estimativa teórica |
| Ar | Densidade por altitude, temperatura e umidade; viscosidade | ISA, Tetens, Sutherland |
| Vento | Perfil com a altura e rajadas | Lei de potência 0,2 |
| Impacto | Restituição, atrito de Coulomb e troca com a rotação | Esfera rígida |
| Folhagem | Chance de tocar folhas proporcional ao caminho dentro do arbusto | Valores arbitrados |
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
- `bb_manager.gd` BBs em voo e colisões; `world.gd` cenários; `player.gd`, `bot.gd`, `hud.gd`, `panel.gd`, `main.gd`
- `lab.gd` interface do laboratório; `lab_view.gd` vista 3D; `chart.gd` gráficos; `params.gd` controles e explicações
- `scenario.gd` cenário e JSON; `track.gd` telemetria; `monte_carlo.gd` séries; `fit.gd` calibração; `validation.gd` testes
- Partida: `roster.gd` classes; `match.gd` regras; `squad.gd` IA do time; `bot.gd` IA individual; `nav.gd` caminhos e abrigos; `kit.gd` modelos 3D; `setup.gd` tela de preparação
- Roupas: `wear.gd`, estampas em `camo/` geradas por `tools/camos.py`. Gritos em `audio/`, gerados com o modelo de voz Chatterbox (Resemble AI, licença MIT) por `tools/gritos.py` e `tools/abafa.py` (versão distante): para usar gravações próprias, troque os WAV mantendo os nomes.
- Sons das réplicas: `tools/tiros.py`, a partir de `tools/fontes/`. Autores e licenças em `CREDITOS.md`
- Toque: `touch.gd`
- Voz e sala: `net.gd` e `web/net.js`
- Verificação: `godot --headless --path . -s tests/test_ballistics.gd`
