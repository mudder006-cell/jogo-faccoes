extends SceneTree
func _init():
	var M = preload("res://sim/mapa.gd")
	var t=Time.get_ticks_msec()
	var m = M.new(5)
	print("mapa ", Time.get_ticks_msec()-t, "ms edif=", m.edificios.size(), " covers=", m.covers.size())
	var p = m.caminho(Vector2(10,355), Vector2(250,250))
	print("path ", p.size())
	quit()
