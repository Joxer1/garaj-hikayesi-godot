extends SceneTree
func _initialize() -> void: _run.call_deferred()
func snap(key:String) -> void:
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image:=root.get_texture().get_image()
    assert(not image.is_empty())
    assert(image.save_png("/tmp/garaj0511-visual/"+key+".png")==OK)
func _run() -> void:
    DirAccess.make_dir_recursive_absolute("/tmp/garaj0511-visual")
    var scene:Node3D=load("res://studio.tscn").instantiate()
    root.add_child(scene)
    var menu:CanvasLayer=scene.native_shell
    await snap("home")
    menu.open_settings()
    await snap("settings")
    menu.open_multiplayer()
    await snap("lan")
    menu._avatar_pick()
    await snap("avatar")
    menu._new_game(0)
    while not scene.scene_prepared: await process_frame
    await create_timer(.45).timeout
    scene.player.position=Vector3(1.5,.03,-1.5)
    scene.player.force_update_transform()
    scene.yaw=1.31
    scene.pitch=.24
    scene.update_perspective(0)
    await snap("sky")
    scene.player.position=Vector3(1.2,.03,-3.22)
    scene.player.force_update_transform()
    scene.inspect_nearest()
    await create_timer(.85).timeout
    await snap("office")
    assert(is_instance_valid(scene.native_office) and root.disable_3d)
    scene.native_office.close()
    await process_frame
    assert(not root.disable_3d)
    print("PASS native X11 screenshots: menu, settings, LAN, avatar, live game sky and Galeri OS")
    quit()
