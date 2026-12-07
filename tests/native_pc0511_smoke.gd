extends SceneTree
func _initialize() -> void: _run.call_deferred()
func _key(code:Key) -> InputEventKey:
    var ev:=InputEventKey.new()
    ev.keycode=code
    ev.physical_keycode=code
    ev.pressed=true
    return ev
func _run() -> void:
    var game:Node3D=load("res://studio.tscn").instantiate()
    root.add_child(game)
    var menu:CanvasLayer=game.native_shell
    assert(menu.current_page=="home")
    assert(is_equal_approx(menu.scaled_ui.scale.x,1.1))
    menu.open_settings()
    var next:Dictionary=menu.preferences.duplicate(true)
    next.uiScale=125
    next.traffic=80
    next.viewDistance=60
    next.vsync=false
    assert(menu._apply_native_settings(next))
    assert(is_equal_approx(menu.scaled_ui.scale.x,1.25))
    menu._new_game(2)
    var until:=Time.get_ticks_msec()+9000
    while not game.scene_prepared and Time.get_ticks_msec()<until: await process_frame
    await process_frame
    assert(game.scene_prepared and menu.is_game_active())
    assert(game.gallery_sky.shader.resource_path=="res://native_sky.gdshader")
    assert(game.traffic_density==80 and game.view.far==60)
    game.tick_native_traffic(6.0)
    assert(game.traffic_cars.size()==1 and game.traffic_cars[0].visible)
    game.player.position=Vector3(0,.04,2)
    game.player.force_update_transform()
    game._unhandled_input(_key(KEY_E))
    assert(menu.current_page=="playing" and game.native_office==null and not game.office_active)
    game._unhandled_input(_key(KEY_I))
    assert(menu.current_page=="garage")
    menu._close_garage()
    game.player.position=Vector3(1.2,.04,-3.22)
    game.player.force_update_transform()
    game._unhandled_input(_key(KEY_E))
    await create_timer(.7).timeout
    assert(is_instance_valid(game.native_office) and game.office_active and root.disable_3d)
    assert(menu.office_trade("buy","city"))
    assert(menu.state.owned.has("city") and not menu.state.office.ledger.is_empty())
    game.native_office.close()
    await process_frame
    assert(game.native_office==null and not game.office_active and not root.disable_3d)
    print("PASS: Windows UI scale, settings, game sky/traffic, scoped E key, inventory, Galeri OS and transaction")
    quit()
