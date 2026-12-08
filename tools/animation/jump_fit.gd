extends RefCounted
## Jump poses use the existing four rigs. The body controller owns all travel.
const FIT = preload("res://tools/animation/gait_fit.gd")
const STYLE := {
    "JumpPrep": [[0.,0.,0.,0.],[.115,.22,0.,-.22]],
    "JumpAir": [[0.,.22,0.,-.22],[.10,.00,.13,.41],[.36,.10,.42,.55],[.50,.07,.29,.28],[.70,.01,.035,.0]],
    "JumpLand": [[0.,.015,0.,.05],[.070,.25,0.,.14],[.215,0.,0.,0.]]
}

static func bake(r: Skeleton3D, idle: Animation, path: NodePath, key: String) -> Animation:
    var stages: Array=STYLE[key]
    var clip:=Animation.new()
    clip.length=stages[-1][0]
    var hips:=r.find_bone("pelvis")
    var hip_height:=r.get_bone_global_rest(hips).origin.y
    var parent_inv:=r.get_bone_global_rest(r.get_bone_parent(hips)).basis.inverse()
    for track in idle.get_track_count():
        clip.add_track(idle.track_get_type(track))
        clip.track_set_path(track,idle.track_get_path(track))
    for stage: Array in stages:
        var time: float=stage[0]
        var dip: float=stage[1]
        var tuck: float=stage[2]
        var arm: float=stage[3]
        for track in idle.get_track_count():
            var bone:=r.find_bone(idle.track_get_path(track).get_subname(0))
            if idle.track_get_type(track)==Animation.TYPE_ROTATION_3D:
                r.set_bone_pose_rotation(bone,idle.rotation_track_interpolate(track,.045))
            elif bone==hips:
                r.set_bone_pose_position(bone,r.get_bone_rest(bone).origin+parent_inv*Vector3(0,-dip*hip_height,-dip*.24*hip_height))
        FIT._rotate(r,r.find_bone("spine_01"),Quaternion(Vector3.RIGHT,dip*1.10+tuck*.23))
        FIT._rotate(r,r.find_bone("neck_01"),Quaternion(Vector3.RIGHT,-dip*.84-tuck*.14))
        for i in range(2):
            var side: String=FIT.SIDES[i]
            var foot:=r.find_bone("foot_"+side)
            var rest:=r.get_bone_global_rest(foot)
            var goal:=rest.origin
            goal.x*=.94
            goal.y+=hip_height*tuck*(.47 if i==0 else .37)
            goal.z+=hip_height*tuck*(.52 if i==0 else .29)
            FIT._leg(r,side,goal,rest.basis.orthonormalized().get_rotation_quaternion(),false)
            FIT._rotate(r,r.find_bone("upperarm_"+side),Quaternion(Vector3.RIGHT,-arm*(1.0 if i==0 else .87)))
            FIT._rotate(r,r.find_bone("lowerarm_"+side),Quaternion(Vector3.RIGHT,-maxf(0.,arm)*.62))
        # Reuse original bind translations, except the hips dip for wind-up and impact.
        for track in clip.get_track_count():
            var bone:=r.find_bone(clip.track_get_path(track).get_subname(0))
            if clip.track_get_type(track)==Animation.TYPE_ROTATION_3D:
                clip.rotation_track_insert_key(track,time,r.get_bone_pose_rotation(bone))
            elif bone==hips:
                clip.position_track_insert_key(track,time,r.get_bone_pose_position(bone))
            clip.track_set_interpolation_type(track,Animation.INTERPOLATION_CUBIC)
    return clip
