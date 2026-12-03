extends RefCounted
# Números provisórios da Fase 1 (todos ajustáveis). Listados em godot/LEIAME.md.

# --- mapa ---
const CELULA := 2.0            # metros por célula
const N := 200                 # células por lado (400 m)
const QUARTEIRAO_CEL := 21     # largura do quarteirão em células
const RUA_CEL := 4             # largura da rua em células
const N_CARROS := 45
const N_ENTULHO := 90

# --- tempo ---
const DT := 0.25               # passo da simulação (s)
const TEMPO_MAX := 1200.0      # duração máxima de uma batalha (s)

# --- soldado ---
const VIDA := 100.0
const LIMITE_FERIDO := 45.0
const VEL_CORRER := 4.2
const VEL_MARCHA := 2.6
const VEL_FERIDO := 1.2
const VEL_AGACHADO := 1.8
const VISAO := 75.0            # alcance de visão (m)
const CONE_VISAO := 0.0        # cos do meio-ângulo (0 = 180 graus de frente)
const AUDICAO := 100.0
const SUP_DECAI := 0.12        # supressão perdida por segundo
const SUP_TIRO := 0.12         # supressão por tiro que passa perto
const SUP_AGACHA := 0.35
const SUP_DEITA := 0.65
const MORAL_ABALADO := 0.25
const MORAL_BAIXA_MORTE := 0.12   # moral perdida quando um colega morre por perto
const MORAL_RECUPERA := 0.01

# --- armas: rajada = tiros por disparo; cd = segundos entre disparos ---
const ARMAS := {
	"fuzil": {"dano": 32.0, "dano_var": 12.0, "cd": 1.0, "rajada": 1, "pente": 30, "recarga": 3.5, "pentes": 4, "prec": 1.0},
	"metralhadora": {"dano": 26.0, "dano_var": 10.0, "cd": 0.5, "rajada": 3, "pente": 100, "recarga": 6.0, "pentes": 2, "prec": 0.45},
}
const GRANADAS := 4
const GRANADA_CD := 12.0
const GRANADA_RAIO := 5.0
const GRANADA_DANO := 48.0
const GRANADA_ALC_MIN := 22.0
const GRANADA_ALC_MAX := 85.0

# --- pontaria ---
const PREC_BASE := 0.6
const PREC_DIST := 45.0        # queda exponencial com a distância (m)
const MULT_COB_BAIXA := 0.3
const MULT_COB_JANELA := 0.45
const MULT_COB_PAREDE := 0.15
const MULT_DEITADO := 0.6
const MULT_AGACHADO := 0.8
const MULT_ALVO_CORRENDO := 0.7
const MULT_ATIRA_ANDANDO := 0.5
const CHANCE_ACERTO_SUPRESSAO := 0.03
const RAIO_SUPRESSAO := 3.5

# --- sargento ---
const LANCE_DIST := 20.0       # distância de um lance (m)
const LANCE_TIMEOUT := 16.0
const DIST_POSTO_MIN := 22.0   # posição de tiro ao prender: distância do alvo
const DIST_POSTO_MAX := 58.0
const RECUA_BAIXAS := 0.5      # recua se perdeu essa fração do esquadrão
const RECUA_SUPRIMIDOS := 0.6
const RECUO_TEMPO := 25.0
const CONTATO_VELHO := 45.0    # idade (s) em que um contato é "velho"
const CONTATO_ESQUECE := 150.0

# --- líder ---
const LIDER_PASSO := 2.0
const FASE_TRAVADA := 180.0    # replaneja se a fase trava por mais tempo (s)
const PRENDER_ANTES_FLANCO := 12.0   # tempo prendendo antes de mandar flanquear
const FLANCO_RAIO := 42.0
const DIST_APROXIMA := 90.0    # ponto de encontro: distância do objetivo
const W_PERIGO := 3.0          # peso da memória de perigo na rota
const W_EXPOSTO := 4.0         # peso de estar na linha de tiro conhecida
const W_RUA_ABERTA := 1.35

# --- memória ---
const MEM_CEL := 10.0          # metros por célula de lição
const MEM_DECAI_RODADA := 0.85
const MEM_DECAI_SEG := 0.9995  # por passo da simulação

# --- vitória ---
const TEMPO_CONSOLIDAR := 15.0
