extends SceneTree
const RT=preload("res://tools/animation/mixamo_retarget.gd")
func _initialize() -> void: verify.call_deferred()
func verify() -> void:
    for name in ["Deniz","Emir","Selin","Aras"]:
        var skin:Node=load("res://assets/"+name+".glb").instantiate()
        root.add_child(skin)
        var target:Skeleton3D=skin.find_children("*","Skeleton3D",true,false)[0]
        var donor:=Skeleton3D.new()
        root.add_child(donor)
        var inverse:Dictionary={}
        for k in RT.bone_slots(): inverse[RT.bone_slots()[k]]=k
        for i in range(target.get_bone_count()):
            var key:=String(target.get_bone_name(i))
            donor.add_bone(("mixamorig_"+String(inverse[key])) if inverse.has(key) else key)
            donor.set_bone_parent(i,target.get_bone_parent(i))
            donor.set_bone_rest(i,target.get_bone_rest(i))
        var motion:=Animation.new()
        motion.length=1.0
        for semantic in RT.bone_slots():
            var i:=target.find_bone(RT.bone_slots()[semantic])
            assert(i>=0)
            var track:=motion.add_track(Animation.TYPE_ROTATION_3D)
            motion.track_set_path(track,NodePath("Donor:mixamorig_"+semantic))
            var q:=donor.get_bone_rest(i).basis.get_rotation_quaternion()
            motion.rotation_track_insert_key(track,0,q)
            motion.rotation_track_insert_key(track,.5,q*Quaternion(Vector3.RIGHT,.15))
            motion.rotation_track_insert_key(track,1,q)
        var scale:=motion.add_track(Animation.TYPE_SCALE_3D)
        motion.track_set_path(scale,NodePath("Donor:mixamorig_Hips"))
        motion.scale_track_insert_key(scale,0.0,Vector3.ONE*4)
        var done:=RT.convert(donor,target,motion,NodePath("Skeleton3D"),true)
        assert(done!=null and done.get_track_count()==RT.bone_slots().size() and done.loop_mode==Animation.LOOP_LINEAR)
        for i in range(done.get_track_count()):
            var which:=target.find_bone(done.track_get_path(i).get_subname(0))
            assert(which>=0 and done.track_get_type(i)==Animation.TYPE_ROTATION_3D)
            var rest:=target.get_bone_rest(which).basis.get_rotation_quaternion()
            assert(absf(rest.dot(done.rotation_track_interpolate(i,0)))>.9999)
            assert(absf((rest*Quaternion(Vector3.RIGHT,.15)).dot(done.rotation_track_interpolate(i,.5)))>.9999)
        donor.free()
        skin.free()
    print("PASS: all four real game rigs accept retargeted synthetic rotations without scale tracks")
    quit()
