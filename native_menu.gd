extends CanvasLayer
## Native-only shell. No browser, login, external fonts, or 3-D scene while opening.

signal start_requested(state: Dictionary, reset: bool)
signal settings_requested(settings: Dictionary)
signal resume_requested
signal economy_changed(state: Dictionary)
signal drive_requested(car_id: String)
signal update_requested
signal autosave_requested
signal menu_requested

const CONFIG_ROOT := "user://garaj_native"
const SAVE_PATH := CONFIG_ROOT + "/garage.cfg"
const SAVE_BACKUP := CONFIG_ROOT + "/garage.bak"
const SAVE_TEMP := CONFIG_ROOT + "/garage.tmp"
const AVATARS := ["Deniz", "Emir", "Selin", "Aras"]
const CARS := {
    "city": ["City Compact", 7200, 6000],
    "coupe": ["Grand Tour Coupé", 13200, 11300],
    "utility": ["Trail Utility", 9600, 8200]
}
const PRESETS := {
    "low": {"height":720, "viewDistance":42, "shadowQuality":"low", "shadowDistance":12, "textureQuality":"low", "reflectionQuality":"sky", "floorGloss":63},
    "medium": {"height":900, "viewDistance":65, "shadowQuality":"medium", "shadowDistance":21, "textureQuality":"medium", "reflectionQuality":"local", "floorGloss":74},
    "high": {"height":1200, "viewDistance":85, "shadowQuality":"high", "shadowDistance":30, "textureQuality":"high", "reflectionQuality":"local", "floorGloss":81}
}
const INK := Color("#11131b")
const PAPER := Color("#f5f5f8")
const SOFT := Color("#afb5c5")
const RED := Color("#d33149")

var screen: Control
var heading: Label
var subtitle: Label
var rows: VBoxContainer
var footer: Label
var scoreboard: Label
var return_button: Button
var updater_button: Button
var update_text := ""
var update_install_ready := false
var update_busy := false
var version := String(ProjectSettings.get_setting("application/config/version","0.5.9"))
var state: Dictionary = {}
var preferences := {"quality":"medium", "fullscreen":false, "fpsLimit":0}
var current_page := "home"
var opened_game := false
var active_game := false
var boot_wait := false
var focused_car := ""
var interval: Timer

func _ready() -> void:
    layer = 20
    read_config()
    _build_interface()
    interval = Timer.new()
    interval.wait_time = 15.0
    interval.process_mode = Node.PROCESS_MODE_ALWAYS
    interval.timeout.connect(func():
        if active_game: autosave_requested.emit()
    )
    add_child(interval)
    interval.start()
    if preferences.fullscreen and DisplayServer.get_name() != "headless":
        DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
    get_viewport().size_changed.connect(func(): settings_requested.emit(engine_settings()))
    open_home()

func is_game_active() -> bool:
    return active_game

func has_save() -> bool:
    return not state.is_empty()

func read_config() -> void:
    var c := ConfigFile.new()
    if c.load(SAVE_PATH) != OK and c.load(SAVE_BACKUP) != OK: return
    var quality := String(c.get_value("display","quality","medium"))
    preferences.quality = quality if PRESETS.has(quality) else "medium"
    preferences.fullscreen = bool(c.get_value("display","fullscreen",false))
    var fps := int(c.get_value("display","fps",0))
    preferences.fpsLimit = fps if fps in [0,30,60,120,144] else 0
    var recovered: Variant = c.get_value("game","state",{})
    if recovered is Dictionary and not recovered.is_empty():
        state = recovered.duplicate(true)
        state.avatar = clampi(int(state.get("avatar",0)),0,3)
        state.money = clampi(int(state.get("money",25000)),0,999999999)
        state.sales = maxi(int(state.get("sales",0)),0)
        var owned: Array[String] = []
        var previous: Variant = state.get("owned",[])
        if previous is Array:
            for item in previous:
                if item is String and CARS.has(item) and not owned.has(item): owned.append(item)
        state.owned = owned

func write_config() -> bool:
    var folder := ProjectSettings.globalize_path(CONFIG_ROOT)
    if DirAccess.make_dir_recursive_absolute(folder) != OK: return false
    var c := ConfigFile.new()
    c.set_value("display","quality",preferences.quality)
    c.set_value("display","fullscreen",preferences.fullscreen)
    c.set_value("display","fps",preferences.fpsLimit)
    c.set_value("game","state",state)
    if c.save(SAVE_TEMP) != OK: return false
    # Preserve the previous save until the complete next version is on disk.
    var path := ProjectSettings.globalize_path(SAVE_PATH)
    var backup := ProjectSettings.globalize_path(SAVE_BACKUP)
    var temp := ProjectSettings.globalize_path(SAVE_TEMP)
    if FileAccess.file_exists(path):
        if FileAccess.file_exists(backup) and DirAccess.remove_absolute(backup) != OK: return false
        if DirAccess.rename_absolute(path,backup) != OK: return false
    if DirAccess.rename_absolute(temp,path) == OK: return true
    if FileAccess.file_exists(backup): DirAccess.rename_absolute(backup,path)
    return false

func save_snapshot(snapshot: Dictionary) -> void:
    if state.is_empty(): return
    for key in ["x","y","z","yaw","pitch","avatar","play_seconds","vehicles","crouch"]:
        if snapshot.has(key): state[key] = snapshot[key]
    if not write_config() and is_instance_valid(footer):
        footer.text = "Kayıt yazılamadı. Klasör izinlerini kontrol et."

func engine_settings() -> Dictionary:
    var quality := String(preferences.quality)
    var profile: Dictionary = PRESETS.get(quality, PRESETS.medium).duplicate()
    var height: int = int(profile.height)
    profile.erase("height")
    profile.merge({
        "quality":quality, "resolution":("1280x%d" % height) if get_viewport().get_visible_rect().size.y > height else "auto",
        "fpsLimit":int(preferences.fpsLimit),"lightingPeriod":"day","sunStrength":78,
        "dynamicShadows":quality=="high","headBob":true,"headBobStrength":68,"cameraSway":true,"cameraSwayStrength":44,
        "runCamera":true,"cameraSmoothing":25,"sensitivity":1.0,"fov":75,"tutorial":true
    },true)
    return profile

func _box(fill: Color, outline: Color = Color.TRANSPARENT, radius: int = 9) -> StyleBoxFlat:
    var s := StyleBoxFlat.new()
    s.bg_color = fill
    s.border_color = outline
    s.set_border_width_all(1)
    s.set_corner_radius_all(radius)
    s.set_content_margin_all(9)
    return s

func _text(value: String, size: int, tint: Color = PAPER) -> Label:
    var label := Label.new()
    label.text = value
    label.add_theme_font_size_override("font_size",size)
    label.add_theme_color_override("font_color",tint)
    label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    return label

func _button(value: String, callback: Callable, primary: bool = false) -> Button:
    var b := Button.new()
    b.text = value
    b.custom_minimum_size = Vector2(0,44)
    b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
    b.add_theme_color_override("font_color",PAPER)
    b.add_theme_color_override("font_hover_color",Color.WHITE)
    b.add_theme_color_override("font_pressed_color",Color.WHITE)
    b.add_theme_color_override("font_disabled_color",Color("#8a90a2"))
    b.add_theme_stylebox_override("normal",_box(RED if primary else Color("#262a39"), Color("#414657")))
    b.add_theme_stylebox_override("hover",_box(Color("#e13c52") if primary else Color("#33384a"), Color("#596079")))
    b.add_theme_stylebox_override("pressed",_box(Color("#a31f38") if primary else Color("#1a1d2a"),RED))
    b.add_theme_stylebox_override("disabled",_box(Color("#1d202b"),Color("#292d3b")))
    var focus := _box(Color.TRANSPARENT,Color("#ff9ca9"))
    focus.set_border_width_all(2)
    b.add_theme_stylebox_override("focus",focus)
    b.pressed.connect(callback)
    return b

func _build_interface() -> void:
    screen = Control.new()
    add_child(screen)
    screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var fill := ColorRect.new()
    fill.color = Color("#11131b")
    screen.add_child(fill)
    fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var edge := ColorRect.new()
    edge.color = RED
    screen.add_child(edge)
    edge.anchor_right = 1
    edge.offset_bottom = 4
    edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var scroll := ScrollContainer.new()
    scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    screen.add_child(scroll)
    scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    scroll.offset_top = 4
    var center := CenterContainer.new()
    center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    center.size_flags_vertical = Control.SIZE_EXPAND_FILL
    scroll.add_child(center)
    var margin := MarginContainer.new()
    for side in ["top","bottom","left","right"]: margin.add_theme_constant_override("margin_"+side,18)
    center.add_child(margin)
    var card := PanelContainer.new()
    card.add_theme_stylebox_override("panel",_box(Color("#181b26"),Color("#343848"),14))
    margin.add_child(card)
    var layout := VBoxContainer.new()
    layout.custom_minimum_size.x = minf(460.0,maxf(272.0,get_viewport().get_visible_rect().size.x-55.0))
    get_viewport().size_changed.connect(func(): layout.custom_minimum_size.x = minf(460.0,maxf(272.0,get_viewport().get_visible_rect().size.x-55.0)))
    layout.add_theme_constant_override("separation",11)
    card.add_child(layout)
    layout.add_child(_text("GARAJ HİKÂYESİ   /   WINDOWS",14,Color("#fd8392")))
    heading = _text("",38)
    layout.add_child(heading)
    subtitle = _text("",14,SOFT)
    layout.add_child(subtitle)
    scoreboard = _text("",16)
    layout.add_child(scoreboard)
    rows = VBoxContainer.new()
    rows.add_theme_constant_override("separation",8)
    layout.add_child(rows)
    footer = _text("",13,SOFT)
    layout.add_child(footer)
    return_button = _button("Menü",func():
        if not active_game: return
        autosave_requested.emit()
        menu_requested.emit()
    )
    add_child(return_button)
    return_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
    return_button.offset_left = -104
    return_button.offset_top = 12
    return_button.offset_right = -12
    return_button.offset_bottom = 55
    return_button.hide()

func _page(key: String, title: String, desc: String) -> void:
    current_page = key
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    screen.show()
    return_button.hide()
    heading.text = title
    subtitle.text = desc
    scoreboard.hide()
    footer.text = ""
    updater_button = null
    for child in rows.get_children():
        rows.remove_child(child)
        child.queue_free()

func _row(label: String, callback: Callable, primary: bool = false) -> Button:
    var item := _button(label,callback,primary)
    rows.add_child(item)
    return item

func open_home() -> void:
    active_game = false
    boot_wait = false
    _page("home","Garaj Hikâyesi","Otomotiv galerisi  ·  Çevrim dışı Windows sürümü")
    var resume := _row("Oyuna Devam Et",func(): _resume_save(),true)
    resume.disabled = not has_save()
    _row("Yeni Oyun",func(): _new_warning() if has_save() else _avatar_pick())
    _row("Ayarlar",open_settings)
    updater_button = _row("Güncelle",func(): update_requested.emit())
    _row("Çıkış",func(): get_tree().quit())
    _sync_update_status()
    if has_save():
        (func():
            if is_instance_valid(resume) and resume.is_inside_tree() and current_page == "home": resume.grab_focus()
        ).call_deferred()

func show_loading() -> void:
    if boot_wait: return
    boot_wait = true
    _page("loading","Galeri hazırlanıyor","3B sahne açılıyor. Çevrim dışı oynayabilirsin.")
    var gauge := ProgressBar.new()
    gauge.indeterminate = true
    gauge.show_percentage = false
    gauge.custom_minimum_size = Vector2(0,5)
    rows.add_child(gauge)

func finish_transition() -> void:
    active_game = true
    boot_wait = false
    current_page = "playing"
    screen.hide()
    return_button.show()

func _resume_save() -> void:
    if not has_save() or boot_wait: return
    var must_restore := not opened_game
    opened_game = true
    show_loading()
    start_requested.emit(state.duplicate(true),must_restore)

func _new_warning() -> void:
    _page("confirm","Yeni oyun","Bu cihazda tek kayıt var. Yeni oyun mevcut kaydın yerini alır.")
    _row("Yeni kayıt oluştur",_avatar_pick,true)
    _row("Vazgeç",open_home)

func _avatar_pick() -> void:
    _page("avatars","Karakterini seç","Karakter modelin galeriye girince yüklenir.")
    for i in range(AVATARS.size()):
        _row(AVATARS[i],_new_game.bind(i))
    _row("Geri",open_home)

func _new_game(index: int) -> void:
    if boot_wait: return
    var previous := state.duplicate(true)
    state = {"money":25000, "owned":[], "sales":0, "avatar":index, "play_seconds":0}
    if not write_config():
        state = previous
        footer.text = "Yeni kayıt yazılamadı; önceki kayıt korundu."
        return
    opened_game = true
    show_loading()
    start_requested.emit(state.duplicate(true),true)

func open_settings() -> void:
    _page("settings","Görüntü Ayarları","Gölgeler, yansımalar ve dokular tek kalite seçeneğine bağlı.")
    var pending := preferences.duplicate()
    rows.add_child(_text("Grafik kalitesi",15))
    var quality := OptionButton.new()
    quality.custom_minimum_size.y = 40
    for value in ["Düşük","Orta","Yüksek"]: quality.add_item(value)
    var choices := ["low","medium","high"]
    quality.select(choices.find(preferences.quality))
    quality.item_selected.connect(func(i:int): pending.quality = choices[i])
    rows.add_child(quality)
    rows.add_child(_text("FPS limiti",15))
    var fps := OptionButton.new()
    fps.custom_minimum_size.y = 40
    var values := [0,30,60,120,144]
    for value in values: fps.add_item("Sınırsız" if value==0 else str(value))
    fps.select(values.find(preferences.fpsLimit))
    fps.item_selected.connect(func(i:int): pending.fpsLimit = values[i])
    rows.add_child(fps)
    var fullscreen := CheckButton.new()
    fullscreen.text = "Tam ekran"
    fullscreen.custom_minimum_size.y = 38
    fullscreen.set_pressed_no_signal(preferences.fullscreen)
    fullscreen.toggled.connect(func(on:bool): pending.fullscreen = on)
    rows.add_child(fullscreen)
    _row("Uygula",func():
        var previous := preferences.duplicate()
        preferences = pending.duplicate()
        if not write_config():
            preferences = previous
            footer.text = "Ayarlar yazılamadı. Tekrar dene."
            return
        if DisplayServer.get_name() != "headless":
            DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if preferences.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
        settings_requested.emit(engine_settings())
        footer.text = "Ayarlar kaydedildi."
    ,true)
    _row("Geri",open_home)

func _money(amount: int) -> String:
    var text := str(amount)
    var offset := text.length()-3
    while offset>0:
        text = text.insert(offset,".")
        offset-=3
    return text+" ₺"

func open_inventory(car_id: String = "") -> void:
    if not has_save(): return
    focused_car = car_id if CARS.has(car_id) else ""
    _page("inventory","Galeri envanteri","Araç al, sat veya sahip olduğun bir araca bin.")
    scoreboard.text = "Bakiye  ·  "+_money(int(state.money))
    scoreboard.show()
    for id in CARS.keys():
        if not focused_car.is_empty() and id!=focused_car: continue
        var info: Array = CARS[id]
        var owned := bool(state.owned.has(id))
        rows.add_child(_text(str(info[0])+"   ·   "+("Galerine ait" if owned else _money(int(info[1]))),15))
        var actions := HBoxContainer.new()
        actions.add_theme_constant_override("separation",8)
        rows.add_child(actions)
        if owned:
            var sell := _button("Sat · "+_money(int(info[2])),_trade.bind(id,false))
            var drive := _button("Araca bin",_drive.bind(id),true)
            sell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
            drive.size_flags_horizontal = Control.SIZE_EXPAND_FILL
            actions.add_child(sell)
            actions.add_child(drive)
        else:
            var buy := _button("Satın al",_trade.bind(id,true),true)
            buy.disabled = int(state.money)<int(info[1])
            buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
            actions.add_child(buy)
    if not focused_car.is_empty(): _row("Tüm araçlar",func(): open_inventory())
    _row("Oyuna dön",_close_inventory)

func _trade(id: String, buy: bool) -> void:
    if not CARS.has(id) or not has_save(): return
    var info: Array = CARS[id]
    var old := state.duplicate(true)
    if buy:
        if state.owned.has(id) or int(state.money)<int(info[1]): return
        state.owned.append(id)
        state.money -= int(info[1])
    else:
        if not state.owned.has(id): return
        state.owned.erase(id)
        state.money += int(info[2])
        state.sales = int(state.get("sales",0))+1
    if not write_config():
        state = old
        footer.text = "İşlem kaydedilemedi."
        return
    economy_changed.emit(state.duplicate(true))
    open_inventory(focused_car)
    footer.text = "Araç satın alındı." if buy else "Araç satıldı."

func _close_inventory() -> void:
    finish_transition()
    resume_requested.emit()

func _drive(id: String) -> void:
    if not has_save() or not state.owned.has(id): return
    _close_inventory()
    drive_requested.emit(id)

func update_status(message: String, install_ready: bool = false, busy: bool = false) -> void:
    update_text = message
    update_install_ready = install_ready
    update_busy = busy
    if current_page == "home": _sync_update_status()

func _sync_update_status() -> void:
    if not is_instance_valid(updater_button): return
    updater_button.text = "Güncellemeyi indir ve aç" if update_install_ready else "Güncelle"
    updater_button.disabled = update_busy
    footer.text = ("Sürüm "+version) if update_text.is_empty() else update_text+"  ·  "+version

func _unhandled_key_input(event: InputEvent) -> void:
    if not event is InputEventKey or not event.pressed or event.echo: return
    if event.keycode != KEY_ESCAPE: return
    if current_page=="inventory":
        _close_inventory()
        get_viewport().set_input_as_handled()
    elif current_page in ["settings","avatars","confirm"]:
        open_home()
        get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
    if what == NOTIFICATION_WM_CLOSE_REQUEST and active_game: autosave_requested.emit()
