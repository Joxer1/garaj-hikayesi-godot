extends Control
## Lightweight Windows-only HUD; updates labels only when their content changes.
const FONT=preload("res://native_ui/ui-semibold.woff")
const ICE:=Color("#86f3f1")
var mode_panel: PanelContainer
var mode_title: Label
var mode_detail: Label
var drive_panel: PanelContainer
var speed: Label
var gear: Label
var hint_panel: PanelContainer
var hint_label: Label
var motion: Dictionary = {}

func _panel(edge: int) -> PanelContainer:
    var p:=PanelContainer.new()
    p.mouse_filter=Control.MOUSE_FILTER_IGNORE
    var s:=StyleBoxFlat.new()
    s.bg_color=Color("#071c26e8")
    s.border_color=ICE
    s.set_corner_radius_all(5)
    s.set_content_margin_all(12)
    s.set_border_width(edge,3)
    p.add_theme_stylebox_override("panel",s)
    add_child(p)
    return p

func _line(content: String, font_size: int, tint: Color = Color.WHITE) -> Label:
    var l:=Label.new()
    l.text=content
    l.add_theme_font_override("font",FONT)
    l.add_theme_font_size_override("font_size",font_size)
    l.add_theme_color_override("font_color",tint)
    l.mouse_filter=Control.MOUSE_FILTER_IGNORE
    return l

func _ready() -> void:
    mouse_filter=Control.MOUSE_FILTER_IGNORE
    mode_panel=_panel(SIDE_LEFT)
    mode_panel.position=Vector2(20,18)
    var h:=VBoxContainer.new()
    mode_panel.add_child(h)
    mode_title=_line("01  /  GALERİ",18)
    mode_detail=_line("WASD  HAREKET   ·   ESC  MENÜ",11,ICE)
    h.add_child(mode_title)
    h.add_child(mode_detail)

    drive_panel=_panel(SIDE_RIGHT)
    drive_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
    drive_panel.offset_left=-206
    drive_panel.offset_right=-20
    drive_panel.offset_top=-107
    drive_panel.offset_bottom=-19
    var box:=VBoxContainer.new()
    box.add_theme_constant_override("separation",0)
    drive_panel.add_child(box)
    gear=_line("SÜRÜŞ  /  DURUYOR",11,ICE)
    speed=_line("000 km/sa",31)
    box.add_child(gear)
    box.add_child(speed)
    drive_panel.hide()

    hint_panel=_panel(SIDE_BOTTOM)
    hint_panel.grow_horizontal=Control.GROW_DIRECTION_BOTH
    hint_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
    hint_panel.offset_top=-85
    hint_panel.offset_bottom=-30
    hint_label=_line("",17)
    hint_panel.add_child(hint_label)
    hint_panel.hide()

func _show_panel(panel: PanelContainer,on: bool) -> void:
    if panel.visible==on: return
    if motion.has(panel): motion[panel].kill()
    if on:
        panel.modulate.a=.15
        panel.show()
        var t:=create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
        motion[panel]=t
        t.tween_property(panel,"modulate:a",1.0,.20)
    else:
        panel.hide()

func update_data(driving: bool, kilometres: int, reversing: bool, online: bool, show_help: bool, desk_key: String, change_keys: String, captured: bool) -> void:
    var title := "03  /  SÜRÜŞ" if driving else ("02  /  ORTAK OTURUM" if online else "01  /  GALERİ")
    if mode_title.text!=title: mode_title.text=title
    mode_detail.visible=show_help
    var subtitle := "ESC  MENÜ" if driving else (change_keys+"  HAREKET   ·   ESC  MENÜ" if captured else "SAHNEYE TIKLA")
    if mode_detail.text!=subtitle: mode_detail.text=subtitle
    _show_panel(drive_panel,driving)
    if driving:
        var velocity := "%03d km/sa" % maxi(0,kilometres)
        if speed.text!=velocity: speed.text=velocity
        var direction := "SÜRÜŞ  /  " + ("DURUYOR" if kilometres==0 else ("GERİ" if reversing else "İLERİ"))
        if gear.text!=direction: gear.text=direction
    _show_panel(hint_panel,not desk_key.is_empty() and not driving)
    var hint:=desk_key+"   •   GALERİ OS"
    if hint_label.text!=hint: hint_label.text=hint
