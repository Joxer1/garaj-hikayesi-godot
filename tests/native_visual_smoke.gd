extends SceneTree

func _initialize() -> void:
    _run.call_deferred()

func capture(path:String) -> void:
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var shot:=root.get_texture().get_image()
    assert(not shot.is_empty())
    assert(shot.save_png(path)==OK)

func _run() -> void:
    var settings:=OS.get_cmdline_user_args()
    var target:="/tmp/garaj0510-screens"
    if settings.size()>0: target=settings[0]
    assert(DirAccess.make_dir_recursive_absolute(target)==OK)
    var menu:CanvasLayer=load("res://native_menu.gd").new()
    root.add_child(menu)
    await capture(target.path_join("home.png"))
    menu.open_settings()
    await capture(target.path_join("settings.png"))
    var panel:Control=menu.rows.get_child(0)
    assert(panel.nav.get_child_count()==6)
    assert(panel.art.visible)
    panel.nav.get_child(1).pressed.emit()
    await capture(target.path_join("gameplay.png"))
    menu._avatar_pick()
    await capture(target.path_join("avatar.png"))
    assert(is_instance_valid(menu.avatar_model))
    assert(menu.avatar_clip.get_visible_rect().size.x<root.size.x*.7)
    var yaw:float=menu.avatar_pivot.rotation.y
    await create_timer(.15).timeout
    assert(menu.avatar_pivot.rotation.y>yaw)
    menu._change_avatar(1)
    await capture(target.path_join("avatar-emir.png"))
    assert(menu.avatar_choice==1)
    print("PASS: native painted home, settings tabs with gallery thumbnail, and actual rotating 3D avatar preview")
    quit()
