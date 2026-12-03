extends SceneTree
# Mesma semente = mesmo resultado (duas execuções comparadas).
const Mundo = preload("res://sim/mundo.gd")
func roda() -> String:
	var m = Mundo.new(103, 1003)
	m.gravar_eventos = false
	m.ordem_do_jogador(Mundo.OBJ_PADRAO)
	var n := 0
	while m.fim == "" and n < 2400:
		m.passo(); n += 1
	return "%s t=%.2f baixas=%s tiros=%s acertos=%s fumacas=%d" % [m.fim, m.t, str(m.stats.baixas), str(m.stats.tiros), str(m.stats.acertos), m.fumacas.size()]
func _init() -> void:
	var a := roda()
	var b := roda()
	print("DETERMINISMO ", a, " | ", b, " -> ", "OK" if a == b else "FALHOU")
	quit()
