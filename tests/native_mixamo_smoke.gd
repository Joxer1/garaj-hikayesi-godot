extends SceneTree
func _initialize(): run.call_deferred()
func run():
    if not ResourceLoader.exists("res://native_motion/Deniz.res"):
        if "--require-mixamo" in OS.get_cmdline_user_args():
            push_error("Licensed local Mixamo library is missing.")
            quit(1)
        else:
            print("SKIP: licensed assets are not in the public source checkout.")
            quit()
        return
    var studio:Node=load("res://studio.tscn").instantiate()
    root.add_child(studio)
    studio.native_shell._new_game(0)
    while not studio.scene_prepared or not studio.native_shell.active_game: await process_frame
    for index in range(4):
        studio.build_avatar(index)
        var model:Node=studio.avatar_pool[index]
        var rig:Skeleton3D=model.find_children("*","Skeleton3D",true,false)[0]
        var anim:AnimationPlayer=studio.avatar_animators[index]
        assert(anim.has_animation_library(&"garage_motion"))
        for name in [&"Idle",&"Walk",&"Run"]:
            var k:StringName=studio._motion_clip(anim,name)
            assert(String(k)=="garage_motion/"+String(name))
            var a:=anim.get_animation(k)
            assert(a.get_track_count()==52 and a.loop_mode==Animation.LOOP_LINEAR)
            var path_root:=anim.get_node(anim.root_node)
            for t in range(a.get_track_count()):
                var path:=a.track_get_path(t)
                assert(a.track_get_type(t)==Animation.TYPE_ROTATION_3D and rig.find_bone(path.get_subname(0))>=0)
                assert(path_root.get_node_or_null(NodePath(path.get_concatenated_names()))==rig)
            anim.play(k,0)
            anim.seek(a.length*.41,true)
            rig.force_update_all_bone_transforms()
            assert(rig.get_bone_global_pose(rig.find_bone("foot_l")).origin.is_finite())
        assert(studio._motion_clip(anim,&"CrouchWalk")==&"Walk")
    studio.my_id="1"
    studio.read_peer({"user_id":"2","x":1.0,"y":0.0,"z":2.0,"yaw":0.0,"avatar":1,"animation":"run"})
    studio.render_peers(.1)
    assert(studio.peer_anim["2"].current_animation==&"garage_motion/Run")
    print("PASS: four actual Mixamo rotation libraries and remote avatar run, local crouch fallback")
    quit()
