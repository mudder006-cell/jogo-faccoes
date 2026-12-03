extends RefCounted
# Sons sintetizados por código (sem arquivos de terceiros). Perto = estalo seco; longe = estrondo abafado com eco.
const MIX := 22050

static func _wav(amostras: PackedFloat32Array) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = MIX
	w.stereo = false
	var d := PackedByteArray()
	d.resize(amostras.size() * 2)
	for i in amostras.size():
		d.encode_s16(i * 2, int(clampf(amostras[i], -1.0, 1.0) * 32000.0))
	w.data = d
	return w

# ruído com filtro passa-baixa de um polo (alfa pequeno = mais grave)
static func _ruido(rng: RandomNumberGenerator, n: int, alfa: float) -> PackedFloat32Array:
	var r := PackedFloat32Array()
	r.resize(n)
	var y := 0.0
	for i in n:
		y += alfa * (rng.randf_range(-1.0, 1.0) - y)
		r[i] = y
	return r

static func tiro(semente: int, dur: float, grave: float, estalo: float, cauda: float, eco: float) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = semente
	var n := int(MIX * dur)
	var ru := _ruido(rng, n, 0.9 if estalo > 0.5 else 0.25)
	var ru2 := _ruido(rng, n, 0.08)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / MIX
		var env_est := exp(-t * 90.0) * estalo
		var env_gra := exp(-t * (14.0 / maxf(0.2, cauda)))
		var v := ru[i] * env_est * 1.4 + ru2[i] * env_gra * 3.0 * grave + sin(TAU * 85.0 * t) * exp(-t * 28.0) * grave * 0.6
		out[i] = v
	if eco > 0.0:
		# ecos (rebatem nos prédios)
		for atraso in [0.11, 0.23, 0.37]:
			var k := int(atraso * MIX)
			for i in range(k, n):
				out[i] += out[i - k] * eco * 0.5
				eco *= 0.999
	return _wav(out)

static func explosao(semente: int, longe: bool) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = semente
	var dur := 2.2 if longe else 1.6
	var n := int(MIX * dur)
	var ru := _ruido(rng, n, 0.06 if longe else 0.15)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / MIX
		out[i] = ru[i] * exp(-t * 2.8) * 5.0 + sin(TAU * (55.0 - 20.0 * t) * t) * exp(-t * 3.0) * 0.8
		if not longe and t < 0.05:
			out[i] += rng.randf_range(-1.0, 1.0) * (1.0 - t / 0.05) * 0.6
	return _wav(out)

static func lanca(semente: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = semente
	var n := int(MIX * 0.6)
	var ru := _ruido(rng, n, 0.12)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / MIX
		out[i] = sin(TAU * (130.0 - 90.0 * t) * t) * exp(-t * 9.0) * 0.9 + ru[i] * exp(-t * 14.0) * 3.0
	return _wav(out)

# todos os sons do jogo, no formato {nome: [AudioStreamWAV, ...]}
static func gera_tudo() -> Dictionary:
	return {
		"fuzil_perto": [tiro(1, 0.35, 0.4, 1.0, 0.6, 0.0), tiro(2, 0.35, 0.4, 1.0, 0.6, 0.0)],
		"fuzil_longe": [tiro(3, 0.8, 1.0, 0.0, 1.2, 0.7), tiro(4, 0.8, 1.0, 0.0, 1.2, 0.7)],
		"mg_perto": [tiro(5, 0.22, 0.5, 1.0, 0.4, 0.0), tiro(6, 0.22, 0.5, 1.0, 0.4, 0.0)],
		"mg_longe": [tiro(7, 0.7, 1.2, 0.0, 1.0, 0.6)],
		"lanca": [lanca(8)],
		"explosao_perto": [explosao(9, false)],
		"explosao_longe": [explosao(10, true)],
	}
