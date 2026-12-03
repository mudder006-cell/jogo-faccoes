extends RefCounted
# Líder do defensor: segura as posições e manda a reserva reforçar o esquadrão em contato.
const K = preload("res://sim/constantes.gd")
var m
var lado := 1
var prox := 5.0
var seq := 0
var reforcando := false
var alvo_ref := Vector2.ZERO
var t_ref := 0.0

func _init(mundo, lado_: int = 1) -> void:
	m = mundo
	lado = lado_
	for e in m.esquadroes:
		if e.lado == lado:
			e.postos_base = e.postos.duplicate()
			e.ordem = {"tipo": "defender", "id": 0}

func passo() -> void:
	if m.t < prox: return
	prox = m.t + 3.0
	var reserva = null
	var em_contato = null
	for e in m.esquadroes:
		if e.lado != lado or e.vivos().is_empty(): continue
		if e.papel == "reserva": reserva = e
		elif m.t - e.contato_t < 15.0 and em_contato == null: em_contato = e
	if reserva == null: return
	if em_contato != null:
		# onde está o azul que esse esquadrão vê?
		var p = null
		var md := 1e9
		for id in em_contato.conhecidos:
			var c = em_contato.conhecidos[id]
			if m.t - c.t < 20.0:
				var d: float = c.pos.distance_squared_to(em_contato.centro())
				if d < md: md = d; p = c.pos
		if p != null and (not reforcando or p.distance_to(alvo_ref) > 30.0):
			reforcando = true
			alvo_ref = p
			t_ref = m.t
			seq += 1
			reserva.ordem = {"tipo": "prender", "alvo": p, "id": seq}
			m.ev({"t": "texto", "msg": "Defensor: a reserva reforça o contato em %s." % m.mapa.nome_lugar(p)})
	elif reforcando and m.t - t_ref > 60.0 and m.t - reserva.contato_t > 40.0:
		reforcando = false
		seq += 1
		reserva.postos = reserva.postos_base.duplicate()
		reserva.ordem = {"tipo": "defender", "id": seq}
