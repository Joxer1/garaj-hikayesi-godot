extends CanvasLayer
## Native counterpart to the web menu. The 2D showroom shares the same shipped art.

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
const UI_ASSETS := "res://native_ui/"
const BASE := Color("#0d1116")
const FONT_MEDIUM = preload("res://native_ui/ui-medium.woff")
const FONT_BOLD = preload("res://native_ui/ui-semibold.woff")
const SHOWROOM = preload("res://native_ui/menu-showroom.webp")
const BUTTON_SOUND = preload("res://native_ui/button.wav")
const CONFIRM_SOUND = preload("res://native_ui/confirm.wav")
const SETTINGS_UI = preload("res://native_settings_ui.gd")
const SUGGESTED_NAME := "Oyuncu"
const INK := Color("#11131b")
const PAPER := Color("#f5f5f8")
const SOFT := Color("#afb5c5")
const RED := Color("#e43d46")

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
var update_cached := false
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
var home_brand: VBoxContainer
var profile_chip: Button
var content_card: PanelContainer
var card_layout: VBoxContainer
var deck: HBoxContainer
var menu_scroll: ScrollContainer
var subheader: HBoxContainer
var subheading: Label
var version_badge: Label
var ui_sound: AudioStreamPlayer
var display_name := SUGGESTED_NAME
var active_slot := ""
var running_slot := ""
var save_slots: Dictionary = {}
var scaled_ui: Control
var game_overlay: Control
var lan: Node
var lan_status := ""
var avatar_stage: SubViewportContainer
var avatar_clip: SubViewport
var avatar_model: Node3D
var avatar_pivot: Node3D
var avatar_name: Label
var avatar_choice := 0
var spinner_on := true
var dragging := false

func _ready() -> void:
    layer = 20
    read_config()
    preferences=SETTINGS_UI.normalized(preferences)
    _build_interface()
    interval = Timer.new()
    interval.wait_time = 15.0
    interval.process_mode = Node.PROCESS_MODE_ALWAYS
    interval.timeout.connect(func():
        if active_game and bool(preferences.get("autosave",true)): autosave_requested.emit()
    )
    add_child(interval)
    interval.start()
    _apply_native_display()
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
    var details: Variant = c.get_value("display","preferences",{})
    if details is Dictionary: preferences.merge(details,true)
    display_name = String(c.get_value("profile","name",SUGGESTED_NAME)).strip_edges().left(20)
    if display_name.is_empty(): display_name = SUGGESTED_NAME
    var found_slots: Variant = c.get_value("game","slots",{})
    if found_slots is Dictionary: save_slots = found_slots
    active_slot = String(c.get_value("game","active_slot",""))
    var recovered: Variant = save_slots[active_slot].get("state",{}) if save_slots.get(active_slot) is Dictionary else c.get_value("game","state",{})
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
        if active_slot.is_empty() or not save_slots.has(active_slot):
            active_slot = "windows-legacy"
            save_slots[active_slot] = {"name":"Galeri kaydı","state":state.duplicate(true),"updated":0}

func write_config() -> bool:
    var folder := ProjectSettings.globalize_path(CONFIG_ROOT)
    if DirAccess.make_dir_recursive_absolute(folder) != OK: return false
    var c := ConfigFile.new()
    c.set_value("display","quality",preferences.quality)
    c.set_value("display","fullscreen",preferences.fullscreen)
    c.set_value("display","fps",preferences.fpsLimit)
    c.set_value("display","preferences",preferences)
    c.set_value("profile","name",display_name)
    if not active_slot.is_empty() and not state.is_empty() and save_slots.has(active_slot):
        save_slots[active_slot].state = state.duplicate(true)
        save_slots[active_slot].updated = int(Time.get_unix_time_from_system())
    c.set_value("game","state",state)
    c.set_value("game","slots",save_slots)
    c.set_value("game","active_slot",active_slot)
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
        footer.show()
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
    var resolution := String(preferences.get("resolution","auto"))
    if resolution!="auto": profile.resolution=resolution
    profile.viewDistance=int(preferences.get("viewDistance",100))
    for key in ["controls","headBob","headBobStrength","cameraSway","cameraSwayStrength","runCamera","cameraSmoothing","sensitivity","fov","tutorial","autosave","economy","traffic"]:
        if preferences.has(key): profile[key] = preferences.get(key)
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
    b.add_theme_stylebox_override("normal",_box(Color("#841a26") if primary else Color("#17202b"), Color("#b44953") if primary else Color("#424b55"),4))
    b.add_theme_stylebox_override("hover",_box(Color("#b72a38") if primary else Color("#3a1e2a"), Color("#ed6976"),4))
    b.add_theme_stylebox_override("pressed",_box(Color("#a31f38") if primary else Color("#1a1d2a"),RED))
    b.add_theme_stylebox_override("disabled",_box(Color("#1d202b"),Color("#292d3b")))
    var focus := _box(Color.TRANSPARENT,Color("#ff9ca9"))
    focus.set_border_width_all(2)
    b.add_theme_stylebox_override("focus",focus)
    b.pressed.connect(func(): play_ui(); callback.call())
    return b

func play_ui(confirm: bool = false) -> void:
    if not is_instance_valid(ui_sound): return
    var volume: Dictionary = preferences.get("volume",{})
    var ratio := float(volume.get("master",100))/100.0 * float(volume.get("ui",75) if confirm else volume.get("menu",65))/100.0
    if ratio <= 0.0: return
    ui_sound.volume_db = linear_to_db(ratio) - 5.0
    ui_sound.stream = CONFIRM_SOUND if confirm else BUTTON_SOUND
    ui_sound.play()

func _image(texture: Texture2D, cover: bool = true) -> TextureRect:
    var image := TextureRect.new()
    image.texture = texture
    image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED if cover else TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    image.mouse_filter = Control.MOUSE_FILTER_IGNORE
    return image

func _label_icon(id: String) -> Texture2D:
    var path := UI_ASSETS + id + ".svg"
    return load(path) as Texture2D if ResourceLoader.exists(path) else null

func _full(control: Control, host: Node) -> void:
    host.add_child(control)
    control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _build_interface() -> void:
    ui_sound = AudioStreamPlayer.new()
    ui_sound.max_polyphony = 1
    add_child(ui_sound)
    screen = Control.new()
    _full(screen,self)
    var theme := Theme.new()
    theme.default_font = FONT_MEDIUM
    theme.default_font_size = 18
    theme.set_font("font","Button", FONT_BOLD)
    screen.theme = theme
    _full(_image(SHOWROOM),screen)
    var gradient := Gradient.new()
    gradient.offsets = PackedFloat32Array([0.0,.36,.72,1.0])
    gradient.colors = PackedColorArray([Color("#030407f3"),Color("#070b11e0"),Color("#08101b3c"),Color("#08101b18")])
    var shade := GradientTexture2D.new()
    shade.gradient = gradient
    shade.width = 128
    shade.height = 1
    var shaded := TextureRect.new()
    shaded.texture = shade
    shaded.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    shaded.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _full(shaded,screen)

    var frame_outline := Panel.new()
    frame_outline.add_theme_stylebox_override("panel",_box(Color.TRANSPARENT,Color("#8094a86f"),13))
    frame_outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _full(frame_outline,screen)
    frame_outline.offset_top=10
    frame_outline.offset_bottom=-10
    frame_outline.offset_left=10
    frame_outline.offset_right=-10

    scaled_ui = Control.new()
    screen.add_child(scaled_ui)
    scaled_ui.mouse_filter=Control.MOUSE_FILTER_IGNORE
    menu_scroll = ScrollContainer.new()
    menu_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    _full(menu_scroll,scaled_ui)
    menu_scroll.offset_bottom=-40
    var margins := MarginContainer.new()
    margins.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    margins.size_flags_vertical = Control.SIZE_EXPAND_FILL
    for side in ["left","right"]: margins.add_theme_constant_override("margin_"+side,42)
    margins.add_theme_constant_override("margin_top",32)
    margins.add_theme_constant_override("margin_bottom",14)
    menu_scroll.add_child(margins)
    deck = HBoxContainer.new()
    margins.add_child(deck)
    content_card = PanelContainer.new()
    content_card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
    deck.add_child(content_card)
    card_layout = VBoxContainer.new()
    card_layout.add_theme_constant_override("separation",9)
    content_card.add_child(card_layout)

    home_brand = VBoxContainer.new()
    home_brand.add_theme_constant_override("separation",0)
    card_layout.add_child(home_brand)
    var brand_car := _image(_label_icon("brand"),false)
    brand_car.custom_minimum_size = Vector2(190,43)
    brand_car.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
    home_brand.add_child(brand_car)
    var wordmark := HBoxContainer.new()
    wordmark.add_theme_constant_override("separation",4)
    home_brand.add_child(wordmark)
    var title_mark := _text("GALERİ",76)
    title_mark.autowrap_mode = TextServer.AUTOWRAP_OFF
    title_mark.add_theme_font_override("font",FONT_BOLD)
    wordmark.add_child(title_mark)
    wordmark.add_child(_text(".",44,RED))
    home_brand.add_child(_text("O T O M O T İ V   S İ M Ü L A S Y O N U",13,Color("#dce1e8")))
    var spacer := Control.new()
    spacer.custom_minimum_size.y=14
    home_brand.add_child(spacer)

    subheader = HBoxContainer.new()
    subheader.add_theme_constant_override("separation",12)
    card_layout.add_child(subheader)
    var back := _button("‹",_back_from_page)
    back.custom_minimum_size=Vector2(42,38)
    back.tooltip_text="Ana Menü"
    subheader.add_child(back)
    subheading = _text("",26)
    subheading.add_theme_font_override("font",FONT_BOLD)
    subheading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    subheader.add_child(subheading)
    heading = _text("",28)
    heading.hide()
    card_layout.add_child(heading)
    subtitle = _text("",16,SOFT)
    card_layout.add_child(subtitle)
    scoreboard = _text("",17)
    card_layout.add_child(scoreboard)
    rows = VBoxContainer.new()
    rows.add_theme_constant_override("separation",6)
    card_layout.add_child(rows)
    footer = _text("",15,SOFT)
    card_layout.add_child(footer)

    profile_chip = _button("",open_profile)
    profile_chip.alignment = HORIZONTAL_ALIGNMENT_LEFT
    profile_chip.icon = _label_icon("profile")
    profile_chip.add_theme_constant_override("icon_max_width",24)
    scaled_ui.add_child(profile_chip)
    profile_chip.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
    profile_chip.offset_left=-255
    profile_chip.offset_top=39
    profile_chip.offset_right=-44
    profile_chip.offset_bottom=91
    version_badge = _text("Windows  ·  "+version,13,SOFT)
    scaled_ui.add_child(version_badge)
    version_badge.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
    version_badge.offset_left=44
    version_badge.offset_right=260
    version_badge.offset_top=-33
    version_badge.offset_bottom=-10

    return_button = _button("Menü",func():
        if not active_game: return
        if bool(preferences.get("autosave",true)): autosave_requested.emit()
        menu_requested.emit()
    )
    game_overlay=Control.new()
    game_overlay.mouse_filter=Control.MOUSE_FILTER_IGNORE
    add_child(game_overlay)
    game_overlay.add_child(return_button)
    return_button.theme=theme
    return_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
    return_button.offset_left = -104
    return_button.offset_top = 12
    return_button.offset_right = -12
    return_button.offset_bottom = 55
    return_button.hide()
    get_viewport().size_changed.connect(_resize_composition)

func _resize_composition() -> void:
    if not is_instance_valid(scaled_ui): return
    var pixel_size:=get_viewport().get_visible_rect().size
    var ratio:=clampf(float(preferences.get("uiScale",110))/100.0,.85,1.30)
    var available:=pixel_size/ratio
    scaled_ui.scale=Vector2.ONE*ratio
    scaled_ui.size=available
    game_overlay.scale=Vector2.ONE*ratio
    game_overlay.size=available
    var full := maxf(270.0,available.x-90.0)
    var wide := current_page in ["settings","avatars","saves","multiplayer"]
    var home := current_page=="home"
    menu_scroll.offset_left = -22 if available.x < 600 else 0
    menu_scroll.offset_right = 22 if available.x < 600 else 0
    menu_scroll.offset_bottom = -38
    content_card.custom_minimum_size.x = minf(full+44.0 if available.x<600 else full,1160.0 if wide else 462.0 if not home else 322.0)
    if current_page=="avatars" and is_instance_valid(avatar_stage):
        avatar_stage.custom_minimum_size=Vector2(clampf(available.x-385,150,472),clampf(available.y-280,220,372))

func _back_from_page() -> void:
    if current_page=="garage": _close_garage()
    else: open_home()

func _page(key: String, title: String, desc: String) -> void:
    _clear_avatar_preview()
    current_page = key
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    screen.show()
    return_button.hide()
    var home := key=="home"
    home_brand.visible=home
    profile_chip.visible=home
    profile_chip.text=display_name+"   ·   Seviye "+str(1+int(float(state.get("sales",0))/5.0))
    subheader.visible=not home and key!="loading"
    subheading.text=title
    heading.text=title
    heading.visible=key=="loading"
    subtitle.text=desc
    subtitle.visible=not home and not desc.is_empty()
    scoreboard.hide()
    footer.text = ""
    footer.hide()
    updater_button = null
    deck.alignment = BoxContainer.ALIGNMENT_BEGIN if home else BoxContainer.ALIGNMENT_CENTER
    content_card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN if home else Control.SIZE_SHRINK_CENTER
    content_card.add_theme_stylebox_override("panel",_box(Color.TRANSPARENT,Color.TRANSPARENT,6) if home else _box(Color("#0b1018fa"),Color("#788494"),7))
    for child in rows.get_children():
        rows.remove_child(child)
        child.queue_free()
    _resize_composition()

func _row(label: String, callback: Callable, primary: bool = false) -> Button:
    var item := _button(label,callback,primary)
    rows.add_child(item)
    return item

func _nav(label: String, icon: String, action: Callable, primary: bool = false) -> Button:
    var b := _row(label,action,primary)
    b.alignment=HORIZONTAL_ALIGNMENT_LEFT
    b.icon=_label_icon(icon)
    b.add_theme_constant_override("icon_max_width",19)
    b.add_theme_constant_override("h_separation",13)
    b.custom_minimum_size.y=43
    return b

func open_home() -> void:
    active_game = false
    boot_wait = false
    _page("home","Galeri","")
    var resume := _nav("Oyuna Devam Et","play",_resume_save if has_save() else _avatar_pick,true)
    resume.tooltip_text = "" if has_save() else "İlk oyun için karakter seçimine geç."
    _nav("Yeni Oyun","plus",_avatar_pick)
    _nav("Çok Oyunculu","users",open_multiplayer)
    _nav("Kayıt Yükle","save",open_saves)
    _nav("Ayarlar","settings",open_settings)
    updater_button = _nav("Güncelle","rotate",func(): update_requested.emit())
    _nav("Çıkış","exit",func(): get_tree().quit())
    _sync_update_status()

func open_multiplayer() -> void:
    _page("multiplayer","Çok Oyunculu","Yerel ağ  ·  Şifre ve kayıt gerektirmez")
    if not is_instance_valid(lan):
        rows.add_child(_text("Yerel ağ bu cihazda kullanılamıyor.",18,SOFT))
        return
    lan.build(rows,display_name)

func open_profile() -> void:
    _page("profile","Hesap Girişi","Sadece oyun içi kullanıcı adını yaz. Kayıt veya şifre gerekmez.")
    var name_field := LineEdit.new()
    name_field.max_length=20
    name_field.text=display_name
    name_field.custom_minimum_size.y=42
    rows.add_child(name_field)
    _row("Giriş Yap",func():
        var new_name := name_field.text.strip_edges()
        if new_name.length()<2: return
        var old_name := display_name
        display_name=new_name
        if write_config(): open_home()
        else:
            display_name=old_name
            footer.show()
            footer.text="Profil kaydedilemedi."
    ,true)
    _row("Vazgeç",open_home)
    name_field.grab_focus()

func open_saves() -> void:
    _page("saves","Kayıt Yükle","Bu bilgisayardaki Windows kayıtları")
    if save_slots.is_empty(): rows.add_child(_text("Henüz kayıt yok.",18,SOFT))
    var ids := save_slots.keys()
    ids.sort_custom(func(a,b):return int(save_slots[a].get("updated",0))>int(save_slots[b].get("updated",0)))
    for id in ids:
        var saved: Dictionary = save_slots[id]
        var snapshot: Dictionary = saved.get("state",{})
        var actions := HBoxContainer.new()
        var name := _text(String(saved.get("name","Galeri kaydı"))+"  ·  "+_money(int(snapshot.get("money",0))),18)
        name.size_flags_horizontal=Control.SIZE_EXPAND_FILL
        actions.add_child(name)
        actions.add_child(_button("Yükle",_load_slot.bind(id),true))
        actions.add_child(_button("Sil",_ask_remove_slot.bind(id)))
        rows.add_child(actions)
    _row("Yeni kayıt",_avatar_pick,true)

func _load_slot(id: String) -> void:
    if not save_slots.has(id): return
    active_slot=id
    state=save_slots[id].state.duplicate(true)
    _resume_save()

func _ask_remove_slot(id: String) -> void:
    _page("confirm","Kaydı sil","Yalnızca seçtiğin yerel kayıt silinecek.")
    _row("Kaydı sil",func():
        var old_slots := save_slots.duplicate(true)
        var old_state := state.duplicate(true)
        var old_id := active_slot
        save_slots.erase(id)
        if active_slot==id:
            active_slot=""
            state={}
            if not save_slots.is_empty():
                active_slot=String(save_slots.keys().front())
                state=save_slots[active_slot].state.duplicate(true)
        if write_config():
            if running_slot==id: running_slot=""
            open_saves()
        else:
            save_slots=old_slots
            state=old_state
            active_slot=old_id
            footer.show()
            footer.text="Kayıt silinemedi."
    )
    _row("Vazgeç",open_saves,true)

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
    var must_restore := not opened_game or active_slot != running_slot
    opened_game = true
    running_slot=active_slot
    if must_restore: show_loading()
    start_requested.emit(state.duplicate(true),must_restore)

func _new_warning() -> void:
    _avatar_pick()

func _avatar_pick() -> void:
    _page("avatars","Karakter Seçimi","Galeriye girmeden önce karakterini seç.")
    avatar_choice=int(state.get("avatar",0))
    spinner_on=true
    var layout:=HBoxContainer.new()
    layout.add_theme_constant_override("separation",28)
    rows.add_child(layout)
    var left:=VBoxContainer.new()
    left.custom_minimum_size.x=232
    layout.add_child(left)
    var grid:=GridContainer.new()
    grid.columns=2
    grid.add_theme_constant_override("h_separation",8)
    grid.add_theme_constant_override("v_separation",8)
    left.add_child(grid)
    for i in range(AVATARS.size()):
        var pick:=_button(AVATARS[i],_change_avatar.bind(i))
        pick.icon=load(UI_ASSETS+"avatar-"+AVATARS[i].to_lower()+".webp") as Texture2D
        pick.expand_icon=true
        pick.add_theme_constant_override("icon_max_width",48)
        pick.custom_minimum_size=Vector2(110,52)
        grid.add_child(pick)
    var gap:=Control.new()
    gap.custom_minimum_size.y=8
    left.add_child(gap)
    left.add_child(_button("Galeriye gir",func():_new_game(avatar_choice),true))
    var right:=VBoxContainer.new()
    right.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    layout.add_child(right)
    avatar_name=_text("",21)
    avatar_name.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
    right.add_child(avatar_name)
    avatar_stage=SubViewportContainer.new()
    avatar_stage.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
    avatar_stage.stretch=true
    avatar_stage.stretch_shrink=1
    avatar_stage.mouse_default_cursor_shape=Control.CURSOR_DRAG
    avatar_stage.gui_input.connect(_spin_input)
    right.add_child(avatar_stage)
    _resize_composition()
    avatar_clip=SubViewport.new()
    avatar_clip.own_world_3d=true
    avatar_clip.transparent_bg=false
    avatar_clip.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    avatar_stage.add_child(avatar_clip)
    var studio:=WorldEnvironment.new()
    studio.environment=Environment.new()
    studio.environment.background_mode=Environment.BG_COLOR
    studio.environment.background_color=Color("#101925")
    studio.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    studio.environment.ambient_light_color=Color("#c9d7ed")
    studio.environment.ambient_light_energy=.85
    avatar_clip.add_child(studio)
    avatar_pivot=Node3D.new()
    avatar_clip.add_child(avatar_pivot)
    var camera:=Camera3D.new()
    camera.position=Vector3(0,1.0,3.8)
    camera.fov=33
    avatar_clip.add_child(camera)
    camera.look_at(Vector3(0,.88,0))
    camera.make_current()
    var light:=DirectionalLight3D.new()
    light.rotation_degrees=Vector3(-38,-31,0)
    light.light_color=Color("#fff1df")
    light.light_energy=1.12
    avatar_clip.add_child(light)
    var spin:=_button("Otomatik dönüş: Açık",func():pass)
    spin.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
    spin.custom_minimum_size.x=192
    spin.toggle_mode=true
    spin.button_pressed=true
    spin.toggled.connect(func(value:bool):
        spinner_on=value
        spin.text="Otomatik dönüş: "+("Açık" if value else "Kapalı")
    )
    right.add_child(spin)
    var tip:=_text("360°  ·  Sürükleyerek döndür",14,SOFT)
    tip.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
    right.add_child(tip)
    _change_avatar(avatar_choice)

func _change_avatar(index:int) -> void:
    avatar_choice=index
    avatar_name.text="SEÇİLEN KARAKTER   ·   "+AVATARS[index]
    if is_instance_valid(avatar_model):
        avatar_pivot.remove_child(avatar_model)
        avatar_model.queue_free()
    if DisplayServer.get_name()=="headless": return
    var packed:=load(UI_ASSETS+"turn-"+AVATARS[index].to_lower()+".glb") as PackedScene
    if packed==null: return
    avatar_model=packed.instantiate() as Node3D
    avatar_pivot.add_child(avatar_model)
    var bounds:=AABB()
    var first:=true
    for node:MeshInstance3D in avatar_model.find_children("*","MeshInstance3D",true,false):
        var bounds_local := (avatar_model.global_transform.affine_inverse()*node.global_transform) * node.get_aabb()
        bounds = bounds_local if first else bounds.merge(bounds_local)
        first=false
    if bounds.size.y>.02:
        var factor:=1.74/bounds.size.y
        var center:=bounds.get_center()
        avatar_model.scale=Vector3.ONE*factor
        avatar_model.position=Vector3(-center.x,-bounds.position.y,-center.z)*factor

func _spin_input(event:InputEvent) -> void:
    if not is_instance_valid(avatar_pivot): return
    if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
        dragging=event.pressed
        avatar_stage.mouse_default_cursor_shape=Control.CURSOR_DRAG if dragging else Control.CURSOR_POINTING_HAND
    elif event is InputEventMouseMotion and dragging:
        if event.button_mask & MOUSE_BUTTON_MASK_LEFT: avatar_pivot.rotate_y(event.relative.x*.011)
        else: dragging=false

func _process(delta:float) -> void:
    if spinner_on and not dragging and is_instance_valid(avatar_pivot):
        avatar_pivot.rotate_y(delta*.42)

func _clear_avatar_preview() -> void:
    if is_instance_valid(avatar_clip):
        avatar_clip.render_target_update_mode=SubViewport.UPDATE_DISABLED
    avatar_pivot=null
    avatar_clip=null
    avatar_stage=null
    avatar_model=null
    dragging=false

func _new_game(index: int) -> void:
    if boot_wait: return
    var previous := state.duplicate(true)
    var old_id := active_slot
    var economy := String(preferences.get("economy","normal"))
    var cash := int({"easy":32000,"normal":25000,"hard":18000}.get(economy,25000))
    state = {"money":cash, "owned":[], "sales":0, "avatar":index, "play_seconds":0}
    active_slot=Crypto.new().generate_random_bytes(8).hex_encode()
    save_slots[active_slot]={"name":"Galeri "+str(save_slots.size()+1),"state":state.duplicate(true),"updated":int(Time.get_unix_time_from_system())}
    if not write_config():
        save_slots.erase(active_slot)
        active_slot=old_id
        state = previous
        footer.show()
        footer.text = "Yeni kayıt yazılamadı; önceki kayıt korundu."
        return
    opened_game = true
    running_slot=active_slot
    show_loading()
    start_requested.emit(state.duplicate(true),true)

func open_settings() -> void:
    _page("settings","Ayarlar","")
    var builder := load("res://native_settings_ui.gd") as Script
    if builder==null:
        rows.add_child(_text("Ayarlar yüklenemedi.",18,SOFT))
        return
    rows.add_child(builder.create(preferences,_apply_native_settings,{"volume.menu":true,"volume.ui":true}))

func _apply_native_settings(next:Dictionary) -> bool:
    var previous:=preferences
    preferences=SETTINGS_UI.normalized(next)
    if not write_config():
        preferences=previous
        return false
    _apply_native_display()
    _resize_composition()
    settings_requested.emit(engine_settings())
    play_ui(true)
    return true

func _apply_native_display() -> void:
    if DisplayServer.get_name()=="headless": return
    var fullscreen:=bool(preferences.get("fullscreen",false))
    DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
    DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if bool(preferences.get("vsync",true)) else DisplayServer.VSYNC_DISABLED)
    var resolution:=String(preferences.get("resolution","auto"))
    if not fullscreen and resolution.contains("x"):
        var parts:=resolution.split("x")
        var requested:=Vector2i(int(parts[0]),int(parts[1]))
        var bounds:=DisplayServer.screen_get_usable_rect()
        if requested.x>=640 and requested.y>=360 and bounds.size.x>0:
            var cap:=minf(1.0,minf(float(bounds.size.x)/requested.x,float(maxi(360,bounds.size.y-50))/requested.y))
            DisplayServer.window_set_size(Vector2i(Vector2(requested)*cap))
            DisplayServer.window_set_position(bounds.position + (bounds.size-DisplayServer.window_get_size())/2)

func office_payload() -> Dictionary:
    var snapshot:=state.duplicate(true)
    snapshot["name"]=display_name
    return snapshot

func store_office(office:Dictionary) -> bool:
    if not has_save(): return false
    var previous:Dictionary=state.get("office",{})
    state.office=office.duplicate(true)
    if write_config(): return true
    state.office=previous
    return false

func office_trade(action:String,id:String) -> bool:
    if action not in ["buy","sell"] or not CARS.has(id) or not has_save(): return false
    var item:Array=CARS[id]
    var buy:=action=="buy"
    var owned:Array=state.get("owned",[])
    var price:=int(item[1] if buy else item[2])
    if buy:
        price=roundi(price*float({"easy":.84,"hard":1.16}.get(String(preferences.get("economy","normal")),1.0)))
    if (buy and (owned.has(id) or int(state.money)<price)) or (not buy and not owned.has(id)): return false
    var old:=state.duplicate(true)
    if buy:
        owned.append(id)
        state.money-=price
    else:
        owned.erase(id)
        state.money+=price
        state.sales=int(state.get("sales",0))+1
    state.owned=owned
    var office:Dictionary=state.get("office",{})
    var ledger:Array=office.get("ledger",[])
    ledger.push_front({"title":("Araç alındı: " if buy else "Araç satıldı: ")+String(item[0]),"delta":-price if buy else price,"date":int(Time.get_unix_time_from_system()*1000.0)})
    office.ledger=ledger.slice(0,120)
    if not buy:
        for row in office.get("listings",[]):
            if row is Dictionary and String(row.get("car_id",row.get("carId","")))==id: row.active=false
    state.office=office
    if write_config():
        economy_changed.emit(state.duplicate(true))
        return true
    state=old
    return false

func office_decor(key:String,value:String,_listed_cost:int) -> bool:
    var prices:Dictionary={"wall":{"graphite":1200,"sand":1000},"lighting":{"warm":850,"cool":850},"floor":{"stone":1500},"studioLight":{"installed":3500}}
    var amount:=int(prices.get(key,{}).get(value,0))
    if amount<=0 or not has_save() or int(state.money)<amount: return false
    var office:Dictionary=state.get("office",{}).duplicate(true)
    var decor:Dictionary=office.get("decor",{})
    if decor.get(key)==value: return false
    var old_money:=int(state.money)
    decor[key]=value
    office.decor=decor
    var ledger:Array=office.get("ledger",[])
    ledger.push_front({"title":"Galeri düzenlemesi","delta":-amount,"date":int(Time.get_unix_time_from_system()*1000.0)})
    office.ledger=ledger.slice(0,120)
    state.money-=amount
    if store_office(office):
        economy_changed.emit(state.duplicate(true))
        return true
    state.money=old_money
    return false

func _money(amount: int) -> String:
    var text := str(amount)
    var offset := text.length()-3
    while offset>0:
        text = text.insert(offset,".")
        offset-=3
    return text+" ₺"

func open_my_cars(car_id:String = "") -> void:
    focused_car=car_id if CARS.has(car_id) else ""
    _page("garage","Araçlarım","Satın alma ve satış için galerideki bilgisayardan Galeri OS’u aç.")
    var owned:Array=state.get("owned",[])
    if owned.is_empty():
        rows.add_child(_text("Henüz aracın yok.",20,SOFT))
    for id in owned:
        if not CARS.has(id) or not focused_car.is_empty() and id!=focused_car: continue
        var group:=PanelContainer.new()
        group.add_theme_stylebox_override("panel",_box(Color("#141c28"),Color("#536276"),6))
        rows.add_child(group)
        var line:=HBoxContainer.new()
        group.add_child(line)
        var title:=_text(String(CARS[id][0]),20)
        title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
        line.add_child(title)
        var status:=_text("Galeride",15,Color("#a8c6ad"))
        line.add_child(status)
        if not focused_car.is_empty():
            var drive:=_button("Araca bin",_drive.bind(id),true)
            drive.custom_minimum_size.x=110
            line.add_child(drive)
    if not focused_car.is_empty(): _row("Tüm araçlarım",func():open_my_cars())
    _row("Oyuna dön",_close_garage,true)

func _close_garage() -> void:
    finish_transition()
    resume_requested.emit()

func _drive(id:String) -> void:
    if not has_save() or not state.owned.has(id): return
    _close_garage()
    drive_requested.emit(id)

func update_status(message: String, install_ready: bool = false, busy: bool = false, cached: bool = false) -> void:
    update_text = message
    update_install_ready = install_ready
    update_busy = busy
    update_cached = cached
    if current_page == "home": _sync_update_status()

func _sync_update_status() -> void:
    if not is_instance_valid(updater_button): return
    updater_button.text = "İndirilen sürümü aç" if update_cached else ("Güncellemeyi indir ve aç" if update_install_ready else "Güncelle")
    updater_button.disabled = update_busy
    footer.text = update_text
    footer.visible = not update_text.is_empty()

func _unhandled_key_input(event: InputEvent) -> void:
    if not event is InputEventKey or not event.pressed or event.echo: return
    if event.keycode != KEY_ESCAPE: return
    if current_page=="garage":
        _close_garage()
        get_viewport().set_input_as_handled()
    elif current_page in ["settings","avatars","confirm","saves","multiplayer","profile"]:
        open_home()
        get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
    if what == NOTIFICATION_WM_CLOSE_REQUEST and active_game: autosave_requested.emit()
