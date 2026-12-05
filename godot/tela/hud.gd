extends CanvasLayer
const K = preload("res://sim/constantes.gd")
# Interface em português: barra de topo, painel do plano do líder, painel do soldado, mensagens, ajuda.
signal pediu(acao: String)

var barra: HBoxContainer
var lbl_tempo: Label
var painel_plano: PanelContainer
var txt_plano: RichTextLabel
var painel_sol: PanelContainer
var txt_sol: RichTextLabel
var lbl_msg: Label
var lbl_dica: Label
var painel_ajuda: PanelContainer
var lbl_fim: Label
var msgs: Array = []
var botoes := {}

func _ready() -> void:
	layer = 5
	var raiz := Control.new()
	raiz.set_anchors_preset(Control.PRESET_FULL_RECT)
	raiz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(raiz)
	# barra de topo
	var pb := PanelContainer.new()
	pb.set_anchors_preset(Control.PRESET_TOP_WIDE)
	pb.add_theme_stylebox_override("panel", _estilo(Color(0.05, 0.06, 0.08, 0.85)))
	raiz.add_child(pb)
	barra = HBoxContainer.new()
	barra.add_theme_constant_override("separation", 6)
	pb.add_child(barra)
	var lbl_versao := Label.new()
	lbl_versao.text = "v" + K.VERSAO
	lbl_versao.add_theme_font_size_override("font_size", 12)
	lbl_versao.modulate = Color(1, 1, 1, 0.7)
	lbl_versao.anchor_left = 1.0
	lbl_versao.anchor_right = 1.0
	lbl_versao.anchor_top = 1.0
	lbl_versao.anchor_bottom = 1.0
	lbl_versao.offset_left = -64
	lbl_versao.offset_top = -22
	lbl_versao.offset_right = -6
	lbl_versao.offset_bottom = -4
	lbl_versao.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl_versao.mouse_filter = Control.MOUSE_FILTER_IGNORE
	raiz.add_child(lbl_versao)
	lbl_tempo = Label.new()
	lbl_tempo.custom_minimum_size = Vector2(360, 0)
	barra.add_child(lbl_tempo)
	for it in [["pausa", "Pausa"], ["v1", "1x"], ["v2", "2x"], ["v4", "4x"], ["ordem", "Ordem (O)"], ["rodada", "Rodada nova (N)"],
			["mapa", "Mapa novo (M)"], ["telhado", "Telhados (R)"], ["nevoa", "Névoa (V)"], ["ajuda", "Ajuda (H)"]]:
		var b := Button.new()
		b.text = it[1]
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func(): pediu.emit(it[0]))
		barra.add_child(b)
		botoes[it[0]] = b
	# painel do plano (esquerda)
	painel_plano = PanelContainer.new()
	painel_plano.position = Vector2(8, 48)
	painel_plano.custom_minimum_size = Vector2(400, 0)
	painel_plano.size = Vector2(400, 420)
	painel_plano.add_theme_stylebox_override("panel", _estilo(Color(0.05, 0.06, 0.08, 0.8)))
	painel_plano.mouse_filter = Control.MOUSE_FILTER_PASS
	raiz.add_child(painel_plano)
	txt_plano = RichTextLabel.new()
	txt_plano.bbcode_enabled = true
	txt_plano.scroll_active = true
	txt_plano.fit_content = false
	txt_plano.custom_minimum_size = Vector2(390, 410)
	painel_plano.add_child(txt_plano)
	# painel do soldado (direita)
	painel_sol = PanelContainer.new()
	painel_sol.anchor_left = 1.0; painel_sol.anchor_right = 1.0
	painel_sol.offset_left = -270; painel_sol.offset_right = -8
	painel_sol.offset_top = 48; painel_sol.offset_bottom = 230
	painel_sol.add_theme_stylebox_override("panel", _estilo(Color(0.05, 0.06, 0.08, 0.8)))
	painel_sol.visible = false
	raiz.add_child(painel_sol)
	txt_sol = RichTextLabel.new()
	txt_sol.bbcode_enabled = true
	painel_sol.add_child(txt_sol)
	# mensagens (embaixo)
	lbl_msg = Label.new()
	lbl_msg.anchor_top = 1.0; lbl_msg.anchor_bottom = 1.0
	lbl_msg.offset_left = 10; lbl_msg.offset_top = -120; lbl_msg.offset_bottom = -8
	lbl_msg.add_theme_color_override("font_shadow_color", Color.BLACK)
	lbl_msg.add_theme_constant_override("shadow_offset_x", 1)
	lbl_msg.add_theme_constant_override("shadow_offset_y", 1)
	raiz.add_child(lbl_msg)
	lbl_dica = Label.new()
	lbl_dica.anchor_left = 0.5; lbl_dica.anchor_right = 0.5
	lbl_dica.offset_left = -330; lbl_dica.offset_right = 330; lbl_dica.offset_top = 52
	lbl_dica.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_dica.add_theme_font_size_override("font_size", 20)
	lbl_dica.add_theme_color_override("font_color", Color(1, 0.95, 0.5))
	lbl_dica.add_theme_color_override("font_shadow_color", Color.BLACK)
	lbl_dica.add_theme_constant_override("shadow_offset_x", 2)
	lbl_dica.add_theme_constant_override("shadow_offset_y", 2)
	raiz.add_child(lbl_dica)
	lbl_fim = Label.new()
	lbl_fim.anchor_left = 0.5; lbl_fim.anchor_right = 0.5; lbl_fim.anchor_top = 0.4; lbl_fim.anchor_bottom = 0.4
	lbl_fim.offset_left = -400; lbl_fim.offset_right = 400
	lbl_fim.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_fim.add_theme_font_size_override("font_size", 34)
	lbl_fim.add_theme_color_override("font_shadow_color", Color.BLACK)
	lbl_fim.add_theme_constant_override("shadow_offset_x", 3)
	lbl_fim.add_theme_constant_override("shadow_offset_y", 3)
	raiz.add_child(lbl_fim)
	# ajuda
	painel_ajuda = PanelContainer.new()
	painel_ajuda.set_anchors_preset(Control.PRESET_CENTER)
	painel_ajuda.offset_left = -330; painel_ajuda.offset_right = 330; painel_ajuda.offset_top = -230; painel_ajuda.offset_bottom = 230
	painel_ajuda.add_theme_stylebox_override("panel", _estilo(Color(0.04, 0.05, 0.07, 0.95)))
	var al := RichTextLabel.new()
	al.bbcode_enabled = true
	al.text = AJUDA
	painel_ajuda.add_child(al)
	painel_ajuda.visible = false
	raiz.add_child(painel_ajuda)

const AJUDA := "[b]Como jogar[/b]\n\n1. Clique num quarteirão (ele fica amarelo) para ordenar ao líder: \"tome este quarteirão\". Dica: o defensor está no centro do bairro.\n2. Depois só assista. O painel da esquerda mostra o plano do líder (em fases) e o que cada sargento está fazendo.\n\n[b]Teclas[/b]\nWASD/setas: mover a câmera (Shift = mais rápido)\nBotão direito ou do meio: arrastar o mapa\nRoda do mouse: zoom (desce até o soldado)\nQ / E: girar a câmera\nClique esquerdo num soldado: seleciona; F: segue o soldado\nEspaço: pausa    1 / 2 / 4: velocidade\nR: telhados    V: névoa (só o que o líder sabe)\nN: nova rodada no mesmo mapa (o líder aprende)\nM: novo mapa    O: nova ordem    H: esta ajuda\n\n[b]Cores[/b]: azul = seu batalhão; vermelho = defensor. Soldado amarelo = ferido."

func _estilo(c: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.content_margin_left = 8; s.content_margin_right = 8; s.content_margin_top = 5; s.content_margin_bottom = 5
	s.corner_radius_bottom_left = 4; s.corner_radius_bottom_right = 4; s.corner_radius_top_left = 4; s.corner_radius_top_right = 4
	return s

func mensagem(t: String) -> void:
	msgs.append(t)
	if msgs.size() > 5: msgs.pop_front()
	lbl_msg.text = "\n".join(msgs)

func limpa_mensagens() -> void:
	msgs.clear()
	lbl_msg.text = ""
