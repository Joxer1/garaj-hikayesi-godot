extends SkeletonModifier3D
## Bends real joints after the shared locomotion animation. Zero ratio is a no-op.
var ratio := 0.0
var bones: Dictionary = {}

func _process_modification() -> void:
    if ratio <= .002: return
    var rig := get_skeleton()
    if rig == null: return
    if bones.is_empty():
        for name_: String in ["pelvis","spine_02","spine_03","thigh_l","thigh_r","calf_l","calf_r","foot_l","foot_r"]:
            bones[name_] = rig.find_bone(name_)
    var hips: int = bones["pelvis"]
    if hips >= 0:
        var parent := rig.get_bone_parent(hips)
        var down := Vector3.DOWN * (.30 * ratio)
        if parent >= 0:
            down = rig.get_bone_global_pose(parent).basis.inverse() * down
        rig.set_bone_pose_position(hips,rig.get_bone_pose_position(hips)+down)
    twist(rig,"spine_02",-.18)
    twist(rig,"spine_03",-.12)
    for side: String in ["l","r"]:
        twist(rig,"thigh_"+side,-.53)
        twist(rig,"calf_"+side,.78)
        twist(rig,"foot_"+side,-.24)

func twist(rig: Skeleton3D, name_: String, radians: float) -> void:
    var idx: int = bones[name_]
    if idx < 0:return
    var axis := rig.get_bone_global_rest(idx).basis.inverse()*Vector3.RIGHT
    if axis.length_squared() > .0001:
        rig.set_bone_pose_rotation(idx,rig.get_bone_pose_rotation(idx)*Quaternion(axis.normalized(),radians*ratio))
