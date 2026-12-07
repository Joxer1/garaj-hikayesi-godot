extends SceneTree
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
    var studio:Node=load("res://studio.tscn").instantiate()
    root.add_child(studio)
    var menu=studio.native_shell
    assert(not studio.scene_prepared)
    menu._new_game(0)
    assert(menu.current_page=="loading")
    assert(menu.subtitle.text=="Oturum hazırlanıyor")
    while not studio.scene_prepared or not menu.active_game: await process_frame
    var esc:=InputEventKey.new()
    esc.pressed=true
    esc.keycode=KEY_ESCAPE
    esc.physical_keycode=KEY_ESCAPE
    var actor=studio.player
    var old_pos:Vector3=actor.position
    studio._unhandled_input(esc)
    assert(menu.current_page=="pause" and studio.game_pause and not root.disable_3d)
    assert(menu.pause_grid.get_child_count()==6)
    menu.pause_grid.get_child(1).pressed.emit()
    assert(menu.current_page=="settings" and menu.pause_dim.visible)
    menu._unhandled_key_input(esc)
    assert(menu.current_page=="pause")
    menu.pause_grid.get_child(2).pressed.emit()
    assert(menu.pause_note.text=="Oyun kaydedildi.")
    menu._unhandled_key_input(esc)
    assert(menu.current_page=="playing" and not studio.game_pause and studio.player==actor)
    assert(old_pos.is_equal_approx(actor.position))
    studio._unhandled_input(esc)
    menu.pause_grid.get_child(3).pressed.emit()
    assert(menu.current_page=="home" and studio.game_pause and root.disable_3d)
    print("PASS: real Esc input, loading, pause settings, manual save, same scene on resume, home")
    quit()
