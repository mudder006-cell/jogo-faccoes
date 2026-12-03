extends Node3D
# Traçantes, clarão no cano, poeira no impacto, explosão e fumaça, e os sons (perto/longe).
const Audio = preload("res://tela/audio_sint.gd")

var camera
var sons := {}
var tracantes: Array = []       # {no, vida}
var clarões: Array = []
var pool_audio: Array = []
var granadas: Array = []        # explosões agendadas
var fumaca_agenda: Array = []
var nuvens: Array = []          # fumaça longa: {nos, t}
var ativos_t: Array = []
var _mat_tr: StandardMaterial3D
var _mat_flash: StandardMaterial3D
var _poeira_i := 0
var poeiras: Array = []
var fumacas: Array = []
var _fum_i := 0
var bolas: Array = []

func iniciar(cam) -> void:
	camera = cam
	sons = Audio.gera_tudo()
	_mat_tr = StandardMaterial3D.new()
	_mat_tr.albedo_color = Color(1, 0.85, 0.35)
	_mat_tr.emission_enabled = true
	_mat_tr.emission = Color(1, 0.8, 0.3)
	_mat_tr.emission_energy_multiplier = 3.0
	_mat_tr.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_flash = StandardMaterial3D.new()
	_mat_flash.albedo_color = Color(1, 0.9, 0.5)
	_mat_flash.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for i in 48:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.05, 0.05, 1.0)
		mi.mesh = bm
		mi.material_override = _mat_tr
		mi.visible = false
		add_child(mi)
		tracantes.append({"no": mi, "vida": 0.0})
	for i in 24:
		var f := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.22; sm.height = 0.44
		f.mesh = sm
		f.material_override = _mat_flash
		f.visible = false
		add_child(f)
		clarões.append({"no": f, "vida": 0.0})
	for i in 14:
		var p := _particulas(Color(0.62, 0.56, 0.45, 0.8), 14, 0.9, 1.6, 0.35)
		add_child(p)
		poeiras.append(p)
	for i in 6:
		var p := _particulas(Color(0.35, 0.35, 0.35, 0.7), 30, 6.0, 3.0, 1.4)
		add_child(p)
		fumacas.append(p)
	for i in 4:
		var b := MeshInstance3D.new()
		var sm2 := SphereMesh.new()
		sm2.radius = 1.0; sm2.height = 2.0
		b.mesh = sm2
		var mt := StandardMaterial3D.new()
		mt.albedo_color = Color(1, 0.6, 0.2)
		mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		b.material_override = mt
		b.visible = false
		add_child(b)
		bolas.append({"no": b, "vida": 0.0})
	for i in 20:
		var a := AudioStreamPlayer3D.new()
		a.max_distance = 600.0
		a.unit_size = 25.0
		a.attenuation_filter_cutoff_hz = 3500
		add_child(a)
		pool_audio.append(a)

func _particulas(cor: Color, qtd: int, vida: float, vel: float, tam: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.amount = qtd
	p.lifetime = vida
	p.explosiveness = 0.9
	p.direction = Vector3(0, 1, 0)
	p.spread = 70.0
	p.initial_velocity_min = vel * 0.4
	p.initial_velocity_max = vel
	p.gravity = Vector3(0, -2.0 if vida < 2.0 else 0.4, 0)
	p.scale_amount_min = tam * 0.6
	p.scale_amount_max = tam
	var sm := SphereMesh.new()
	sm.radius = 0.5; sm.height = 1.0
	sm.radial_segments = 6; sm.rings = 3
	p.mesh = sm
	var mt := StandardMaterial3D.new()
	mt.albedo_color = cor
	mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	p.material_override = mt
	return p

func _toca(nome: String, pos: Vector3, vol_db: float = 0.0) -> void:
	var lista: Array = sons[nome]
	var a: AudioStreamPlayer3D = null
	for x in pool_audio:
		if not x.playing:
			a = x
			break
	if a == null: return
	a.stream = lista[randi() % lista.size()]
	a.global_position = pos
	a.pitch_scale = randf_range(0.92, 1.08)
	a.volume_db = vol_db
	a.play()

func _dist_cam(p: Vector3) -> float:
	return camera.cam.global_position.distance_to(p) if camera != null and camera.cam != null else 0.0

func evento(e: Dictionary) -> void:
	match e.t:
		"tiro":
			var de: Vector2 = e.de
			var pa: Vector2 = e["para"]
			var a := Vector3(de.x, e.get("z", 1.15) - 0.3, de.y)
			var b := Vector3(pa.x, maxf(0.2, e.get("fz", 0.9)), pa.y)
			var d := _dist_cam(a)
			# traçante e clarão só se a câmera está razoavelmente perto
			if d < 260.0:
				_tracante(a, b)
				_clarao(a)
			if e.acerto or true:
				_poeira(b, e.acerto)
			var mg: bool = e.arma == "metralhadora"
			var nome := ("mg_" if mg else "fuzil_") + ("perto" if d < 70.0 else "longe")
			_toca(nome, a, -4.0 if d < 70.0 else 0.0)
		"fumaca":
			var pf: Vector2 = e["para"]
			var de3: Vector2 = e.de
			_toca("lanca", Vector3(de3.x, 1.3, de3.y), -3.0)
			fumaca_agenda.append({"t": 1.0, "pos": Vector3(pf.x, 0.3, pf.y), "dur": e.dur})
		"explosivo":
			var de2: Vector2 = e.de
			var pa2: Vector2 = e["para"]
			_toca("lanca", Vector3(de2.x, e.oz, de2.y), 0.0 if not e.rpg else 3.0)
			_tracante(Vector3(de2.x, e.oz - 0.3, de2.y), Vector3(pa2.x, e.z, pa2.y))
			granadas.append({"t": 0.35, "pos": Vector3(pa2.x, e.z, pa2.y), "rpg": e.rpg})
		"acerto":
			pass

func _tracante(a: Vector3, b: Vector3) -> void:
	for t in tracantes:
		if t.vida <= 0.0:
			var n: MeshInstance3D = t.no
			var d := a.distance_to(b)
			if d < 0.5: return
			n.visible = true
			n.global_position = (a + b) * 0.5
			n.look_at(b, Vector3.UP)
			n.scale = Vector3(1, 1, d)
			t.vida = 0.12
			return

func _clarao(a: Vector3) -> void:
	for t in clarões:
		if t.vida <= 0.0:
			t.no.visible = true
			t.no.global_position = a
			t.vida = 0.07
			return

func _poeira(b: Vector3, sangue: bool) -> void:
	if _dist_cam(b) > 180.0: return
	var p: CPUParticles3D = poeiras[_poeira_i % poeiras.size()]
	_poeira_i += 1
	p.global_position = Vector3(b.x, 0.5, b.z)
	(p.material_override as StandardMaterial3D).albedo_color = Color(0.6, 0.15, 0.12, 0.8) if sangue else Color(0.62, 0.56, 0.45, 0.8)
	p.restart()
	p.emitting = true

func _explode(pos: Vector3, rpg: bool = false) -> void:
	var d := _dist_cam(pos)
	_toca("explosao_perto" if d < 100.0 else "explosao_longe", pos, 2.0)
	var f: CPUParticles3D = fumacas[_fum_i % fumacas.size()]
	_fum_i += 1
	f.global_position = pos + Vector3(0, 0.5, 0)
	f.restart()
	f.emitting = true
	var p: CPUParticles3D = poeiras[_poeira_i % poeiras.size()]
	_poeira_i += 1
	p.global_position = pos + Vector3(0, 0.5, 0)
	p.restart()
	p.emitting = true
	for b in bolas:
		if b.vida <= 0.0:
			b.vida = 0.45
			b.no.visible = true
			b.no.global_position = pos + Vector3(0, 0.3, 0)
			b.tam = 1.4 if rpg else 1.0
			break

func _process(delta: float) -> void:
	for t in tracantes:
		if t.vida > 0.0:
			t.vida -= delta
			if t.vida <= 0.0: t.no.visible = false
	for t in clarões:
		if t.vida > 0.0:
			t.vida -= delta
			if t.vida <= 0.0: t.no.visible = false
	for b in bolas:
		if b.vida > 0.0:
			b.vida -= delta
			var u = 1.0 - b.vida / 0.45
			b.no.scale = Vector3.ONE * lerpf(0.8, 5.0, u) * b.get("tam", 1.0)
			(b.no.material_override as StandardMaterial3D).albedo_color = Color(1, 0.6 - 0.3 * u, 0.2, 1.0 - u)
			if b.vida <= 0.0: b.no.visible = false
	for f in fumaca_agenda.duplicate():
		f.t -= delta
		if f.t <= 0.0:
			fumaca_agenda.erase(f)
			var grupo: Array = []
			for k in 5:
				var pm := _particulas(Color(0.82, 0.82, 0.82, 0.85), 40, f.dur * 0.5, 1.2, 4.5)
				pm.one_shot = false
				pm.explosiveness = 0.0
				pm.spread = 180.0
				pm.gravity = Vector3(0, 0.15, 0)
				add_child(pm)
				pm.global_position = f.pos + Vector3(randf_range(-2.5, 2.5), 0.5, randf_range(-2.5, 2.5))
				pm.emitting = true
				grupo.append(pm)
			nuvens.append({"nos": grupo, "t": f.dur})
	for nv in nuvens.duplicate():
		nv.t -= delta
		if nv.t <= 0.0:
			for pm in nv.nos: pm.queue_free()
			nuvens.erase(nv)
	for g in granadas.duplicate():
		g.t -= delta
		if g.t <= 0.0:
			_explode(g.pos, g.get("rpg", false))
			granadas.erase(g)
