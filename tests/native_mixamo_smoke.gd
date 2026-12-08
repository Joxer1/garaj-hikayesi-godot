extends SceneTree
func _initialize(): run.call_deferred()

func step_physics(n: int) -> void:
    for i in range(n): await physics_frame
    await process_frame

func key(code: Key, down: bool) -> void:
    var event:=InputEventKey.new()
    event.physical_keycode=code
    event.pressed=down
    Input.parse_input_event(event)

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
        var model:Node3D=studio.avatar_pool[index]
        var rig:Skeleton3D=model.find_children("*","Skeleton3D",true,false)[0]
        var anim:AnimationPlayer=studio.avatar_animators[index]
        assert(anim.has_animation_library(&"garage_motion"))
        var standing_y:=0.0
        var saved_state:=model.process_mode
        model.process_mode=Node.PROCESS_MODE_INHERIT
        for name in [&"Idle",&"Walk",&"Run",&"CrouchIdle",&"CrouchWalk",&"JumpPrep",&"JumpAir",&"JumpLand"]:
            var k:StringName=studio._motion_clip(anim,name)
            assert(String(k)=="garage_motion/"+String(name))
            var a:=anim.get_animation(k)
            var jumping:=String(name).begins_with("Jump")
            assert(a.get_track_count()==53 and a.loop_mode==(Animation.LOOP_NONE if jumping else Animation.LOOP_LINEAR))
            var path_root:=anim.get_node(anim.root_node)
            var hips:=rig.find_bone("pelvis")
            for t in range(a.get_track_count()):
                var path:=a.track_get_path(t)
                var typ:=a.track_get_type(t)
                assert((typ==Animation.TYPE_ROTATION_3D or (typ==Animation.TYPE_POSITION_3D and path.get_subname(0)==&"pelvis")) and rig.find_bone(path.get_subname(0))>=0)
                assert(path_root.get_node_or_null(NodePath(path.get_concatenated_names()))==rig)
            var h:=0.0
            for sample in range(12):
                anim.play(k,0)
                anim.seek(a.length*sample/12.0,true)
                rig.force_update_all_bone_transforms()
                var heel:=rig.get_bone_global_pose(rig.find_bone("foot_l")).origin
                var toe:=rig.get_bone_global_pose(rig.find_bone("ball_l")).origin
                var rtoe:=rig.get_bone_global_pose(rig.find_bone("ball_r")).origin
                assert(heel.is_finite() and minf(toe.y,rtoe.y)>-.065)
                h+=rig.get_bone_global_pose(hips).origin.y/12.0
            if name==&"Idle": standing_y=h
            if name in [&"CrouchIdle",&"CrouchWalk"]: assert(standing_y-h>.17)
            anim.stop()
        model.process_mode=saved_state
    studio.third_person=true
    studio.touch_move=Vector2(0,-1)
    studio.player.position=Vector3(0,.025,1.3)
    await step_physics(20)
    assert(studio.active_anim.current_animation==&"garage_motion/Walk")
    key(KEY_SHIFT,true)
    await step_physics(19)
    assert(studio.active_anim.current_animation==&"garage_motion/Run")
    key(KEY_SHIFT,false)
    key(KEY_C,true)
    await step_physics(23)
    assert(studio.active_anim.current_animation==&"garage_motion/CrouchWalk")
    studio.touch_move=Vector2.ZERO
    await step_physics(10)
    assert(studio.active_anim.current_animation==&"garage_motion/CrouchIdle")
    key(KEY_C,false)
    await step_physics(20)
    assert(studio.active_anim.current_animation==&"garage_motion/Idle")
    assert(studio.player.is_on_floor())
    var start_y: float=studio.player.position.y
    key(KEY_SPACE,true)
    await step_physics(4)
    assert(studio.jump_stage==1 and studio.active_anim.current_animation==&"garage_motion/JumpPrep")
    assert(absf(studio.player.position.y-start_y)<.04)
    await step_physics(15)
    assert(studio.jump_stage==2 and studio.active_anim.current_animation==&"garage_motion/JumpAir")
    assert(studio.player.position.y>start_y+.24)
    key(KEY_SPACE,false)
    var saw_landing:=false
    for sample in range(50):
        await step_physics(1)
        if studio.jump_stage==3:
            saw_landing=true
            assert(studio.player.is_on_floor() and studio.active_clip==&"garage_motion/JumpLand")
            break
    assert(saw_landing)
    await step_physics(18)
    assert(studio.jump_stage==0 and studio.active_anim.current_animation==&"garage_motion/Idle")
    studio.my_id="1"
    var pose:={"user_id":"2","x":1.0,"y":0.0,"z":2.0,"yaw":0.0,"avatar":1,"animation":"run"}
    studio.read_peer(pose)
    pose.z=2.7
    studio.read_peer(pose)
    studio.render_peers(.1)
    assert(studio.peer_anim["2"].current_animation==&"garage_motion/Run")
    pose.crouch=1.0
    pose.animation="walk"
    pose.z=2.8
    studio.read_peer(pose)
    studio.render_peers(.1)
    assert(studio.peer_anim["2"].current_animation==&"garage_motion/CrouchWalk")
    pose.y=.48
    studio.read_peer(pose)
    studio.render_peers(.07)
    assert(studio.peer_anim["2"].assigned_animation==&"garage_motion/JumpAir")
    pose.y=0.0
    studio.read_peer(pose)
    for frame in range(6):
        studio.render_peers(.06)
        if studio.peer_anim["2"].assigned_animation==&"garage_motion/JumpLand": break
    assert(studio.peer_anim["2"].assigned_animation==&"garage_motion/JumpLand")
    print("PASS: gait and three non-looping jump stages on four rigs; local physics and remote transitions")
    quit()
