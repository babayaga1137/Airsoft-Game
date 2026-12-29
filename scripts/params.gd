class_name Params
extends RefCounted
## Definição dos controles do laboratório.
## Origem: C = física conhecida, M = medido em estudo, E = estimado ou arbitrado, U = escolha sua.

const TAGS := {"C": ["conhecido", "7ddc6a"], "M": ["medido", "22c3e6"], "E": ["estimado", "ff8a2a"], "U": ["entrada", "8b98a3"]}
const MATERIALS := {"ABS sem carga": 1.05, "PLA (bio leve)": 1.25, "Carga mineral média": 2.3, "Vidro": 2.5, "Carga mineral pesada": 3.6}

## [chave, título, mín, máx, passo, unidade, avançado, origem, explicação]
const SECTIONS := [
	["Lançador", [
		["type", "Tipo", ["AEG", "GBB", "HPA", "Spring"], "", false, "E", "Preenche valores típicos de variação entre disparos para cada mecanismo. São pontos de partida arbitrados: troque pelos do seu cronógrafo. O tipo não altera a física do voo."],
		["hold", "Ao mudar o peso, manter", ["energia", "velocidade"], "", false, "U", "Energia constante: BB mais pesada sai mais lenta. Velocidade constante: BB mais pesada sai com mais energia. Réplicas reais ficam entre os dois casos."],
		["energy", "Energia inicial", 0.1, 6.0, 0.01, "J", false, "C", "E = m·v²/2. Energia, velocidade e peso são sempre coerentes: mudar um recalcula os outros."],
		["speed", "Velocidade inicial", 20.0, 250.0, 0.1, "m/s", false, "C", "Velocidade na boca do cano com a BB em uso."],
		["fps", "Velocidade inicial", 65.0, 820.0, 1.0, "fps", false, "C", "A mesma velocidade em pés por segundo. Vale para a BB em uso, não para 0.20 g."],
		["height", "Altura de lançamento", 0.1, 10.0, 0.05, "m", false, "U", "Altura da boca do cano. Cerca de 1.5 m em pé, 0.9 m agachado, 0.25 m deitado."],
		["angle", "Ângulo de lançamento", -10.0, 45.0, 0.05, "°", false, "U", "Ângulo do cano acima da horizontal. 0.1° equivale a 1.7 cm a cada 10 m."],
		["spin_mode", "Definir rotação por", ["hop", "rpm"], "", false, "U", "Hop: percentual convertido em rotação por um modelo da borracha (estimado). RPM: valor físico direto, sem modelo."],
		["hop", "Intensidade do hop-up", 0.0, 100.0, 0.5, "%", false, "E", "Escala própria do simulador. O modelo supõe atrito constante da borracha, então a rotação cai com √(energia × massa)."],
		["rpm", "Rotação da BB", 0.0, 80000.0, 100.0, "rpm", false, "C", "Rotação ao sair do cano. É ela que gera a força de Magnus."],
		["axis_tilt", "Inclinação do eixo", -180.0, 180.0, 1.0, "°", false, "C", "0 = backspin (sobe), 180 = topspin (desce), 90 = sidespin para a direita, -90 para a esquerda. Hop torto dá alguns graus."],
		["disp", "Dispersão geral", 0.0, 5.0, 0.1, "x", false, "E", "Multiplica todas as variações entre disparos. 0 = réplica e BB perfeitas."],
		["sd_speed", "Variação de velocidade", 0.0, 6.0, 0.05, "m/s", true, "E", "Desvio-padrão entre disparos. É o que o cronógrafo mostra: meça o seu."],
		["sd_hop", "Variação do hop", 0.0, 20.0, 0.1, "%", true, "E", "Desvio-padrão da rotação entre disparos."],
		["sd_axis_deg", "Variação do eixo", 0.0, 15.0, 0.1, "°", true, "E", "Desvio-padrão da inclinação do eixo de rotação. Abre o grupo na lateral."],
		["sd_bore", "Erro angular do cano", 0.0, 5.0, 0.01, "mrad", true, "E", "Desvio-padrão da direção de saída. 1 mrad = 5 cm a 50 m."],
		["hop_gain", "Ganho do modelo de hop", 10.0, 300.0, 1.0, "", true, "E", "Constante que liga hop % à rotação. Ajustada para que cerca de 50% nivele 0.40 g a 2 J; não vem de medição."]]],
	["Projétil", [
		["mass_g", "Peso da BB", 0.12, 0.60, 0.01, "g", false, "C", "Mais massa perde velocidade mais devagar e sofre menos com o vento, mas exige mais hop. Digite qualquer valor para uma BB fora da faixa."],
		["diameter_mm", "Diâmetro", 5.5, 6.2, 0.01, "mm", false, "C", "Área frontal e volume. BBs de 6 mm medem em geral 5.95 mm."],
		["density", "Densidade", 0.8, 6.0, 0.01, "g/cm³", false, "C", "Densidade = massa / volume. Mudar aqui altera o peso."],
		["cd_fixed", "Usar Cd fixo", null, "", true, "U", "Desligado: Cd vem da curva da esfera conforme o Reynolds. Ligado: usa o valor abaixo em todo o voo."],
		["cd_value", "Cd fixo", 0.1, 1.0, 0.005, "", true, "U", "Só vale com 'Usar Cd fixo' ligado. O valor de manual para esfera lisa é 0.47."],
		["rough", "Rugosidade", 0.0, 120.0, 1.0, "µm", true, "E", "Superfície áspera antecipa a crise do arrasto. O ajuste é aproximado (tendência de Achenbach, 1974). Em BB polida o efeito é nulo: o Reynolds é baixo demais."],
		["tol_d", "Variação do diâmetro", 0.0, 0.05, 0.001, "mm", true, "E", "Desvio-padrão do diâmetro entre BBs."],
		["sd_mass", "Variação do peso", 0.0, 3.0, 0.05, "%", true, "E", "Desvio-padrão da massa entre BBs do mesmo pote."],
		["oval", "Falta de esfericidade", 0.0, 0.1, 0.001, "mm", true, "E", "Diferença entre diâmetros da mesma BB. Entra como força lateral irregular; a intensidade é arbitrada."],
		["cg", "Desbalanceamento", 0.0, 0.1, 0.001, "mm", true, "C", "Distância entre centro de massa e centro geométrico. Ao sair do cano girando, a BB ganha velocidade lateral w·d. A precessão em voo não é simulada."],
		["k_decay", "Perda de rotação", 0.0, 5.0, 0.05, "x", true, "E", "Multiplica o torque viscoso calculado por camada limite laminar. 0 = a rotação não decai."]]],
	["Ambiente", [
		["temp_c", "Temperatura", -10.0, 45.0, 0.5, "°C", false, "C", "Ar quente é menos denso: menos arrasto e menos sustentação."],
		["altitude", "Altitude", 0.0, 4000.0, 1.0, "m", false, "C", "Define a pressão pela atmosfera padrão. Curitiba fica a 934 m."],
		["humidity", "Umidade relativa", 0.0, 100.0, 1.0, "%", false, "C", "Ar úmido é ligeiramente menos denso. O efeito é pequeno."],
		["wind_speed", "Vento", 0.0, 15.0, 0.1, "m/s", false, "C", "Vento médio a 2 m do solo. Perto do chão ele diminui."],
		["wind_from", "Vento vem de", 0.0, 359.0, 1.0, "°", false, "U", "0 = de frente, 90 = da direita, 180 = de trás, 270 = da esquerda."],
		["gust", "Rajadas", 0.0, 100.0, 1.0, "%", false, "E", "Oscilação do vento ao longo do tempo, em fração do vento médio. O traçado mostra uma realização; o Monte Carlo sorteia o instante."],
		["gravity", "Gravidade", 0.0, 25.0, 0.001, "m/s²", true, "C", "9.807 na Terra. Lua: 1.62. Marte: 3.71."],
		["auto_p", "Pressão pela altitude", null, "", true, "C", "Ligado: atmosfera padrão. Desligado: use a pressão medida."],
		["pressure", "Pressão atmosférica", 500.0, 1100.0, 0.1, "hPa", true, "C", "Pressão local (não reduzida ao nível do mar). Digitar aqui desliga o cálculo automático."],
		["auto_rho", "Densidade calculada", null, "", true, "C", "Ligado: calculada por pressão, temperatura e umidade."],
		["rho", "Densidade do ar", 0.0, 2.0, 0.001, "kg/m³", true, "C", "Digitar aqui desliga o cálculo automático. Perto de zero equivale ao vácuo."],
		["turb", "Turbulência", 0.0, 3.0, 0.05, "m/s", true, "E", "Desvio-padrão do vento turbulento por eixo, num campo 3D carregado pelo vento."],
		["turb_len", "Escala da turbulência", 0.5, 30.0, 0.5, "m", true, "E", "Tamanho típico dos redemoinhos."],
		["zones_on", "Usar zonas de vento", null, "", true, "U", "Troca o vento único por trechos ao longo do percurso, definidos na tabela abaixo."]]],
	["Calibração", [
		["k_cd", "Multiplicador do Cd", 0.3, 3.0, 0.005, "x", true, "M", "1 = curva da literatura (esfera lisa). Ajuste até bater com a sua BB."],
		["k_cl", "Multiplicador do Cl", 0.1, 5.0, 0.005, "x", true, "M", "1 = Cl de esfera lisa girando (Sareen e col., 2024). Ajuste pela queda medida."],
		["wake", "Força irregular da esteira", 0.0, 0.3, 0.005, "", true, "E", "Coeficiente eficaz da força lateral aleatória do desprendimento de vórtices. Arbitrado. Só atua no Monte Carlo e no jogo."]]],
]

const TYPES := {      # variação típica arbitrada
	"AEG": {"sd_speed": 1.2, "sd_hop": 0.045, "sd_axis_deg": 2.5, "sd_bore": 0.7},
	"GBB": {"sd_speed": 2.5, "sd_hop": 0.05, "sd_axis_deg": 2.5, "sd_bore": 0.9},
	"HPA": {"sd_speed": 0.5, "sd_hop": 0.03, "sd_axis_deg": 1.5, "sd_bore": 0.4},
	"Spring": {"sd_speed": 0.6, "sd_hop": 0.015, "sd_axis_deg": 0.8, "sd_bore": 0.2}}

const LAUNCHER_KEYS := ["type", "energy", "hold", "spin_mode", "hop", "rpm", "axis_tilt", "hop_gain", "disp", "sd_speed", "sd_hop", "sd_axis_deg", "sd_bore"]
const AMMO_KEYS := ["mass_g", "diameter_mm", "tol_d", "oval", "cg", "rough", "sd_mass", "cd_fixed", "cd_value", "k_cd", "k_cl", "k_decay", "wake"]

const METHOD := """[color=#22c3e6][b]Equações[/b][/color]
A BB é uma esfera rígida. U = v - vento é a velocidade em relação ao ar.

Arrasto: Fd = ½·ρ·A·Cd·U², contra U
Magnus: Fl = ½·ρ·A·Cl·U², na direção w × U
Peso com empuxo: m·g·(1 - ρ·V/m)
Rotação: I·dw/dt = -(torque viscoso)
Reynolds: Re = ρ·U·d/μ
Parâmetro de rotação: α = w·r/U

Integração: Runge-Kutta de 4ª ordem, passo de 1/240 s.

[color=#22c3e6][b]Origem dos números[/b][/color]
[color=#7ddc6a]Conhecido[/color]: mecânica, atmosfera padrão, umidade (Tetens), viscosidade (Sutherland).

[color=#22c3e6]Medido[/color]: Cd da esfera parada pela curva padrão (Clift, Grace e Weber, 1978). Cl e aumento do Cd com a rotação lidos da Fig. 5 de Sareen, Hourigan e Thompson (2024), doi 10.1016/j.ijheatfluidflow.2024.109501, em Re 27500 e 41300.

[color=#ff8a2a]Estimado[/color]: perda de rotação, conversão do hop %, rugosidade, esteira, esfericidade, rajadas e todas as variações entre disparos.

[color=#22c3e6][b]Limitações[/b][/color]
• O estudo usou esfera lisa em canal de água, não BB. A leitura do gráfico tem erro de 0.01 a 0.02.
• Entre Re 1000 e 27500 o Cl e o fator de rotação do Cd são interpolados. Uma BB passa a maior parte do voo ali.
• Acima de Re 41300 usa-se o último valor medido. O efeito Magnus inverso (Re perto de 100000) não é simulado.
• A precessão de BB desbalanceada não é simulada.
• O modelo confere com um solver independente. Isso valida a conta, não a semelhança com a sua réplica: para isso, use a calibração."""
