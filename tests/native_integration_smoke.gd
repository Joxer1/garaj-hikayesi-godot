extends SceneTree

func _initialize() -> void:
    _run.call_deferred()

func _run() -> void:
    var game: Node3D = load("res://studio.tscn").instantiate()
    root.add_child(game)
    assert(game.native_shell != null)
    assert(not game.scene_prepared and root.disable_3d)
    var shell: CanvasLayer = game.native_shell
    assert(shell.current_page == "home" and not shell.has_save())
    shell.call("_new_game",2)
    var until := Time.get_ticks_msec()+9000
    while not game.scene_prepared and Time.get_ticks_msec() < until:
        await process_frame
    await process_frame
    assert(game.scene_prepared and not root.disable_3d and shell.is_game_active())
    assert(game.selected_avatar == 2 and game.avatar_resources.size() == 1)
    game.player.position.x = 2.25
    game.native_return_home()
    assert(root.disable_3d and shell.current_page == "home")
    shell.call("_resume_save")
    assert(not root.disable_3d and shell.is_game_active())
    assert(is_equal_approx(game.player.position.x,2.25))
    game.link("inventory")
    assert(shell.current_page == "inventory" and root.disable_3d)
    shell.call("_close_inventory")
    assert(not root.disable_3d)
    shell.update_requested.emit()
    await process_frame
    assert(not shell.update_text.is_empty() and not shell.update_busy)
    print("PASS native delayed 3D startup, avatar, progress save and resume, inventory and updater connected")
    quit()
