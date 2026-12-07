extends RefCounted
## Offline import helper: Mixamo rotations -> Garaj Hikayesi humanoid bind pose.
## Only rotations are transferred. The game owns locomotion and bone lengths.
const SLOTS := {
    "Hips":"pelvis","Spine":"spine_01","Spine1":"spine_02","Spine2":"spine_03","Neck":"neck_01","Head":"head",
    "LeftShoulder":"clavicle_l","LeftArm":"upperarm_l","LeftForeArm":"lowerarm_l","LeftHand":"hand_l",
    "RightShoulder":"clavicle_r","RightArm":"upperarm_r","RightForeArm":"lowerarm_r","RightHand":"hand_r",
    "LeftUpLeg":"thigh_l","LeftLeg":"calf_l","LeftFoot":"foot_l","LeftToeBase":"ball_l",
    "RightUpLeg":"thigh_r","RightLeg":"calf_r","RightFoot":"foot_r","RightToeBase":"ball_r"
}
const DIGITS := ["Thumb","Index","Middle","Ring","Pinky"]
const REQUIRED := ["Hips","Spine","LeftArm","RightArm","LeftUpLeg","RightUpLeg","LeftLeg","RightLeg","LeftFoot","RightFoot"]

static func bone_slots() -> Dictionary:
    var names:=SLOTS.duplicate()
    for side in ["Left","Right"]:
        for digit in DIGITS:
            for segment in range(1,4):
                names[side+"Hand"+digit+str(segment)]="%s_%02d_%s" % [digit.to_lower(),segment,"l" if side=="Left" else "r"]
    return names

static func source_name(name_: String) -> String:
    return name_.get_slice(":",name_.get_slice_count(":")-1).trim_prefix("mixamorig_").trim_prefix("mixamorig")

static func _find_source(rig: Skeleton3D, semantic: String) -> int:
    for i in range(rig.get_bone_count()):
        if source_name(String(rig.get_bone_name(i)))==semantic: return i
    return -1

static func _frame(rig: Skeleton3D, hip: int, head: int, left: int, right: int) -> Basis:
    if mini(mini(hip,head),mini(left,right))<0: return Basis.IDENTITY
    var up := (rig.get_bone_global_rest(head).origin-rig.get_bone_global_rest(hip).origin).normalized()
    var side := (rig.get_bone_global_rest(left).origin-rig.get_bone_global_rest(right).origin).normalized()
    var forward := side.cross(up).normalized()
    if forward.length_squared()<.8: return Basis.IDENTITY
    return Basis(up.cross(forward).normalized(),up,forward)

const AXIS_CHILD := {
    "Hips":"Spine","Spine":"Spine1","Spine1":"Spine2","Spine2":"Neck","Neck":"Head",
    "LeftShoulder":"LeftArm","RightShoulder":"RightArm","LeftArm":"LeftForeArm","RightArm":"RightForeArm",
    "LeftForeArm":"LeftHand","RightForeArm":"RightHand","LeftHand":"LeftHandMiddle1","RightHand":"RightHandMiddle1","LeftUpLeg":"LeftLeg","RightUpLeg":"RightLeg",
    "LeftLeg":"LeftFoot","RightLeg":"RightFoot","LeftFoot":"LeftToeBase","RightFoot":"RightToeBase",
}
static func _rot(t: Transform3D) -> Quaternion:
    return t.basis.orthonormalized().get_rotation_quaternion()

static func convert(source: Skeleton3D, target: Skeleton3D, source_clip: Animation, target_path: NodePath, repeating: bool) -> Animation:
    if source_clip.length<0.10 or source_clip.length>12 or target_path.is_absolute(): return null
    var src_frame := _frame(source,_find_source(source,"Hips"),_find_source(source,"Head"),_find_source(source,"LeftArm"),_find_source(source,"RightArm"))
    var dst_frame := _frame(target,target.find_bone("pelvis"),target.find_bone("head"),target.find_bone("upperarm_l"),target.find_bone("upperarm_r"))
    var align := (dst_frame*src_frame.inverse()).get_rotation_quaternion()
    var output := Animation.new()
    output.length=source_clip.length
    output.loop_mode=Animation.LOOP_LINEAR if repeating else Animation.LOOP_NONE
    var steps := ceili(output.length*30)
    var src_tracks := {}
    for i in range(source_clip.get_track_count()):
        if source_clip.track_get_type(i)!=Animation.TYPE_ROTATION_3D: continue
        var path:=source_clip.track_get_path(i)
        if path.get_subname_count()!=1: continue
        var src_id := _find_source(source,source_name(String(path.get_subname(0))))
        if src_id>=0: src_tracks[src_id]=i
    var slots:=bone_slots()
    var mapped:Dictionary={}
    for semantic in slots:
        var a := _find_source(source,semantic)
        var b := target.find_bone(slots[semantic])
        if a<0 or b<0:
            if semantic in REQUIRED: return null
            continue
        if not src_tracks.has(a) and semantic in REQUIRED: return null
        var src_rest := _rot(source.get_bone_global_rest(a))
        var dst_rest := _rot(target.get_bone_global_rest(b))
        var fix := Quaternion.IDENTITY
        var child:String=AXIS_CHILD.get(semantic,"")
        if not child.is_empty():
            var ca:=_find_source(source,child)
            var cb:=target.find_bone(slots[child])
            if ca>=0 and cb>=0:
                var asrc:Vector3=align*(source.get_bone_global_rest(ca).origin-source.get_bone_global_rest(a).origin)
                var adst:=target.get_bone_global_rest(cb).origin-target.get_bone_global_rest(b).origin
                if asrc.length_squared()>.000001 and adst.length_squared()>.000001:
                    fix=Quaternion(adst.normalized(),asrc.normalized())
        if not src_tracks.has(a) and String(semantic).contains("Hand") and not SLOTS.has(semantic): continue
        var out_id:=output.add_track(Animation.TYPE_ROTATION_3D)
        output.track_set_path(out_id,NodePath(String(target_path)+":"+String(slots[semantic])))
        mapped[b]={"source":a,"offset":((align*src_rest).inverse()*fix*dst_rest).normalized(),"track":out_id,
            "finger":not SLOTS.has(semantic),"axes":(dst_rest.inverse()*align*src_rest).normalized()}
    var src_pose := []
    var dst_pose := []
    src_pose.resize(source.get_bone_count())
    dst_pose.resize(target.get_bone_count())
    for step in range(steps+1):
        var time:=minf(float(step)/30.0,output.length)
        for a in range(source.get_bone_count()):
            var local:=source_clip.rotation_track_interpolate(int(src_tracks[a]),time) if src_tracks.has(a) else _rot(source.get_bone_rest(a))
            var parent:=source.get_bone_parent(a)
            src_pose[a]=(Quaternion(src_pose[parent])*local).normalized() if parent>=0 else local.normalized()
        for b in range(target.get_bone_count()):
            var parent:=target.get_bone_parent(b)
            var parent_q:=Quaternion(dst_pose[parent]) if parent>=0 else Quaternion.IDENTITY
            if mapped.has(b):
                var bind:Dictionary=mapped[b]
                var desired:Quaternion=(align*Quaternion(src_pose[int(bind.source)])*Quaternion(bind.offset)).normalized()
                if bool(bind.finger):
                    var a:=int(bind.source)
                    var local_animated:=source_clip.rotation_track_interpolate(int(src_tracks[a]),time)
                    var diff:=(_rot(source.get_bone_rest(a)).inverse()*local_animated).normalized()
                    var axes:=Quaternion(bind.axes)
                    desired=(parent_q*_rot(target.get_bone_rest(b))*axes*diff*axes.inverse()).normalized()
                dst_pose[b]=desired
                var local:Quaternion=(parent_q.inverse()*desired).normalized()
                output.rotation_track_insert_key(bind.track,time,local)
            else:
                dst_pose[b]=(parent_q*_rot(target.get_bone_rest(b))).normalized()
    return output
