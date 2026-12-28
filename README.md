# AirsoftSim 0.1

Simulador de airsoft em Godot 4.8 com balística de BB calculada por forças, não por animação.

## Abrir
1. Baixe o Godot 4.8 (versão padrão, sem .NET) em godotengine.org.
2. Importar > escolha `project.godot` desta pasta > F5.

## O que a física calcula
Cada BB é uma esfera rígida com posição, velocidade e rotação, integrada por Runge-Kutta 4 a 240 Hz.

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

## Onde ainda não é medido
- Cl e Cd foram lidos do gráfico, com erro de leitura estimado em 0,01 a 0,02. São de esfera lisa em canal de água, não de BB.
- Entre Re 1.000 e 27.500 (BB abaixo de uns 70 m/s) os coeficientes são interpolados.
- A escala "hop %" é uma convenção: o que vale fisicamente é a rotação em rpm mostrada no painel.
- Dispersão, folhagem e quique têm valores plausíveis, não medidos.

Para calibrar com a sua réplica: cronógrafo com a BB em uso e a queda em três distâncias
(por exemplo 30, 50 e 65 m), sem vento. Os parâmetros ficam em `scripts/loadout.gd` e `scripts/bb.gd`.

## Código
- `air.gd` atmosfera; `loadout.gd` réplica e munição; `bb.gd` física da BB; `solver.gd` previsão, zero e hop automático
- `bb_manager.gd` BBs em voo e colisões; `world.gd` cenários; `player.gd`, `bot.gd`, `hud.gd`, `panel.gd`, `main.gd`
- Verificação: `godot --headless --path . -s tests/test_ballistics.gd`
