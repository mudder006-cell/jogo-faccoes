extends Node3D
# Soldado em 3D (low-poly feito por código): corpo, cabeça, capacete, arma visível. Poses: de pé, agachado, deitado.
var s                      # Soldado da simulação
var corpo: Node3D
var arma: MeshInstance3D
var marca: MeshInstance3D
var rotulo: Label3D
var pos_ant := Vector2.ZERO
var pos_atu := Vector2.ZERO
var yaw := 0.0
var postura_vis := 0.0
var morto_aplicado := false

static func _mat(c: Color, sem_luz: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	if sem_luz: m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

func montar(soldado, nome_esq: String) -> void:
	s = soldado
	pos_ant = s.pos
	pos_atu = s.pos
	var azul: bool = s.lado == 0
	var farda := Color(0.2, 0.38, 0.85) if azul else Color(0.82, 0.22, 0.2)
	var escuro := farda.darkened(0.45)
	corpo = Node3D.new()
	add_child(corpo)
	var torso := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.24; cap.height = 0.85
	torso.mesh = cap
	torso.material_override = _mat(farda)
	torso.position = Vector3(0, 1.15, 0)
	corpo.add_child(torso)
	var pernas := MeshInstance3D.new()
	var bx := BoxMesh.new()
	bx.size = Vector3(0.34, 0.7, 0.22)
	pernas.mesh = bx
	pernas.material_override = _mat(escuro)
	pernas.position = Vector3(0, 0.35, 0)
	corpo.add_child(pernas)
	var cabeca := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.13; sp.height = 0.26
	cabeca.mesh = sp
	cabeca.material_override = _mat(Color(0.8, 0.62, 0.48))
	cabeca.position = Vector3(0, 1.72, 0)
	corpo.add_child(cabeca)
	var capacete := MeshInstance3D.new()
	var hs := SphereMesh.new()
	hs.radius = 0.15; hs.height = 0.2
	capacete.mesh = hs
	capacete.material_override = _mat(escuro)
	capacete.position = Vector3(0, 1.8, 0)
	corpo.add_child(capacete)
	# arma: -Z é a frente
	arma = MeshInstance3D.new()
	var ab := BoxMesh.new()
	var mg: bool = s.papel == "metralhador"
	ab.size = Vector3(0.07, 0.1 if mg else 0.07, 1.25 if mg else 0.95)
	arma.mesh = ab
	arma.material_override = _mat(Color(0.08, 0.08, 0.09))
	arma.position = Vector3(0.2, 1.2, -0.5)
	corpo.add_child(arma)
	if s.papel == "granadeiro":
		var tubo := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.06; cm.bottom_radius = 0.06; cm.height = 0.7
		tubo.mesh = cm
		tubo.material_override = _mat(Color(0.2, 0.2, 0.2))
		tubo.rotation_degrees = Vector3(90, 0, 0)
		tubo.position = Vector3(-0.22, 1.1, -0.4)
		corpo.add_child(tubo)
	if mg:
		var bipe := MeshInstance3D.new()
		var bb := BoxMesh.new()
		bb.size = Vector3(0.25, 0.04, 0.04)
		bipe.mesh = bb
		bipe.material_override = _mat(Color(0.1, 0.1, 0.1))
		bipe.position = Vector3(0.2, 1.1, -1.0)
		corpo.add_child(bipe)
	# disco de identificação (cresce quando a câmera está longe)
	marca = MeshInstance3D.new()
	var cil := CylinderMesh.new()
	cil.top_radius = 1.0; cil.bottom_radius = 1.0; cil.height = 0.03
	marca.mesh = cil
	marca.material_override = _mat(farda.lightened(0.15), true)
	marca.position = Vector3(0, 0.05, 0)
	add_child(marca)
	if s.slot == 0:
		rotulo = Label3D.new()
		rotulo.text = nome_esq
		rotulo.font_size = 40
		rotulo.pixel_size = 0.012
		rotulo.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		rotulo.no_depth_test = true
		rotulo.fixed_size = true
		rotulo.pixel_size = 0.0007
		rotulo.position = Vector3(0, 2.6, 0)
		rotulo.modulate = Color(0.7, 0.85, 1.0) if azul else Color(1.0, 0.7, 0.65)
		add_child(rotulo)
	atualiza(0.0, 50.0, false)

func passo_sim() -> void:
	pos_ant = pos_atu
	pos_atu = s.pos

func atualiza(frac: float, dist_camera: float, selecionado: bool) -> void:
	var p := pos_ant.lerp(pos_atu, clampf(frac, 0.0, 1.0))
	position = Vector3(p.x, lerpf(position.y, s.andar * 3.2, 0.2), p.y)
	var alvo_yaw := atan2(-s.dir.x, -s.dir.y)
	yaw = lerp_angle(yaw, alvo_yaw, 0.25)
	rotation.y = yaw
	var alvo_post := float(s.postura)
	if not s.vivo: alvo_post = 3.0
	postura_vis = lerpf(postura_vis, alvo_post, 0.25)
	var q := postura_vis
	# 0 de pé, 1 agachado, 2 deitado, 3 morto
	if q <= 1.0:
		corpo.scale = Vector3(1, lerpf(1.0, 0.68, q), 1)
		corpo.rotation.x = 0.0
		corpo.position = Vector3.ZERO
	else:
		var u := minf(q - 1.0, 1.0)
		corpo.scale = Vector3(1, 0.68, 1)
		corpo.rotation.x = lerpf(0.0, -PI * 0.5, u)       # deita para a frente (-Z)
		corpo.position = Vector3(0, lerpf(0.0, 0.3, u), lerpf(0.0, -0.35, u))
	if not s.vivo:
		marca.visible = false
		if rotulo != null: rotulo.visible = false
		return
	var raio := clampf(dist_camera * 0.011, 0.55, 5.0)
	if selecionado: raio *= 1.5
	marca.scale = Vector3(raio, 1, raio)
	var ferido: bool = s.ferido
	var mt: StandardMaterial3D = marca.material_override
	var base := Color(0.25, 0.45, 1.0) if s.lado == 0 else Color(1.0, 0.3, 0.25)
	if ferido: base = base.lerp(Color(1, 1, 0.3), 0.5)
	if selecionado: base = Color(1, 1, 0.2)
	mt.albedo_color = base
	if rotulo != null:
		rotulo.visible = dist_camera > 25.0
