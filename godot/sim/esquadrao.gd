extends RefCounted
# Esquadrão: sargento + 5. Guarda a ordem recebida do líder e o estado tático.
var id := 0
var lado := 0
var nome := ""
var soldados: Array = []      # Soldado
var efetivo_inicial := 6
var papel := "reserva"        # prender, manobrar, reserva (dado pelo líder) ou defender (vermelho)
var ordem := {}               # {tipo, ...} dado pelo líder
var texto := ""               # o que o esquadrão está fazendo (português)
var conhecidos := {}          # id inimigo -> {pos, t}
var ruidos: Array = []        # [{pos, t}] tiros ouvidos sem ver
var supressar = null          # Vector2 ou null
var sob_fogo := 0.0
var recuo_ate := -1.0
var lance := {"eq": 0, "t0": 0.0}
var via: Array = []
var via_i := 0
var chegou := false
var em_posicao := false
var postos := {}              # id do soldado -> índice de cobertura (prender/defender)
var postos_alvo := Vector2.ZERO
var t_ordem := 0.0
var perdas := 0
var sargento := -1
var sem_condicao := false
var contato_t := -99.0
var disparou_t := -99.0       # última vez que o esquadrão atirou
var flanco_chegou_t := -1.0
var flanco_perdas_ini := 0

func vivos() -> Array:
	var r: Array = []
	for s in soldados:
		if s.vivo: r.append(s)
	return r

func centro() -> Vector2:
	var c := Vector2.ZERO
	var n := 0
	for s in soldados:
		if s.vivo:
			c += s.pos; n += 1
	return c / n if n > 0 else Vector2.ZERO
var prox := 0.0               # próximo instante em que o sargento decide
var ultimo_recuo := -99.0
var tomadas := {}             # coberturas já escolhidas neste lance
var ordem_id := -1            # id da última ordem processada
var em_assalto := false
var texto_lance := ""
var postos_pos := {}
var postos_base := {}
var t_supr_alta := 0.0
var ex := {}                  # exercício em curso (ia/exercicios.gd)
var ex_cd := {}               # nome -> instante em que pode disparar de novo
var ex_ult_contato := -99.0
var ex_resgatados: Array = []

func capazes() -> Array:
	var r: Array = []
	for s in soldados:
		if s.vivo and not s.ferido: r.append(s)
	return r

# força efetiva: feridos valem metade
func forca() -> float:
	var f := 0.0
	for s in soldados:
		if s.vivo: f += 0.5 if s.ferido else 1.0
	return f
var alvo_rpg = null
var pedido_fumaca = null
var pontos_sup: Array = []
var t_fumaca := -99.0
var salva: Array = []
var vigia_extra: Array = []
var t_chegada := -1.0
