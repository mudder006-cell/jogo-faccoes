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
const VEL_FERIDO := 2.0
const VEL_AGACHADO := 1.8
const VISAO := 160.0           # alcance de visão (m)
const CONE_VISAO := 0.0        # cos do meio-ângulo (0 = 180 graus de frente)
const AUDICAO := 220.0
const SUP_DECAI := 0.12        # supressão perdida por segundo
const SUP_TIRO := 0.2         # supressão por tiro que passa perto
const SUP_AGACHA := 0.35
const SUP_DEITA := 0.65
const MORAL_ABALADO := 0.25
const MORAL_BAIXA_MORTE := 0.12   # moral perdida quando um colega morre por perto
const MORAL_RECUPERA := 0.01

# --- armas: rajada = tiros por disparo; cd = segundos entre disparos ---
const ARMAS := {
	"fuzil": {"dano": 32.0, "dano_var": 12.0, "cd": 1.0, "rajada": 1, "pente": 30, "recarga": 3.5, "pentes": 4, "prec": 1.0, "disp": 1.0},
	"metralhadora": {"dano": 26.0, "dano_var": 10.0, "cd": 0.3, "rajada": 3, "pente": 150, "recarga": 6.0, "pentes": 2, "prec": 0.45, "disp": 1.6},
}
const GRANADAS := 4
const FOGUETES := 3
const GRANADA_CD := 12.0
const GRANADA_RAIO := 5.0
const GRANADA_DANO := 48.0
const GRANADA_ALC_MIN := 22.0
const GRANADA_ALC_MAX := 120.0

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
const DIST_POSTO_MAX := 120.0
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
const MEM_DECAI_SEG := 0.99985 # por passo da simulação

# --- vitória ---
const TEMPO_CONSOLIDAR := 15.0

# --- bala de verdade (passo 2) ---
const DISP_BASE := 0.028       # erro angular (rad, desvio-padrão) com pontaria 0
const DISP_PONT := 0.022       # quanto a pontaria 1,0 reduz o erro
const DISP_SUP := 1.5          # erro x (1 + isto * supressão)
const DISP_FERIDO := 1.5
const DISP_ANDANDO := 2.5
const DISP_AGACHADO := 0.9
const DISP_DEITADO := 0.8
const DISP_SUPRESSAO_TIRO := 0.008   # erro extra de quem atira só para suprimir
const ALT_DE_PE := 1.75
const ALT_AGACHADO := 1.15
const ALT_DEITADO := 0.5
const ALT_ESCONDIDO := 0.5     # soldado abrigado que não está atirando
const OLHO_DE_PE := 1.5
const OLHO_DEITADO := 0.35
const RAIO_CORPO := 0.3
const EXPOE_DEPOIS := 1.0      # s de exposição depois de um disparo (cabeça/ombros acima da cobertura)
const SUP_RAIO_BALA := 3.0     # bala que passa a menos disso suprime

# --- resistência de paredes/coberturas (passo 2b; provisório) ---
# resistência inicial (0-100): madeira/porta/chapa/lataria 30, bloco 60, tijolo duplo 100, concreto 100.
const ABSORVE_BLOCO := 0.8     # fração da resistência que a bala gasta (bloco)
const ABSORVE_TIJOLO := 0.35   # tijolo duplo aguenta rajada longa
const ABSORVE_CONCRETO := 0.08 # concreto: quase só explosivo abre
const RES_BALA := {"fuzil": 1.5, "metralhadora": 1.2}   # resistência gasta por bala
const PEN_MG_BONUS := 0.15     # metralhadora atravessa com mais facilidade
const PEN_DANO := 0.5          # dano que sobra depois de atravessar
const RES_RPG := 120.0         # explosivos gastam resistência de uma vez
const RES_GRANADA := 25.0
const RAIO_BURACO_RPG := 3.0
const RAIO_BURACO_GRANADA := 2.2

# --- altura (passo 3) ---
const TEMPO_ANDAR := 2.5       # s para subir um andar até a janela do posto
const BONUS_ANDAR := 5.0       # pontos de preferência por andar ao escolher posto de tiro

# --- explosivos (passo 4; referência: design.md "Explosões") ---
const RPG_DANO := 110.0        # dano no centro
const RPG_RAIO := 4.0          # raio de dano (m)
const RPG_CD := 14.0
const RPG_ALC_MIN := 25.0
const RPG_ALC_MAX := 160.0     # (HTML: 200 m)
const RPG_DISP := 0.012        # erro angular do foguete (rad)
const GRANADA_DISP := 0.03
const RAIO_MESMO_PREDIO := 1.3 # quem está no prédio do impacto sente a explosão num raio maior
const PROTEGIDO_EXPLOSAO := 0.25   # dano que sobra com parede entre o soldado e a explosão
const FOGO_AMIGO_MARGEM := 2.0

# --- tática (rodada de adaptação ao tiro 3D) ---
const SUP_AGACHADO_NAO_ATIRA := 0.5   # abrigado com supressão acima disto não se levanta para atirar (salvo alvo a menos de 25 m)
const SUP_ATIRA_POUCO := 0.3          # entre isto e o limite acima atira com 50% de chance
const FUMACA_RAIO := 7.0       # m
const FUMACA_DUR := 25.0       # s de fumaça densa (visão bloqueada)
const FUMACA_ATRASO := 1.0     # s até a fumaça formar
const FUMACA_N := 2            # granadas de fumaça por granadeiro
const FUMACA_ALC_MIN := 20.0
const FUMACA_ALC_MAX := 100.0
const SUP_RESERVA_ASSALTO := true   # no assalto o atacante usa a reserva de munição
const SUP_ECONOMIA := 0.1       # rodada 6: nas fases de prender/flanquear o atacante gasta só esta fração do fogo às cegas (guarda munição para o assalto)
const ESPERA_ASSALTO := 30.0   # s que o líder espera o alvo ficar suprimido/enfumaçado antes de assaltar mesmo assim
const SUPRIMIDO_FRACAO := 0.5  # fração dos inimigos perto do alvo com supressão alta para liberar o assalto
const SUPRIMIDO_NIVEL := 0.35
const EXPOSTO_RAIO := 100.0    # raio (m) do mapa de exposição da rota de flanco (visão 3D, amostra a cada 2 células)
const EXPOSTO_ALTURA := 2.5    # altura (m) do olho do observador suposto (janela de cima)
const EXPOE_CABECA := 0.25     # m acima do topo da cobertura ao espiar (alvo pequeno)
const EXPOE_OMBROS := 0.55     # m acima do topo da cobertura ao atirar (cabeça e ombros)
const PEEK_TEMPO := 0.3        # s de exposição ao espiar
const SUP_COM_COBERTURA := 0.7 # fração da supressão que sobra para quem está em cobertura válida contra a direção do tiro

# --- superioridade de fogo (rodada 3) ---
const DISP_MIRADO := 0.5       # vigia já está com a arma apontada: erro angular x0,5
const VIGIA_REACAO_BASE := 0.2 # s de reação do vigia = base + var x (1 - reação)
const VIGIA_REACAO_VAR := 0.4
const VIGIAS_POR_ESQ := 2      # soldados em prontidão por esquadrão
const DIST_PRENDER_MG_MIN := 70.0   # quem prende com metralhadora e linha de tiro fica entre estas distâncias do alvo
const DIST_PRENDER_MG_MAX := 120.0
const CONTATO_PARADO_IDADE := 90.0  # posição conhecida de defensor em prédio/cobertura vale por este tempo (ele não sai do lugar)
const SUPERIORIDADE_MIN_POSICAO := 25.0   # s em posição antes de avaliar a superioridade de fogo
const SUPERIORIDADE_FRACAO := 0.4  # fogo inimigo ouvido nos últimos 20 s <= isto do pico = superioridade
const PRENDER_MAX := 90.0          # s máximos prendendo antes de flanquear mesmo sem superioridade
const SUP_COM_COBERTURA_NOVO := 0.7

# --- concentração de força (rodada 4) ---
const DIST_REUNIAO := 190.0    # m do quarteirão onde os 3 esquadrões se reúnem (fora da visão de 160 m)
const EIXO_ANGULO := 38.0      # graus entre os eixos de aproximação
const REUNIAO_ESPERA := 45.0   # s extras de espera por quem ainda não chegou
const SALVA_DUR := 12.0        # s de salva de explosivos antes do flanco sair
const SALVA_CD := 3.0          # cadência de RPG/granada durante a salva (s)
const GRUPO_CLUSTER := 30.0    # m: contatos a menos disso formam um grupo defensivo
const FUMACA_CRUZ_ESPERA := 8.0  # s máximos esperando a fumaça antes de cruzar

# --- plano que importa (rodada 5) ---
const FORCA_MIN_PAPEL := 2.5   # esquadrão com menos que isto (metade de 6) sai do papel: o líder recua e replaneja
const FLANCO_EXPOSTO_MAX := 0.3   # fração da rota de flanco vista por posição conhecida acima da qual se pede fumaça antes
const FLANCO_ESPERA := 8.0     # s de espera pela fumaça antes de o flanco sair
const FUMACA_GRUPO2_CD := 22.0 # s entre fumaças sobre o outro grupo inimigo
const SUP_RESERVA_MUNICAO := 0.25   # fração da munição guardada: abaixo disso não há supressão às cegas
const SUP_CICLO := 12.0            # s do ciclo de revezamento da metralhadora
const SUP_DUTY := 0.6              # fração do ciclo em que ela atira
const SUP_FUZIL_PROB := 0.45       # chance de um fuzileiro dar tiro de supressão a cada oportunidade

# ---- rodada 7: exercícios do sargento e gestos (provisórios) ----
const EX_CD := 20.0              # s até o mesmo exercício poder disparar de novo no esquadrão
const EX_FUGA_BAIXAS := 0.25     # fuga por moral: fração do esquadrão já perdida
const EX_PERTO := 40.0           # m: emboscada de perto (abaixo) e de longe (acima)
const EX_PERTO_MAX := 15.0       # s máximos da emboscada de perto
const EX_LONGE_MAX := 14.0       # s máximos para sair da linha de tiro
const EX_RESPOSTA := 6.0         # s de resposta ao fogo no contato de frente
const EX_PREDIO_DIST := 45.0     # m: distância do prédio para o exercício de entrar
const EX_PREDIO_MAX := 45.0      # s máximos para limpar o prédio
const EX_GRANADA_AVISO := 9.0    # m: soldado perto da granada caindo reage
const GRANADA_PAVIO := 1.5       # s entre a granada cair e explodir (dá tempo de reagir)
const QUINA_PERFIL := 0.5        # inclinado na quina, o corpo exposto é metade da largura
const EX_ASSALTO := 25.0         # m: abaixo disso a emboscada de perto vira assalto na hora
const EX_PERTO_ESPERA := 5.0     # s respondendo ao fogo antes de assaltar em lances
const EX_SUPERIORIDADE := 3.0    # emboscada de perto: capazes por inimigo conhecido para assaltar
const FISICA_R7 := true           # pavio da granada e perfil estreito na quina: física, vale para todos (independe dos exercícios)
const VERSAO := "1.0.8"
const EX_GRANADA_OUVE := 5.0     # m: quem está a até isto ouve a granada cair mesmo sem vê-la
const EX_AVANCA := true          # emboscada de perto: avança em lances (falso = só responde e sai para a cobertura)
const EX_ARRASTO_MAX := 10.0   # ferido: só é arrastado até esta distância, para cobertura que o protege (rodada 8, correção)
