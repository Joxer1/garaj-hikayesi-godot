extends SceneTree
const UI=preload("res://native_settings_ui.gd")

func _initialize() -> void:
    smoke.call_deferred()

func field(panel: Control, title: String) -> Control:
    for row in panel.body.get_children():
        if row is HBoxContainer and row.get_child(0).get_child(0).text==title:
            return row.get_child(1)
    return null

func choose(option: OptionButton, index: int) -> void:
    option.select(index)
    option.item_selected.emit(index)

func smoke() -> void:
    var output: Array=[]
    var panel=UI.create({"quality":"unrecognized","fpsLimit":999,"resolution":"x","uiScale":999,"viewDistance":0,"customers":30,"sensitivity":4.25,"controls":{"forward":"KeyT"},"volume":{"master":145}},func(s:Dictionary):
        output.append(s.duplicate(true))
        return true)
    root.add_child(panel)
    assert(panel.draft.quality=="medium" and panel.draft.fpsLimit==0)
    assert(panel.draft.sensitivity==3.0 and panel.draft.volume.master==100)
    assert(panel.draft.controls.forward=="KeyT" and panel.draft.controls.back=="KeyS")
    assert(panel.nav.get_child_count()==6)
    assert(panel.body.get_child(0).text=="Görüntü Ayarları")
    assert(panel.draft.resolution=="auto" and panel.draft.uiScale==130 and panel.draft.viewDistance==25)
    assert(not panel.draft.has("customers"))
    choose(field(panel,"Çözünürlük"),1)
    choose(field(panel,"Ekran modu"),1)
    field(panel,"V-Sync").button_pressed=false
    choose(field(panel,"FPS limiti"),2)
    choose(field(panel,"Grafik kalitesi"),2)
    var distance: HSlider=field(panel,"Görüş mesafesi")
    distance.value=75
    var ui_scale: HSlider=field(panel,"Arayüz ölçeği")
    ui_scale.value=115
    assert(ui_scale.get_parent().get_child(2).text=="115%")
    assert(field(panel,"Kaplama kalitesi")==null and field(panel,"Gölge kalitesi")==null)
    panel.apply_button.pressed.emit()
    assert(output.back().quality=="high" and output.back().resolution=="1280x720")
    assert(output.back().fullscreen and not output.back().vsync and output.back().fpsLimit==60)
    assert(output.back().viewDistance==75 and output.back().uiScale==115)
    assert(panel.feedback.text=="Ayarlar kaydedildi.")
    panel.nav.get_child(1).pressed.emit()
    assert(panel.body.get_child(0).text=="Oynanış Ayarları")
    choose(field(panel,"Ekonomi zorluğu"),2)
    var traffic: HSlider=field(panel,"NPC trafiği")
    assert(traffic.editable and field(panel,"Müşteri yoğunluğu")==null)
    traffic.value=80
    panel.nav.get_child(2).pressed.emit()
    var master:HSlider=panel.body.get_child(1).get_child(1)
    master.value=70
    panel.nav.get_child(3).pressed.emit()
    var forward:Button=panel.body.get_child(1).get_child(1)
    forward.pressed.emit()
    var event=InputEventKey.new()
    event.physical_keycode=KEY_S
    event.pressed=true
    panel._input(event)
    assert(panel.draft.controls.forward=="KeyT")
    assert(panel.feedback.text=="Bu tuş başka bir harekete atanmış.")
    forward.pressed.emit()
    event.physical_keycode=KEY_U
    panel._input(event)
    assert(panel.draft.controls.forward=="KeyU")
    panel.apply_button.pressed.emit()
    assert(output.back().volume.master==70 and output.back().economy=="hard" and output.back().traffic==80)
    assert(output.back().controls.forward=="KeyU")
    panel.nav.get_child(4).pressed.emit()
    var capacity:OptionButton=panel.body.get_child(2).get_child(1)
    assert(not capacity.disabled)
    capacity.select(2)
    capacity.item_selected.emit(2)
    assert(panel.draft.multiplayer.maxPlayers==4)
    panel.nav.get_child(5).pressed.emit()
    assert(panel.body.get_child(1).get_child(1).disabled)
    panel._reset()
    assert(panel.draft.quality=="medium" and panel.draft.controls.forward=="KeyW" and panel.draft.uiScale==110)
    print("PASS: six settings sections, migrated graphics and keys, sliders, default room capacity, reset and persisted apply payload.")
    quit()
