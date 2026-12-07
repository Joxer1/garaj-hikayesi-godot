extends CanvasLayer
## Native Galeri OS desktop. All data changes are delegated to the active save.
signal closed

const APPS := {
	"dashboard": ["▣", "Ana Panel"],
	"stock": ["◇", "Araç Stoku"],
	"listings": ["▤", "İlanlar"],
	"finance": ["₺", "Finans / Banka"],
	"decor": ["▧", "Dükkan Özelleştirme"],
	"upgrades": ["↗", "Geliştirmeler"],
	"notify": ["•", "Bildirimler"]
}
const CARS := {
	"city": ["City Compact", 7200, 6000],
	"coupe": ["Grand Tour Coupé", 13200, 11300],
	"utility": ["Trail Utility", 9600, 8200]
}
const OPTIONS := [
	["decor", "wall", "graphite", "Grafit duvarlar", 1200],
	["decor", "wall", "sand", "Sıcak kireç sıva", 1000],
	["decor", "lighting", "warm", "Sıcak aydınlatma", 850],
	["decor", "lighting", "cool", "Soğuk vitrin ışığı", 850],
	["decor", "floor", "stone", "Duman tonlu zemin", 1500],
	["upgrades", "studioLight", "installed", "Araç fotoğraf ışığı", 3500]
]
const BG := Color("#131a28")
const PANEL := Color("#1b2536")
const FRAME := Color("#596686")
const MUTED := Color("#b9c3d3")
const ACCENT := Color("#ffafbf")
const MEDIUM = preload("res://native_ui/ui-medium.woff")
const BOLD = preload("res://native_ui/ui-semibold.woff")

var _state: Dictionary = {}
var _handlers: Dictionary = {}
var _desk: Control
var _work: Control
var _task: HBoxContainer
var _start: PanelContainer
var _toast: Label
var _clock: Label
var _notes: Array[String] = []
var _windows: Dictionary = {}
var _front_id := ""
var _query := ""
var _filter := 0
var _serial := 0
var _tick: Timer
var _closing := false

func open(state: Dictionary, handlers: Dictionary) -> void:
	if is_instance_valid(_desk): return
	_state = state.duplicate(true)
	_handlers = handlers
	layer = 30
	_desk = Control.new()
	_desk.name = "GaleriOS"
	add_child(_desk)
	_desk.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var theme := Theme.new()
	theme.default_font = MEDIUM
	theme.default_font_size = 16
	_desk.theme = theme
	var sky := TextureRect.new()
	var tex := GradientTexture2D.new()
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color("#161e38"), Color("#23284a"), Color("#3b2940"), Color("#101827")])
	grad.offsets = PackedFloat32Array([0.0, 0.30, 0.73, 1.0])
	tex.gradient = grad
	tex.fill_from = Vector2(0.25,0)
	tex.fill_to = Vector2(0.7,1)
	sky.texture = tex
	sky.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_desk.add_child(sky)
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var silhouette := Polygon2D.new()
	silhouette.color = Color("#263251")
	_desk.add_child(silhouette)
	var redraw := func():
		var points := PackedVector2Array()
		for p in [Vector2(0,.75),Vector2(.15,.61),Vector2(.24,.72),Vector2(.35,.43),Vector2(.56,.72),Vector2(.68,.58),Vector2(.82,.29),Vector2(1,.57),Vector2(1,1),Vector2(0,1)]:
			points.append(p * _desk.size)
		silhouette.polygon = points
	_desk.resized.connect(redraw)
	redraw.call()
	var desktop := VBoxContainer.new()
	desktop.position = Vector2(12, 16)
	desktop.add_theme_constant_override("separation", 5)
	_desk.add_child(desktop)
	for id in APPS:
		if id == "notify": continue
		var b := _button("%s\n%s" % [APPS[id][0], APPS[id][1]], _focus.bind(id), false, 14)
		b.custom_minimum_size = Vector2(130, 53)
		b.add_theme_stylebox_override("normal", _style(Color.TRANSPARENT, Color.TRANSPARENT))
		b.add_theme_color_override("font_color", Color("#f8d0d8"))
		desktop.add_child(b)
	_work = Control.new()
	_work.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_desk.add_child(_work)
	_work.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_work.offset_left = 150
	_work.offset_top = 18
	_work.offset_right = -34
	_work.offset_bottom = -68
	var task_shell := PanelContainer.new()
	task_shell.add_theme_stylebox_override("panel", _style(Color("#151b2a"), Color("#3c4560"), 0, 7))
	_desk.add_child(task_shell)
	task_shell.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	task_shell.offset_top = -52
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	task_shell.add_child(bar)
	bar.add_child(_button("▦  Başlat", _toggle_start, true))
	var tab_scroll := ScrollContainer.new()
	tab_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tab_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	bar.add_child(tab_scroll)
	_task = HBoxContainer.new()
	_task.add_theme_constant_override("separation", 5)
	tab_scroll.add_child(_task)
	bar.add_child(_button("Bildirim", _focus.bind("notify")))
	_clock = _label("", 15, MUTED)
	bar.add_child(_clock)
	bar.add_child(_button("Bilgisayardan çık", close))
	_start = PanelContainer.new()
	_start.add_theme_stylebox_override("panel", _style(BG, FRAME, 8, 10))
	_desk.add_child(_start)
	_start.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_start.offset_left = 8
	_start.offset_top = -380
	_start.offset_bottom = -60
	_start.offset_right = 235
	var launcher := _column(_start, 5)
	launcher.add_child(_label("GALERİ OS", 17, ACCENT))
	for id in APPS:
		launcher.add_child(_button("%s  %s" % [APPS[id][0], APPS[id][1]], _focus.bind(id)))
	_start.hide()
	_toast = _label("", 15)
	_desk.add_child(_toast)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_toast.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_toast.offset_left = 150
	_toast.offset_right = -22
	_toast.offset_top = 5
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tick = Timer.new()
	_tick.wait_time = 10
	add_child(_tick)
	_tick.timeout.connect(_time)
	_tick.start()
	_time()
	_focus("dashboard")

func close() -> void:
	if _closing or not is_instance_valid(_desk): return
	_closing = true
	_desk.hide()
	set_process_input(false)
	closed.emit()
	queue_free()

func _input(event: InputEvent) -> void:
	if is_instance_valid(_desk) and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if _start.visible: _start.hide()
		else: close()

func refresh(state: Dictionary) -> void:
	_state = state.duplicate(true)
	_redraw()

func _style(fill: Color, border: Color, radius: int = 6, pad: int = 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad
	s.content_margin_bottom = pad
	return s

func _label(value: String, font_size: int = 16, color: Color = Color("#f5f6f9"), bold: bool = false) -> Label:
	var l := Label.new()
	l.text = value
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_size_override("font_size", font_size)
	if bold: l.add_theme_font_override("font", BOLD)
	return l

func _button(title: String, action: Callable, accent: bool = false, font_size: int = 15) -> Button:
	var b := Button.new()
	b.text = title
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_stylebox_override("normal", _style(Color("#9f293e") if accent else Color("#263047"), Color("#df526d") if accent else Color("#3e4960"), 5, 7))
	b.add_theme_stylebox_override("hover", _style(Color("#bd3552") if accent else Color("#372b46"), Color("#ff7790"), 5, 7))
	b.add_theme_stylebox_override("pressed", _style(Color("#7d2741"), Color("#ff7790"), 5, 7))
	b.add_theme_stylebox_override("disabled", _style(Color("#1c2334"), Color("#3b4360"), 5, 7))
	b.pressed.connect(action)
	return b

func _column(node: Node, gap: int = 10) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", gap)
	node.add_child(v)
	return v

func _box(parent: Node, fill: Color = PANEL) -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _style(fill, Color("#3e4960"), 6, 12))
	parent.add_child(p)
	return _column(p, 5)

func _time() -> void:
	_clock.text = Time.get_time_string_from_system().left(5)

func _toggle_start() -> void:
	_start.visible = not _start.visible

func _focus(id: String) -> void:
	_start.hide()
	if not _windows.has(id):
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", _style(BG, FRAME, 9, 1))
		_work.add_child(p)
		var tab := _button(APPS[id][1], _toggle_tab.bind(id), false, 13)
		_task.add_child(tab)
		var ui := _column(p, 0)
		var cap := PanelContainer.new()
		cap.add_theme_stylebox_override("panel", _style(Color("#232b3d"), Color("#414b62"), 7, 7))
		ui.add_child(cap)
		var titlebar := HBoxContainer.new()
		cap.add_child(titlebar)
		var title := _label("GALERİ OS  /  " + APPS[id][1], 15, MUTED, true)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.mouse_filter = Control.MOUSE_FILTER_STOP
		title.gui_input.connect(_drag_bar.bind(id))
		titlebar.add_child(title)
		titlebar.add_child(_button("−", _minimize.bind(id)))
		titlebar.add_child(_button("□", _maximize.bind(id)))
		titlebar.add_child(_button("×", _remove_app.bind(id)))
		var scroll := ScrollContainer.new()
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		ui.add_child(scroll)
		var inset := MarginContainer.new()
		inset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for item in ["left","right","top","bottom"]: inset.add_theme_constant_override("margin_" + item, 13)
		scroll.add_child(inset)
		var body := _column(inset)
		var shift := float(mini(_windows.size()*15, 60))
		_windows[id] = {"panel":p,"tab":tab,"body":body,"max":false,"offset":Vector2(shift, shift),"drag":false}
		_size_app(id)
		_render(id)
	var win: Dictionary = _windows[id]
	win.panel.show()
	_work.move_child(win.panel, _work.get_child_count()-1)
	_front_id = id

func _size_app(id: String) -> void:
	var w: Dictionary = _windows[id]
	var p: Control = w.panel
	var d: Vector2 = Vector2.ZERO if w.max else w.offset
	p.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	p.offset_left = d.x
	p.offset_top = d.y
	p.offset_right = 0 if w.max else d.x - 28
	p.offset_bottom = 0 if w.max else d.y - 19

func _drag_bar(event: InputEvent, id: String) -> void:
	var w: Dictionary = _windows[id]
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_focus(id)
			if event.double_click: _maximize(id)
		w.drag = event.pressed and not w.max
	elif event is InputEventMouseMotion and w.drag and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		var d: Vector2 = Vector2(w.offset) + event.relative
		w.offset = d.clamp(Vector2(-maxf(0,_work.size.x-120),0), Vector2(maxf(0,_work.size.x-120),maxf(0,_work.size.y-65)))
		_size_app(id)

func _toggle_tab(id: String) -> void:
	if _front_id == id and _windows[id].panel.visible: _minimize(id)
	else: _focus(id)

func _minimize(id: String) -> void:
	_windows[id].panel.hide()
	if _front_id == id: _front_id = ""

func _maximize(id: String) -> void:
	_windows[id].max = not _windows[id].max
	_size_app(id)

func _remove_app(id: String) -> void:
	var w: Dictionary = _windows[id]
	w.panel.queue_free()
	w.tab.queue_free()
	_windows.erase(id)
	if _front_id == id: _front_id = ""

func _redraw() -> void:
	for id in _windows: _render(id)

func _office() -> Dictionary:
	var data: Variant = _state.get("office", {})
	return data if data is Dictionary else {}

func _saved_array(key: String) -> Array:
	var data: Variant = _office().get(key, [])
	return data if data is Array else []

func _owned() -> Array:
	var data: Variant = _state.get("owned", _state.get("cars", []))
	return data if data is Array else []

func _cash(value: Variant) -> String:
	var s := str(absi(int(value)))
	var i := s.length() - 3
	while i > 0:
		s = s.insert(i, ".")
		i -= 3
	return ("−" if int(value) < 0 else "") + "₺" + s

func _date(raw: Variant) -> String:
	if raw is String: return str(raw).replace("T", " ").left(16)
	var at := int(raw)
	if at <= 0: return "—"
	if at > 100000000000: at = int(float(at)/1000)
	return Time.get_datetime_string_from_unix_time(at, true).left(16)

func _clear(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

func _notice(message: String, error: bool = false) -> void:
	_notes.push_front(message)
	if _notes.size() > 20: _notes.pop_back()
	_toast.text = message
	_toast.add_theme_color_override("font_color", ACCENT if error else Color("#bfeddb"))
	_serial += 1
	var generation := _serial
	get_tree().create_timer(2.8).timeout.connect(func():
		if generation == _serial and is_instance_valid(_toast): _toast.text = ""
	)
	if _windows.has("notify"): _render("notify")

func _pull() -> bool:
	var handler: Callable = _handlers.get("get_state", Callable())
	if not handler.is_valid(): return false
	var data: Variant = handler.call()
	if not data is Dictionary: return false
	_state = data.duplicate(true)
	return true

func _action(key: String, args: Array) -> bool:
	var handler: Callable = _handlers.get(key, Callable())
	return handler.is_valid() and bool(handler.callv(args))

func _render(id: String) -> void:
	var body: VBoxContainer = _windows[id].body
	_clear(body)
	match id:
		"dashboard": _dashboard(body)
		"stock": _stock(body)
		"listings": _listings(body)
		"finance": _finance(body)
		"decor", "upgrades": _decor(body,id)
		"notify":
			if _notes.is_empty(): body.add_child(_label("Yeni bildirim yok.", 15, MUTED))
			for note in _notes: _box(body).add_child(_label(note, 16))

func _cards(body: Node, entries: Array) -> void:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	body.add_child(flow)
	for data in entries:
		var card := _box(flow)
		card.get_parent().custom_minimum_size.x = 140
		card.add_child(_label(str(data[0]), 14, MUTED))
		card.add_child(_label(str(data[1]), 20, ACCENT, true))

func _dashboard(body: VBoxContainer) -> void:
	var hero := _box(body, Color("#30374d"))
	hero.add_child(_label("GALERİ YÖNETİM SİSTEMİ", 13, ACCENT, true))
	var owner := str(_state.get("name", _state.get("username", _state.get("nickname", "Misafir")))).strip_edges()
	hero.add_child(_label("%s Galeri" % ("Misafir" if owner.is_empty() else owner.left(24)), 31, Color.WHITE, true))
	hero.add_child(_label("Seviye %d" % (1 + floori(float(_state.get("sales",0))/5.0)), 15, MUTED))
	var shortcut := _button("Stoku yönet", _focus.bind("stock"), true)
	shortcut.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	hero.add_child(shortcut)
	var listings: Array = _saved_array("listings").filter(func(row): return row is Dictionary and row.get("active", true))
	var month := Time.get_datetime_string_from_system().left(7)
	var income := 0
	for row in _saved_array("ledger"):
		if row is Dictionary and _date(row.get("date", 0)).begins_with(month):
			income += maxi(0, int(row.get("delta",0)))
	_cards(body, [["Toplam bakiye", _cash(_state.get("money",0))], ["Araç stoku", _owned().size()], ["Aktif ilan", listings.size()], ["Toplam satış", _state.get("sales",0)], ["Bu ayın kayıtlı geliri", _cash(income)]])
	var recent := _box(body)
	recent.add_child(_label("Son ilanlar", 18, Color.WHITE, true))
	if listings.is_empty(): recent.add_child(_label("Henüz aktif ilan yok.", 15, MUTED))
	for listing in listings.slice(0,4):
		recent.add_child(_label(str(listing.get("title","İlan")) + "  ·  " + _cash(listing.get("price",0))))
	var row := HFlowContainer.new()
	body.add_child(row)
	row.add_child(_button("Araç al / sat", _focus.bind("stock")))
	row.add_child(_button("İlan oluştur", _focus.bind("listings")))
	row.add_child(_button("Finansı aç", _focus.bind("finance")))

func _stock(body: VBoxContainer) -> void:
	var controls := HBoxContainer.new()
	body.add_child(controls)
	var search := LineEdit.new()
	search.placeholder_text = "Marka, model veya fiyat ara"
	search.text = _query
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls.add_child(search)
	var filter := OptionButton.new()
	for item in ["Tümü","Galerim","Satın alınabilir","En düşük fiyat"]: filter.add_item(item)
	filter.select(_filter)
	controls.add_child(filter)
	var list := _column(body)
	search.text_changed.connect(func(value): _query = value; _stock_rows(list))
	filter.item_selected.connect(func(value): _filter = value; _stock_rows(list))
	_stock_rows(list)

func _stock_rows(list: VBoxContainer) -> void:
	_clear(list)
	var keys: Array = CARS.keys()
	if _filter == 3: keys.sort_custom(func(a,b): return CARS[a][1] < CARS[b][1])
	for id in keys:
		var info: Array = CARS[id]
		var mine: bool = _owned().has(id)
		if (_filter == 1 and not mine) or (_filter == 2 and mine): continue
		if not _query.is_empty() and not ("%s %s %s" % info).to_lower().contains(_query.to_lower().strip_edges()): continue
		var row := _row(_box(list), "◇", info[0], ("Galeride" if mine else "Katalog") + "  ·  " + _cash(info[2] if mine else info[1]))
		var b := _button("Sat" if mine else "Satın al", _trade.bind(id, mine), not mine)
		b.disabled = not mine and int(_state.get("money",0)) < int(info[1])
		row.add_child(b)
	if list.get_child_count() == 0: list.add_child(_label("Bu filtreye uygun araç yok.", 15, MUTED))

func _row(parent: Node, glyph: String, title: String, suffix: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 11)
	parent.add_child(row)
	row.add_child(_label(glyph, 24, ACCENT, true))
	var meta := _column(row, 3)
	meta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name_label := _label(title, 17, Color.WHITE, true)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	meta.add_child(name_label)
	meta.add_child(_label(suffix, 14, MUTED))
	return row

func _trade(id: String, selling: bool) -> void:
	var before := _state.duplicate(true)
	if not _action("trade", ["sell" if selling else "buy", id]):
		_notice("Araç işlemi tamamlanamadı.", true)
		return
	if not _pull():
		var next: Array = before.get("owned", []).duplicate()
		if selling: next.erase(id)
		else: next.append(id)
		_state.owned = next
		_state.money = int(before.get("money",0)) + (int(CARS[id][2]) if selling else -int(CARS[id][1]))
		_state.sales = int(before.get("sales",0)) + (1 if selling else 0)
	_notice("Araç satıldı." if selling else "Araç satın alındı.")
	_redraw()

func _finance(body: VBoxContainer) -> void:
	var ledger := _saved_array("ledger")
	var income := 0
	var expense := 0
	var today := Time.get_date_string_from_system()
	for item in ledger:
		if item is Dictionary and _date(item.get("date",0)).begins_with(today):
			var delta := int(item.get("delta",0))
			income += maxi(0,delta)
			expense -= mini(0,delta)
	_cards(body,[["Bakiye",_cash(_state.get("money",0))],["Günlük kayıtlı gelir",_cash(income)],["Günlük kayıtlı gider",_cash(expense)]])
	if ledger.is_empty(): body.add_child(_label("Bu kayıt için henüz finans hareketi yok.", 15, MUTED))
	for item in ledger.slice(0,100):
		if item is Dictionary:
			var row := _row(_box(body), "₺", str(item.get("title","İşlem")), _date(item.get("date",0)))
			row.add_child(_label(_cash(item.get("delta",0)), 17, ACCENT, true))

func _listings(body: VBoxContainer) -> void:
	var editor := _column(body)
	var b := _button("Yeni ilan", _listing_form.bind(editor, {}), true)
	body.move_child(editor,0)
	body.add_child(b)
	body.move_child(b,0)
	var listings := _saved_array("listings")
	if listings.is_empty(): body.add_child(_label("Galerinin ilan panosu boş.", 15, MUTED))
	for raw in listings:
		if not raw is Dictionary: continue
		var active := bool(raw.get("active",true))
		var row := _row(_box(body), "▤", str(raw.get("title","İlan")), "%s · %s · %s" % [_cash(raw.get("price",0)), "Yayında" if active else "Yayından kalktı", _date(raw.get("date",0))])
		var description := str(raw.get("description","")).strip_edges()
		if not description.is_empty():
			var detail := _label(description, 14, MUTED)
			detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			row.get_child(1).add_child(detail)
		row.add_child(_button("Düzenle", _listing_form.bind(editor, raw)))
		row.add_child(_button("Yayından kaldır" if active else "Sil", _listing_remove.bind(raw)))

func _field(parent: Node, title: String, text: String, limit: int) -> LineEdit:
	parent.add_child(_label(title, 14, MUTED))
	var edit := LineEdit.new()
	edit.max_length = limit
	edit.text = text
	parent.add_child(edit)
	return edit

func _listing_form(editor: VBoxContainer, prev: Dictionary) -> void:
	_clear(editor)
	var form := _box(editor)
	var owned_ids := _owned().filter(func(id): return CARS.has(id))
	if owned_ids.is_empty():
		form.add_child(_label("İlan oluşturmak için galerine önce bir araç satın al.",15,MUTED))
		return
	form.add_child(_label("Araç",14,MUTED))
	var car := OptionButton.new()
	for id in owned_ids: car.add_item(CARS[id][0])
	car.select(maxi(0, owned_ids.find(prev.get("carId",prev.get("car_id","")))))
	form.add_child(car)
	var title := _field(form,"Başlık",str(prev.get("title","")),80)
	var price := _field(form,"Satış fiyatı",str(prev.get("price","")),8)
	var year := _field(form,"Model yılı",str(prev.get("year","") if prev.get("year") != null else ""),4)
	var km := _field(form,"Kilometre",str(prev.get("km","") if prev.get("km") != null else ""),7)
	form.add_child(_label("Durum",14,MUTED))
	var condition := OptionButton.new()
	var conditions := ["Belirtilmedi","Çok iyi","İyi","Bakım gerekli"]
	for value in conditions: condition.add_item(value)
	condition.select(maxi(0,conditions.find(prev.get("condition",""))))
	form.add_child(condition)
	var description := _field(form,"Açıklama",str(prev.get("description","")),500)
	form.add_child(_button("İlanı yayımla" if prev.is_empty() else "Değişiklikleri kaydet", func():
		var car_id: String = owned_ids[car.selected]
		if title.text.strip_edges().length() < 2 or not price.text.is_valid_int() or int(price.text) < 1 or int(price.text) > 10000000 or (not year.text.is_empty() and (not year.text.is_valid_int() or int(year.text) < 1886 or int(year.text)>2100)) or (not km.text.is_empty() and (not km.text.is_valid_int() or int(km.text)<0 or int(km.text)>2000000)):
			_notice("İlan bilgilerini kontrol et.",true); return
		var list := _saved_array("listings").duplicate(true)
		for other in list:
			if other is Dictionary and other.get("active",true) and other.get("carId",other.get("car_id","")) == car_id and other.get("id") != prev.get("id"):
				_notice("Bu araç için zaten aktif bir ilan var.",true); return
		var next := {"id":str(prev.get("id",str(Time.get_unix_time_from_system()) + "-" + str(randi()))),"carId":car_id,"title":title.text.strip_edges(),"price":int(price.text),"year":null if year.text.is_empty() else int(year.text),"km":null if km.text.is_empty() else int(km.text),"condition":conditions[condition.selected],"description":description.text,"active":prev.get("active",true),"date":prev.get("date",int(Time.get_unix_time_from_system()*1000))}
		if prev.is_empty():
			if list.size() >= 100: _notice("İlan sınırına ulaşıldı.",true); return
			list.push_front(next)
		else:
			for i in list.size():
				if list[i] is Dictionary and list[i].get("id") == prev.get("id"): list[i] = next
		_save_listings(list, "İlan panosu güncellendi.")
	,true))

func _listing_remove(item: Dictionary) -> void:
	var list := _saved_array("listings").duplicate(true)
	for i in list.size():
		if list[i] is Dictionary and list[i].get("id") == item.get("id"):
			if item.get("active",true): list[i].active = false
			else: list.remove_at(i)
			break
	_save_listings(list,"İlan panosu güncellendi.")

func _save_listings(list: Array, message: String) -> void:
	var next := _office().duplicate(true)
	next.listings = list
	if not _action("store_office",[next]): _notice("İlan kaydedilemedi.",true); return
	if not _pull(): _state.office = next
	_notice(message)
	_redraw()

func _decor(body: VBoxContainer, category: String) -> void:
	var active: Variant = _office().get("decor", {})
	for item in OPTIONS:
		if item[0] != category: continue
		var installed: bool = active is Dictionary and active.get(item[1]) == item[2]
		var row := _row(_box(body), APPS[category][0], item[3], _cash(item[4]))
		var buy := _button("Kurulu" if installed else "Satın al", _buy_decor.bind(item), true)
		buy.disabled = installed or int(_state.get("money",0)) < int(item[4])
		row.add_child(buy)

func _buy_decor(item: Array) -> void:
	if not _action("purchase_decor",[item[1],item[2],item[4]]):
		_notice("Satın alma tamamlanamadı.",true)
		return
	if not _pull():
		var next := _office().duplicate(true)
		if not next.get("decor") is Dictionary: next.decor = {}
		next.decor[item[1]] = item[2]
		_state.office = next
		_state.money = int(_state.get("money",0))-int(item[4])
	_notice(str(item[3]) + " etkinleştirildi.")
	_redraw()
