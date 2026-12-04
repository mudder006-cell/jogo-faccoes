extends Node3D
# Visualização do país: câmera que voa da vista do país até a rua, vista de cima e câmera livre.
# Teclas: Espaço = voo automático (pausa/continua) | T = vista de cima (liga/desliga) | 1..6 = pontos prontos
# (1 país, 2 cidade A, 3 cidade velha, 4 cidade B, 5 cidade C, 6 vila, 7 cidadela) | WASD/setas = mover | roda = altura
# Q/E = girar | Shift = rápido | R = pedaços detalhados ligados/desligados
const GP = preload("res://sim/gerador_pais.gd")
const Gestor = preload("res://sim/gestor_pedacos.gd")
const PaisVisual = preload("res://tela/pais_visual.gd")

var pais
var gestor
var vis
var cam: Camera3D
var sol: DirectionalLight3D
var cx := 0.0          # posição global da câmera (64 bits)
var cy := 0.0
var ch := 12000.0      # altura (m)
var yaw := 0.0
var pitch := -1.0
var topo := false
var voando := false
var t_voo := 0.0
var detalhes_ligados := true
var rotulo: Label
var sem := 7
var tam_ped := 48
var chaves: Array = []     # keyframes do voo: [tx, ty, h, yaw, pitch_graus, duração]

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("semente="): sem = int(a.substr(8))
		if a.begins_with("tam="): tam_ped = int(a.substr(4))
	pais = GP.new(sem, tam_ped)
	gestor = Gestor.new(pais)
	vis = PaisVisual.new()
	add_child(vis)
	vis.construir(pais)
	_ambiente()
	cam = Camera3D.new()
	cam.fov = 60.0
	add_child(cam)
	cam.current = true
	var hud := CanvasLayer.new()
	rotulo = Label.new()
	rotulo.position = Vector2(12, 8)
	rotulo.add_theme_color_override("font_color", Color(1, 1, 1))
	rotulo.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	rotulo.add_theme_constant_override("outline_size", 4)
	hud.add_child(rotulo)
	add_child(hud)
	var c = pais.cidades[0]
	var v = pais.vilas[0]
	chaves = [
		[pais.tam * 0.5, pais.tam * 0.5, 21500.0, 0.0, -80.0, 5.0],
		[c.x + 300.0, c.y, 3800.0, 0.3, -50.0, 5.0],
		[c.x + 90.0, c.y + 20.0, 700.0, 0.3, -60.0, 5.0],
		[c.x + 90.0, c.y + 20.0, 120.0, 0.5, -40.0, 5.0],
		[c.x + 60.0, c.y + 60.0, 6.0, 1.0, -7.0, 5.0]]
	pose_olhando(pais.tam * 0.5, pais.tam * 0.5, 21500.0, 0.0, -90.0)
	voando = false
	set_process(true)

func _ambiente() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = Color(0.36, 0.56, 0.82)
	psm.sky_horizon_color = Color(0.82, 0.8, 0.72)
	psm.ground_horizon_color = Color(0.78, 0.72, 0.62)
	psm.ground_bottom_color = Color(0.6, 0.55, 0.48)
	sky.sky_material = psm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.64, 0.7)
	env.ambient_light_energy = 0.4
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = false
	env.fog_light_color = Color(0.84, 0.8, 0.72)
	env.fog_density = 0.00004
	we.environment = env
	add_child(we)
	sol = DirectionalLight3D.new()
	sol.rotation = Vector3(deg_to_rad(-48), deg_to_rad(-35), 0)
	sol.light_energy = 0.7
	sol.shadow_enabled = true
	sol.directional_shadow_max_distance = 700.0
	add_child(sol)

# câmera para olhar o ponto (tx, ty) de uma altura h
func pose_olhando(tx: float, ty: float, h: float, y: float, pitch_graus: float) -> void:
	yaw = y
	pitch = deg_to_rad(pitch_graus)
	var d := h / tan(-pitch) if pitch_graus > -89.0 else 0.0
	cx = tx + sin(yaw) * d
	cy = ty + cos(yaw) * d
	ch = h
	topo = pitch_graus <= -89.0

func ponto_pronto(i: int) -> Array:
	var c = pais.cidades[0]
	var cb = pais.cidades[1]
	var cc = pais.cidades[2]
	var v = pais.vilas[0]
	match i:
		1: return [pais.tam * 0.5, pais.tam * 0.5, 21500.0, 0.0, -90.0]
		2: return [c.x + 300.0, c.y, 3800.0, 0.5, -42.0]
		3: return [c.x + 90.0, c.y + 20.0, 160.0, 0.4, -42.0]
		4: return [cb.x, cb.y + 500.0, 4200.0, 0.5, -38.0]
		5: return [cc.x, cc.y, 3600.0, 0.4, -40.0]
		6: return [v.x, v.y, 150.0, 0.3, -40.0]
		7: return [c.cid.x, c.cid.y, 520.0, 2.3, -26.0]
	return [c.x, c.y, 2000.0, 0.0, -60.0]

func vai_para_pronto(i: int) -> void:
	var p := ponto_pronto(i)
	pose_olhando(p[0], p[1], p[2], p[3], p[4])
	voando = false

# alvo no chão para decidir quais pedaços carregar
func alvo_chao() -> Vector2:
	var d := 0.0
	if pitch > deg_to_rad(-89.0): d = ch / tan(-pitch)
	return Vector2(cx - sin(yaw) * d, cy - cos(yaw) * d)   # parte: vetor global grande; só para dividir por 500

func carrega_ao_redor(raio: int = 1) -> void:
	var d := 0.0
	if pitch > deg_to_rad(-89.0): d = ch / tan(-pitch)
	var tx := cx - sin(yaw) * d
	var ty := cy - cos(yaw) * d
	var p := GP.ped_de(tx, ty)
	gestor.atualiza([p], raio)
	for k in gestor.cache.keys():
		if absi(k.x - p.x) <= raio and absi(k.y - p.y) <= raio:
			if detalhes_ligados: vis.mostra_detalhe(gestor.cache[k])
	for k in vis.detalhes.keys():
		if absi(k.x - p.x) > raio or absi(k.y - p.y) > raio or not detalhes_ligados:
			vis.esconde_detalhe(k)

func _atualiza_camera() -> void:
	var pc := GP.ped_de(cx, cy)
	pc = Vector2i(clampi(pc.x, 0, pais.nc - 1), clampi(pc.y, 0, pais.nc - 1))
	if absi(pc.x - vis.origem.x) >= 2 or absi(pc.y - vis.origem.y) >= 2:
		vis.rebase(pc)
	var rel := Vector3(cx - vis.origem.x * GP.PED, ch, cy - vis.origem.y * GP.PED)
	cam.position = rel
	cam.rotation = Vector3(pitch, yaw, 0.0)
	cam.near = clampf(ch * 0.01, 0.2, 60.0)
	cam.far = ch * 10.0 + 4000.0
	var b: int = pais.bairro_em_global(cx, cy)
	rotulo.text = "pos global (%.0f, %.0f) m | altura %.0f m | origem flutuante pedaço %s | bairro: %s | pedaços detalhados: %d | [Espaço] voo [T] cima [1-7] pontos" % [cx, cy, ch, str(vis.origem), GP.NOMES_BAIRRO[b], vis.detalhes.size()]

func _process(dt: float) -> void:
	if voando: _voo(dt)
	else: _livre(dt)
	if ch < 900.0 and detalhes_ligados:
		var d := 0.0
		if pitch > deg_to_rad(-89.0): d = ch / tan(-pitch)
		var p := GP.ped_de(cx - sin(yaw) * d, cy - cos(yaw) * d)
		# os pedaços nascem em segundo plano (WorkerThreadPool); a tela mostra um por quadro quando chega
		gestor.recolhe()
		var mostrou := false
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var k := p + Vector2i(dx, dy)
				if k.x < 0 or k.y < 0 or k.x >= pais.nc or k.y >= pais.nc: continue
				if not vis.tem_detalhe(k):
					if gestor.tem(k):
						if not mostrou:
							vis.mostra_detalhe(gestor.cache[k])
							mostrou = true
					else: gestor.pede(k)
		for k in vis.detalhes.keys():
			if absi(k.x - p.x) > 1 or absi(k.y - p.y) > 1: vis.esconde_detalhe(k)
	elif ch >= 1200.0:
		for k in vis.detalhes.keys(): vis.esconde_detalhe(k)
	_atualiza_camera()

func _voo(dt: float) -> void:
	t_voo += dt
	var t := t_voo
	var i := 0
	while i < chaves.size() - 1 and t > chaves[i][5]:
		t -= chaves[i][5]
		i += 1
	if i >= chaves.size() - 1:
		voando = false
		return
	var a: Array = chaves[i]
	var b: Array = chaves[i + 1]
	var u := smoothstep(0.0, 1.0, t / a[5])
	# altura e posição em escala logarítmica: desce de forma uniforme em "zoom"
	var h := exp(lerpf(log(a[2]), log(b[2]), u))
	pose_olhando(lerpf(a[0], b[0], u), lerpf(a[1], b[1], u), h, lerpf(a[3], b[3], u), lerpf(a[4], b[4], u))
	topo = false

func _livre(dt: float) -> void:
	var v := 0.0
	var mx := 0.0
	var my := 0.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): my -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): my += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): mx -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): mx += 1.0
	if Input.is_key_pressed(KEY_Q): yaw += dt
	if Input.is_key_pressed(KEY_E): yaw -= dt
	var vel := maxf(ch, 20.0) * (3.0 if Input.is_key_pressed(KEY_SHIFT) else 1.0)
	# frente = direção do olhar no chão
	var fx := -sin(yaw)
	var fy := -cos(yaw)
	cx += (fx * -my + cos(yaw) * mx) * vel * dt
	cy += (fy * -my - sin(yaw) * mx) * vel * dt
	cx = clampf(cx, 0.0, pais.tam)
	cy = clampf(cy, 0.0, pais.tam)

func _input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed:
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP: ch = maxf(2.0, ch * 0.85)
		if ev.button_index == MOUSE_BUTTON_WHEEL_DOWN: ch = minf(40000.0, ch * 1.18)
	if ev is InputEventKey and ev.pressed:
		match ev.keycode:
			KEY_SPACE:
				if not voando:
					t_voo = 0.0
				voando = not voando
			KEY_T:
				topo = not topo
				pitch = deg_to_rad(-90.0) if topo else deg_to_rad(-45.0)
			KEY_R: detalhes_ligados = not detalhes_ligados
			KEY_1: vai_para_pronto(1)
			KEY_2: vai_para_pronto(2)
			KEY_3: vai_para_pronto(3)
			KEY_4: vai_para_pronto(4)
			KEY_5: vai_para_pronto(5)
			KEY_6: vai_para_pronto(6)
			KEY_7: vai_para_pronto(7)
