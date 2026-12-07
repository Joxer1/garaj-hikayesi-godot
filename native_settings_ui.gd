extends VBoxContainer
## Stand-alone settings panel mirroring the web shell. Host owns persistence and engine application.


const ART_PATH := "res://native_ui/menu-showroom.webp"
const NAMES := ["Görüntü","Oynanış","Ses","Kontroller","Çok Oyunculu","Dil"]
const HEADINGS := ["Görüntü Ayarları","Oynanış Ayarları","Ses Ayarları","Kontrol Ayarları","Çok Oyunculu Ayarları","Dil Ayarları"]
const ICONS := ["▣","✛","♫","⌨","♟","◎"]
const TYPES := [["low","Düşük"],["medium","Orta"],["high","Yüksek"]]
const RESOLUTIONS := [
    ["auto","Otomatik"],["1280x720","1280 × 720"],["1600x900","1600 × 900"],
    ["1920x1080","1920 × 1080"],["2560x1440","2560 × 1440"],["3840x2160","3840 × 2160"]
]
const FIELDS := {
    "sensitivity":[.2,3.,.1,"×"],"fov":[55,105,1,"°"],"headBobStrength":[0,100,1,"%"],
    "cameraSwayStrength":[0,100,1,"%"],"cameraSmoothing":[0,100,1,"%"],
    "traffic":[0,100,5,"%"],"viewDistance":[25,100,5,"%"],"uiScale":[85,130,5,"%"]
}
const GAMEPLAY := [
    ["economy","Ekonomi zorluğu","choice"],["traffic","NPC trafiği","range"]
]
const SOUNDS := {
    "master":"Genel ses","menu":"Menü sesleri","ui":"Arayüz efektleri","game":"Oyun içi sesler",
    "engine":"Motor sesleri","mechanics":"Araç mekanik sesleri","ambience":"Ortam sesleri",
    "music":"Müzik","npc":"İnsan ve NPC sesleri"
}
const COMMANDS := {
    "forward":"İleri","back":"Geri","left":"Sol","right":"Sağ","interact":"Etkileşim","drive":"Araç kullanma",
    "brake":"El freni","sprint":"Koşma","inventory":"Envanter","menu":"Menü"
}
const NORMAL := Color("#e6ecf2")
const QUIET := Color("#adbacb")
const MUTED := Color("#a0a9b4")
const EDGE := Color("#343e49")
const ACCENT := Color("#76e6ed")
const OFF_SCREEN := "Bu özellik henüz Windows sürümüne bağlı değil."
const BASE := {
    "resolution":"auto","fullscreen":false,"vsync":true,"fpsLimit":0,"quality":"medium","viewDistance":100,"uiScale":110,
    "sensitivity":1.0,"fov":75,"headBob":true,"headBobStrength":68,"cameraSway":true,"cameraSwayStrength":44,
    "runCamera":true,"cameraSmoothing":25,"motionBlur":false,"tutorial":true,"autosave":true,"damage":true,
    "economy":"normal","traffic":50,
    "volume":{"master":100,"menu":65,"ui":75,"game":85,"engine":75,"mechanics":75,"ambience":65,"music":50,"npc":75},
    "controls":{"forward":"KeyW","back":"KeyS","left":"KeyA","right":"KeyD","interact":"KeyE","drive":"KeyF","brake":"Space","sprint":"ShiftLeft","inventory":"KeyI","menu":"Escape"},
    "language":"tr","multiplayer":{"publicRooms":true,"maxPlayers":8}
}
const BUS_NAMES := {
    "master":"Master","menu":"Menu","ui":"UI","game":"Game","engine":"Engine","mechanics":"Mechanics","ambience":"Ambience","music":"Music","npc":"NPC"
}

var draft: Dictionary = {}
var current := 0
var on_apply: Callable
var supported_override: Dictionary = {}
var layout: BoxContainer
var nav: GridContainer
var body: VBoxContainer
var art: PanelContainer
var separator: Control
var feedback: Label
var apply_button: Button
var capture_button: Button
var capture_action := ""
var art_ready := false
var section_tween: Tween

static func defaults() -> Dictionary:
    return BASE.duplicate(true)

static func normalized(saved: Dictionary) -> Dictionary:
    var out := defaults()
    for key in out:
        var value: Variant = saved.get(key)
        var fallback: Variant = out[key]
        if value is Dictionary and fallback is Dictionary:
            for nested in fallback:
                var candidate: Variant = value.get(nested)
                if typeof(candidate) == typeof(fallback[nested]): out[key][nested] = candidate
        elif typeof(value) == typeof(fallback):
            out[key] = value
        elif value is int and fallback is float:
            out[key] = float(value)
        elif value is float and fallback is int:
            out[key] = int(value)
    if not RESOLUTIONS.any(func(option: Array) -> bool: return option[0]==out.resolution): out.resolution="auto"
    out.uiScale=85+clampi(roundi((int(out.uiScale)-85)/5.0),0,9)*5
    if String(out.quality) not in ["low","medium","high"]: out.quality="medium"
    if int(out.fpsLimit) not in [0,30,60,120,144]: out.fpsLimit=0
    if String(out.economy) not in ["easy","normal","hard"]: out.economy="normal"
    for field in FIELDS:
        var bounds: Array = FIELDS[field]
        if out[field] is int: out[field]=clampi(out[field],int(bounds[0]),int(bounds[1]))
        else: out[field]=clampf(out[field],float(bounds[0]),float(bounds[1]))
    for bus in out.volume: out.volume[bus]=clampi(out.volume[bus],0,100)
    out.multiplayer.maxPlayers=clampi(out.multiplayer.maxPlayers,2,8)
    return out

## Third argument optionally overrides per-feature support, e.g. {"volume.menu":true}.
static func create(settings: Dictionary, apply_callback: Callable, supported: Dictionary = {}) -> Control:
    var panel = load("res://native_settings_ui.gd").new()
    panel.draft=normalized(settings)
    panel.on_apply=apply_callback
    panel.supported_override=supported.duplicate()
    panel._assemble()
    return panel

func _style(fill: Color, border: Color = Color.TRANSPARENT, radius: int = 4) -> StyleBoxFlat:
    var sty := StyleBoxFlat.new()
    sty.bg_color=fill
    sty.border_color=border
    sty.set_border_width_all(1)
    sty.set_corner_radius_all(radius)
    sty.content_margin_left=9
    sty.content_margin_right=9
    sty.content_margin_top=3
    sty.content_margin_bottom=3
    return sty

func _button(label: String, cb: Callable, active: bool = false) -> Button:
    var b := Button.new()
    b.text=label
    b.custom_minimum_size.y=36
    b.add_theme_font_size_override("font_size",16)
    b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
    b.add_theme_stylebox_override("normal",_style(Color("#174b54") if active else Color("#14262f"), Color("#6bd8df") if active else Color("#42616b")))
    b.add_theme_stylebox_override("hover",_style(Color("#22616d") if active else Color("#1c3a46"),Color("#8bfcff") if active else Color("#679aa9")))
    b.add_theme_stylebox_override("pressed",_style(Color("#174455"),ACCENT))
    b.add_theme_stylebox_override("disabled",_style(Color("#171d25"),Color("#343c48")))
    var outline := _style(Color.TRANSPARENT,Color("#aaffff"))
    outline.set_border_width_all(2)
    b.add_theme_stylebox_override("focus",outline)
    b.add_theme_color_override("font_color",NORMAL)
    b.add_theme_color_override("font_hover_color",Color.WHITE)
    b.add_theme_color_override("font_disabled_color",MUTED)
    b.pressed.connect(cb)
    return b

func _label(label: String, size: int, tint: Color = NORMAL) -> Label:
    var l := Label.new()
    l.text=label
    l.add_theme_font_size_override("font_size",size)
    l.add_theme_color_override("font_color",tint)
    l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    return l

func _assemble() -> void:
    name="NativeSettingsUI"
    size_flags_horizontal=Control.SIZE_EXPAND_FILL
    add_theme_constant_override("separation",10)
    layout=BoxContainer.new()
    layout.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    layout.add_theme_constant_override("separation",12)
    add_child(layout)
    nav=GridContainer.new()
    nav.add_theme_constant_override("h_separation",4)
    nav.add_theme_constant_override("v_separation",5)
    # A shared tab strip for home and gameplay, like the pause dashboard.
    add_child(nav)
    move_child(nav,0)
    separator=VSeparator.new()
    separator.modulate=Color("#73869e")
    layout.add_child(separator)
    separator.hide()
    body=VBoxContainer.new()
    body.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    body.custom_minimum_size.x=0
    body.add_theme_constant_override("separation",6)
    layout.add_child(body)
    art=PanelContainer.new()
    art.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
    art.custom_minimum_size.x=183
    art.add_theme_stylebox_override("panel",_style(Color("#151d28"),Color("#657487")))
    layout.add_child(art)
    var image_box := VBoxContainer.new()
    image_box.add_theme_constant_override("separation",5)
    art.add_child(image_box)
    var image := TextureRect.new()
    image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
    image.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
    image.custom_minimum_size=Vector2(160,125)
    if ResourceLoader.exists("res://native_ui/menu-roadster.webp"): image.texture=load("res://native_ui/menu-roadster.webp")
    elif ResourceLoader.exists(ART_PATH): image.texture=load(ART_PATH)
    elif ResourceLoader.exists("res://web/menu-showroom.webp"): image.texture=load("res://web/menu-showroom.webp")
    art_ready=image.texture!=null
    image_box.add_child(image)
    image_box.add_child(_label("GARAJ HİKÂYESİ  /  VİTRİN",11,QUIET))
    var actions := HBoxContainer.new()
    actions.alignment=BoxContainer.ALIGNMENT_END
    actions.add_theme_constant_override("separation",8)
    add_child(actions)
    feedback=_label("",13,QUIET)
    feedback.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    feedback.custom_minimum_size.y=26
    actions.add_child(feedback)
    actions.add_child(_button("Varsayılana Döndür",_reset))
    apply_button=_button("Uygula",_apply,true)
    actions.add_child(apply_button)
    resized.connect(_responsive)
    _draw()

func _responsive() -> void:
    var width := size.x
    var narrow := width>0 and width<630
    layout.vertical=narrow
    nav.columns=3 if narrow else 6
    nav.custom_minimum_size.x=0
    for node: Control in nav.get_children(): node.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    separator.hide()
    art.visible=art_ready and (width==0 or width>=775)

func _draw() -> void:
    _cancel_capture()
    for parent in [nav,body]:
        for child in parent.get_children():
            parent.remove_child(child)
            child.queue_free()
    for i in range(NAMES.size()):
        var button := _button(NAMES[i].to_upper(),_switch.bind(i),i==current)
        button.alignment=HORIZONTAL_ALIGNMENT_CENTER
        button.add_theme_font_size_override("font_size",14)
        nav.add_child(button)
    body.add_child(_label(HEADINGS[current],21,Color.WHITE))
    match current:
        0:
            _choice("resolution","Çözünürlük",RESOLUTIONS)
            _choice("fullscreen","Ekran modu",[[false,"Pencereli"],[true,"Tam ekran"]])
            _toggle("vsync","V-Sync")
            _choice("fpsLimit","FPS limiti",[[0,"Sınırsız"],[30,"30"],[60,"60"],[120,"120"],[144,"144"]])
            _choice("quality","Grafik kalitesi",TYPES)
            _range("viewDistance","Görüş mesafesi",FIELDS.viewDistance)
            _range("uiScale","Arayüz ölçeği",FIELDS.uiScale)
        1:
            for spec in GAMEPLAY:
                var key: String=spec[0]
                var title: String=spec[1]
                var supported := true
                var note := "" if supported else OFF_SCREEN
                match spec[2]:
                    "choice": _choice(key,title,[["easy","Kolay"],["normal","Normal"],["hard","Zor"]],note,supported)
                    "bool": _toggle(key,title,note,supported)
                    "range": _range(key,title,FIELDS[key],note,supported)
        2:
            for bus in SOUNDS:
                var key := "volume."+String(bus)
                var supported := AudioServer.get_bus_index(BUS_NAMES[bus])>=0
                _range(key,SOUNDS[bus],[0,100,1,"%"],"" if supported else OFF_SCREEN,supported)
        3:
            for action in COMMANDS: _binding(action)
        4:
            var online := not String(ProjectSettings.get_setting("garaj/online/relay_url","")).is_empty()
            body.add_child(_label("İnternet odaları davet koduyla, yerel ağ odaları IP adresiyle açılır." if online else "Bu sürümde yerel ağ odaları IP adresiyle açılır.",15,QUIET))
            _choice("multiplayer.maxPlayers","Varsayılan oyuncu limiti",[[2,"2"],[3,"3"],[4,"4"],[5,"5"],[6,"6"],[7,"7"],[8,"8"]])
        5:
            _choice("language","Arayüz dili",[["tr","Türkçe"],["en","English"]],"İngilizce çeviri bu sürümde yok.",false)
    _responsive()

func _switch(index: int) -> void:
    if index==current: return
    if section_tween != null: section_tween.kill()
    current=index
    _draw()
    body.modulate.a=1.0
    if DisplayServer.get_name()!="headless":
        body.modulate.a=.22
        section_tween=create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
        section_tween.tween_property(body,"modulate:a",1.0,.18)

func _enabled(key: String, default: bool) -> bool:
    return bool(supported_override.get(key,default))

func _field(title: String, note: String, enabled: bool) -> HBoxContainer:
    var h := HBoxContainer.new()
    h.add_theme_constant_override("separation",8)
    h.custom_minimum_size.y=32
    body.add_child(h)
    var desc := VBoxContainer.new()
    desc.add_theme_constant_override("separation",2)
    desc.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    desc.add_child(_label(title,16,NORMAL if enabled else MUTED))
    if not note.is_empty(): desc.add_child(_label(note,12,QUIET))
    h.add_child(desc)
    var line := HSeparator.new()
    line.modulate=Color("#64718775")
    body.add_child(line)
    return h

func _value(key: String) -> Variant:
    var parts := key.split(".")
    return draft[parts[0]][parts[1]] if parts.size()>1 else draft[key]

func _set_value(key: String,value: Variant) -> void:
    var parts := key.split(".")
    if parts.size()>1: draft[parts[0]][parts[1]]=value
    else: draft[key]=value

func _choice(key: String, label: String, options: Array, note: String = "", supported: bool = true) -> void:
    var enabled := _enabled(key,supported)
    var field := _field(label,note,enabled)
    var choose := OptionButton.new()
    choose.custom_minimum_size=Vector2(152,32)
    choose.add_theme_font_size_override("font_size",16)
    choose.get_popup().add_theme_font_size_override("font_size",16)
    choose.clip_text=true
    choose.size_flags_vertical=Control.SIZE_SHRINK_CENTER
    choose.disabled=not enabled
    choose.add_theme_stylebox_override("normal",_style(Color("#14262f"),Color("#4c656e")))
    choose.add_theme_stylebox_override("hover",_style(Color("#1c3a46"),Color("#679aa9")))
    choose.add_theme_stylebox_override("pressed",_style(Color("#161a24"),ACCENT))
    choose.add_theme_stylebox_override("disabled",_style(Color("#1b212b"),Color("#343b44")))
    for option in options: choose.add_item(String(option[1]))
    for i in range(options.size()):
        if _value(key)==options[i][0]:
            choose.select(i)
            break
    choose.item_selected.connect(func(i:int): _set_value(key,options[i][0]))
    field.add_child(choose)

func _toggle(key: String, label: String, note: String = "", supported: bool = true) -> void:
    var enabled := _enabled(key,supported)
    var field := _field(label,note,enabled)
    var switch := CheckButton.new()
    switch.theme_type_variation="CheckButton"
    switch.size_flags_vertical=Control.SIZE_SHRINK_CENTER
    switch.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
    for item in [["checked",true,true],["unchecked",false,true],["checked_disabled",true,false],["unchecked_disabled",false,false]]:
        switch.add_theme_icon_override(item[0],_toggle_icon(item[1],item[2]))
    switch.set_pressed_no_signal(bool(_value(key)))
    switch.disabled=not enabled
    switch.toggled.connect(func(active:bool): _set_value(key,active))
    field.add_child(switch)

static var _switch_images: Dictionary = {}

func _toggle_icon(checked: bool, enabled: bool) -> Texture2D:
    var key := str(checked)+str(enabled)
    if _switch_images.has(key): return _switch_images[key]
    var fill_value := "#277781" if checked and enabled else "#18212d"
    var border_value := "#8af7ff" if checked and enabled else "#556272"
    var dot_color := "#f8faff" if enabled else "#748091"
    var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="44" height="22"><rect x="1" y="1" width="42" height="20" rx="10" fill="%s" stroke="%s"/><circle cx="%d" cy="11" r="7" fill="%s"/></svg>' % [fill_value,border_value,33 if checked else 11,dot_color]
    var img := Image.new()
    img.load_svg_from_string(svg)
    var texture := ImageTexture.create_from_image(img)
    _switch_images[key]=texture
    return texture

func _range(key: String, label: String, spec: Array, note: String = "", supported: bool = true) -> void:
    var enabled := _enabled(key,supported)
    var field := _field(label,note,enabled)
    var slider := HSlider.new()
    slider.custom_minimum_size=Vector2(108,16)
    slider.size_flags_vertical=Control.SIZE_SHRINK_CENTER
    slider.min_value=spec[0]
    slider.max_value=spec[1]
    slider.step=spec[2]
    slider.value=float(_value(key))
    slider.editable=enabled
    slider.add_theme_stylebox_override("slider",_style(Color("#354455"),Color("#354455")))
    slider.add_theme_stylebox_override("grabber_area",_style(ACCENT,ACCENT))
    slider.add_theme_stylebox_override("grabber_area_highlight",_style(Color("#80e4ed"),ACCENT))
    var number := _label(_range_label(slider.value,spec),14)
    number.custom_minimum_size.x=38
    number.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
    number.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
    slider.value_changed.connect(func(value:float):
        _set_value(key,int(value) if float(spec[2])>=1.0 else value)
        number.text=_range_label(value,spec)
    )
    field.add_child(slider)
    field.add_child(number)

func _range_label(value: float,spec: Array) -> String:
    return (str(int(value)) if float(spec[2])>=1.0 else ("%.1f" % value))+String(spec[3])

func _binding(action: String) -> void:
    var field := _field(COMMANDS[action],"",true)
    var b := Button.new()
    b.text=_friendly(draft.controls[action])
    b.custom_minimum_size=Vector2(146,30)
    b.size_flags_vertical=Control.SIZE_SHRINK_CENTER
    b.add_theme_stylebox_override("normal",_style(Color("#14262f"),Color("#4c656e")))
    b.add_theme_stylebox_override("hover",_style(Color("#1c3a46"),Color("#679aa9")))
    b.add_theme_stylebox_override("pressed",_style(Color("#161a24"),ACCENT))
    b.pressed.connect(func():
        _cancel_capture()
        capture_button=b
        capture_action=action
        b.text="Bir tuşa bas"
        feedback.text="Bir oyun tuşuna bas…"
    )
    field.add_child(b)

func _friendly(code: String) -> String:
    var aliases := {"Escape":"Esc","Space":"Boşluk","ShiftLeft":"Sol Shift","ShiftRight":"Sağ Shift","ControlLeft":"Sol Ctrl","ControlRight":"Sağ Ctrl","ArrowUp":"Yukarı","ArrowDown":"Aşağı","ArrowLeft":"Sol","ArrowRight":"Sağ","Enter":"Enter","Backspace":"Geri Sil","Period":".","Comma":",","Minus":"-","Equal":"="}
    return String(aliases.get(code,code.trim_prefix("Key").trim_prefix("Digit")))

func _code(key: InputEventKey) -> String:
    var value := int(key.physical_keycode if key.physical_keycode!=0 else key.keycode)
    if value>=KEY_A and value<=KEY_Z: return "Key"+String.chr(value)
    if value>=KEY_0 and value<=KEY_9: return "Digit"+String.chr(value)
    if value==KEY_SHIFT: return "ShiftRight" if key.location==KEY_LOCATION_RIGHT else "ShiftLeft"
    if value==KEY_CTRL: return "ControlRight" if key.location==KEY_LOCATION_RIGHT else "ControlLeft"
    return String({KEY_ESCAPE:"Escape",KEY_SPACE:"Space",KEY_UP:"ArrowUp",KEY_DOWN:"ArrowDown",KEY_LEFT:"ArrowLeft",KEY_RIGHT:"ArrowRight",KEY_TAB:"Tab",KEY_ENTER:"Enter",KEY_BACKSPACE:"Backspace",KEY_PERIOD:"Period",KEY_COMMA:"Comma",KEY_MINUS:"Minus",KEY_EQUAL:"Equal"}.get(value,""))

func _input(event: InputEvent) -> void:
    if capture_action.is_empty() or not is_visible_in_tree() or not event is InputEventKey or not event.pressed or event.echo: return
    get_viewport().set_input_as_handled()
    var code := _code(event)
    if code.is_empty():
        feedback.text="Bu tuş desteklenmiyor. Başka bir tuş dene."
        return
    var action := capture_action
    for other in draft.controls:
        if other!=action and _resolved_code(String(draft.controls[other]))==_resolved_code(code):
            feedback.text="Bu tuş başka bir harekete atanmış."
            _cancel_capture()
            return
    draft.controls[action]=code
    feedback.text=""
    _cancel_capture()

func _resolved_code(code: String) -> String:
    if code.begins_with("Shift"): return "Shift"
    if code.begins_with("Control"): return "Control"
    return code

func _cancel_capture() -> void:
    if is_instance_valid(capture_button) and not capture_action.is_empty(): capture_button.text=_friendly(draft.controls[capture_action])
    capture_action=""
    capture_button=null

func _apply() -> void:
    _cancel_capture()
    var chosen := normalized(draft)
    var result: Variant=on_apply.call(chosen) if on_apply.is_valid() else false
    if result is bool and not result:
        feedback.text="Ayarlar kaydedilemedi. Tekrar dene."
    else:
        draft=chosen
        feedback.text="Ayarlar kaydedildi."

func _reset() -> void:
    _cancel_capture()
    draft=defaults()
    feedback.text="Varsayılanlar hazır. Kaydetmek için Uygula’ya bas."
    _draw()
