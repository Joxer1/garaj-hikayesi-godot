extends SceneTree
const UI=preload("res://native_settings_ui.gd")

func _initialize() -> void:
    smoke.call_deferred()

func smoke() -> void:
    var output: Array=[]
    var panel=UI.create({"quality":"unrecognized","fpsLimit":999,"sensitivity":4.25,"controls":{"forward":"KeyT"},"volume":{"master":145}},func(s:Dictionary):
        output.append(s.duplicate(true))
        return true)
    root.add_child(panel)
    assert(panel.draft.quality=="medium" and panel.draft.fpsLimit==0)
    assert(panel.draft.sensitivity==3.0 and panel.draft.volume.master==100)
    assert(panel.draft.controls.forward=="KeyT" and panel.draft.controls.back=="KeyS")
    assert(panel.nav.get_child_count()==6)
    assert(panel.body.get_child(0).text=="Görüntü Ayarları")
    var quality:OptionButton=panel.body.get_child(1).get_child(1)
    quality.select(2)
    quality.item_selected.emit(2)
    panel.apply_button.pressed.emit()
    assert(output.back().quality=="high")
    assert(panel.feedback.text=="Ayarlar kaydedildi.")
    panel.nav.get_child(1).pressed.emit()
    assert(panel.body.get_child(0).text=="Oynanış Ayarları")
    var camera_slider:HSlider=panel.body.get_child(1).get_child(1)
    camera_slider.value=1.5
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
    assert(output.back().volume.master==70 and is_equal_approx(output.back().sensitivity,1.5))
    assert(output.back().controls.forward=="KeyU")
    panel.nav.get_child(4).pressed.emit()
    assert(panel.body.get_child(1).get_child(1).disabled)
    panel.nav.get_child(5).pressed.emit()
    assert(panel.body.get_child(1).get_child(1).disabled)
    panel._reset()
    assert(panel.draft.quality=="medium" and panel.draft.controls.forward=="KeyW")
    print("PASS: six settings sections, migrated graphics and keys, sliders, unavailable online controls, reset and persisted apply payload.")
    quit()
