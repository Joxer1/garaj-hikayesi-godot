extends RefCounted
## Fit in-place clips to each avatar's shoes and build a length-preserving crouch.
const SIDES := ["l","r"]

static func _resolve(r: Skeleton3D, name_: String) -> int:
    return r.find_bone(name_)

static func _track(clip: Animation, path: NodePath, bone: String, type: int) -> int:
    var t := clip.add_track(type)
    clip.track_set_path(t,NodePath(String(path)+":"+bone))
    return t

# The rear sole and the ball of the foot are both considered: during toe-off,
# an ankle bone alone substantially overestimates how high the shoe is.
static func sole(r: Skeleton3D, side: String) -> Vector3:
    var foot := _resolve(r,"foot_"+side)
    var toe := _resolve(r,"ball_"+side)
    var rest := r.get_bone_global_rest(foot)
    var rest_toe := r.get_bone_global_rest(toe).origin
    var rear := Vector3(rest.origin.x,rest_toe.y,rest.origin.z-.035*r.get_bone_global_rest(_resolve(r,"pelvis")).origin.y/.8)
    var heel := r.get_bone_global_pose(foot)*(rest.affine_inverse()*rear)
    var ball := r.get_bone_global_pose(toe).origin
    return heel if heel.y<ball.y else ball

static func _rotate(r: Skeleton3D, bone: int, turn: Quaternion) -> void:
    var parent := r.get_bone_parent(bone)
    var parent_q := r.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
    var old := r.get_bone_pose_rotation(bone)
    r.set_bone_pose_rotation(bone,(parent_q.inverse()*turn*parent_q*old).normalized())

static func _leg(r: Skeleton3D, side: String, goal: Vector3, foot_rotation: Quaternion, animated_pole: bool = false) -> void:
    var upper := _resolve(r,"thigh_"+side)
    var knee := _resolve(r,"calf_"+side)
    var foot := _resolve(r,"foot_"+side)
    var a := r.get_bone_global_pose(upper).origin
    var b := r.get_bone_global_pose(knee).origin
    var c := r.get_bone_global_pose(foot).origin
    var l := a.distance_to(b)
    var m := b.distance_to(c)
    var dir := (goal-a).normalized()
    if dir.is_zero_approx(): return
    var d := clampf(a.distance_to(goal),absf(l-m)+.005,l+m-.004)
    var pole := Vector3(.10 if side=="l" else -.10,0,1)
    if animated_pole:
        var natural := b-a
        var bend := natural-dir*natural.dot(dir)
        if bend.length_squared()>.0005: pole=bend.normalized()
    pole = (pole-dir*pole.dot(dir)).normalized()
    var x := (l*l-m*m+d*d)/(2*d)
    var joint := a+dir*x+pole*sqrt(maxf(0,l*l-x*x))
    _rotate(r,upper,Quaternion((b-a).normalized(),(joint-a).normalized()))
    var new_knee := r.get_bone_global_pose(knee).origin
    var new_foot := r.get_bone_global_pose(foot).origin
    _rotate(r,knee,Quaternion((new_foot-new_knee).normalized(),(a+dir*d-new_knee).normalized()))
    var parent := r.get_bone_global_pose(knee).basis.orthonormalized().get_rotation_quaternion()
    var local := parent.inverse()*foot_rotation
    r.set_bone_pose_rotation(foot,local.normalized())

static func bake(r: Skeleton3D, source: Animation, idle: Animation, path: NodePath, crouch: bool, moving: bool, running: bool) -> Animation:
    var out := Animation.new()
    out.length=source.length
    out.loop_mode=Animation.LOOP_LINEAR
    var count := ceili(source.length*30.0)
    var mapping: Array[Vector3i]=[]
    var hips := _resolve(r,"pelvis")
    var hips_track := _track(out,path,"pelvis",Animation.TYPE_POSITION_3D)
    var base := r.get_bone_rest(hips).origin
    var height := r.get_bone_global_rest(hips).origin.y
    var previous: Array[Vector3]=[]
    var previous_ankle: Array[float]=[]
    var samples: Array[float]=[]
    var last_time := 0.0
    var contact: Array[float]=[-1.0,-1.0]
    for i in range(source.get_track_count()):
        var name_ := String(source.track_get_path(i).get_subname(0))
        mapping.append(Vector3i(_resolve(r,name_),i,_track(out,path,name_,Animation.TYPE_ROTATION_3D)))
    for frame in range(count+1):
        var t := source.length*frame/count
        for map in mapping:
            var q := source.rotation_track_interpolate(map.y,t)
            var name_ := String(r.get_bone_name(map.x))
            if crouch and not name_.begins_with("thigh") and not name_.begins_with("calf"):
                var idle_track := idle.find_track(source.track_get_path(map.y),Animation.TYPE_ROTATION_3D)
                if idle_track>=0: q=q.slerp(idle.rotation_track_interpolate(idle_track,t/source.length*idle.length),.80)
            r.set_bone_pose_rotation(map.x,q)
        r.set_bone_pose_position(hips,base)
        if crouch:
            var goals: Array[Vector3]=[]
            var rotations: Array[Quaternion]=[]
            for side in SIDES:
                var foot := _resolve(r,"foot_"+side)
                var rest := r.get_bone_global_rest(foot)
                var pose := r.get_bone_global_pose(foot)
                var floor_ := sole(r,side).y
                goals.append(Vector3(rest.origin.x*.94,pose.origin.y-floor_+maxf(0.0,floor_-.037)*.37,
                    rest.origin.z+(pose.origin.z-rest.origin.z)*(.54 if moving else .14)))
                rotations.append(pose.basis.orthonormalized().get_rotation_quaternion().slerp(rest.basis.orthonormalized().get_rotation_quaternion(),.70))
            var lower := r.get_bone_global_pose(r.get_bone_parent(hips)).basis.inverse()*Vector3(0,-height*.38,-height*.14)
            r.set_bone_pose_position(hips,base+lower)
            _rotate(r,_resolve(r,"spine_01"),Quaternion(Vector3.RIGHT,.28))
            _rotate(r,_resolve(r,"spine_02"),Quaternion(Vector3.RIGHT,.16))
            _rotate(r,_resolve(r,"neck_01"),Quaternion(Vector3.RIGHT,-.25))
            for i in range(2): _leg(r,SIDES[i],goals[i],rotations[i])
        var sf := minf(sole(r,"l").y,sole(r,"r").y)
        var ref := minf(r.get_bone_global_rest(_resolve(r,"ball_l")).origin.y,r.get_bone_global_rest(_resolve(r,"ball_r")).origin.y)
        var jump := clampf((sf-ref)*.32,0,.037) if running else 0.0
        var drop := clampf(ref+jump-sf,-.16,.095)
        var final := r.get_bone_pose_position(hips)+r.get_bone_global_pose(r.get_bone_parent(hips)).basis.inverse()*Vector3.UP*drop
        r.set_bone_pose_position(hips,final)
        if moving:
            for side in SIDES:
                var foot := _resolve(r,"foot_"+side)
                var pose := r.get_bone_global_pose(foot)
                var diff := sole(r,side).y-ref
                # Avoid forcing the swing foot down; affect only contact frames.
                var flatten := 1.0-smoothstep(.018,.070,diff)
                if diff<-.003 or (diff>.004 and flatten>.1):
                    var goal := pose.origin+Vector3.UP*clampf(-diff*flatten,-.030,.048)
                    _leg(r,side,goal,pose.basis.orthonormalized().get_rotation_quaternion(),not crouch)

        var feet: Array[Vector3]=[sole(r,"l"),sole(r,"r")]
        var ankles: Array[float]=[r.get_bone_global_pose(_resolve(r,"foot_l")).origin.z,r.get_bone_global_pose(_resolve(r,"foot_r")).origin.z]
        if not previous.is_empty() and moving:
            for i in range(2):
                if maxf(feet[i].y,previous[i].y)<ref+.038:
                    var backward := (previous_ankle[i]-ankles[i])/(t-last_time)
                    if backward>.20 and backward<8.0: samples.append(backward)
        if moving and not previous.is_empty():
            for i in range(2):
                if contact[i]<0.0 and feet[i].y<=ref+.030 and previous[i].y>ref+.030:
                    contact[i]=t
        previous=feet
        previous_ankle=ankles
        last_time=t
        # Make the last key equal to the first so loop boundaries never snap.
        out.position_track_insert_key(hips_track,t,out.track_get_key_value(hips_track,0) if frame==count else final)
        for map in mapping:
            out.rotation_track_insert_key(map.z,t,out.track_get_key_value(map.z,0) if frame==count else r.get_bone_pose_rotation(map.x))
    samples.sort()
    var default_speed := 1.20 if crouch else (3.0 if running else 1.8)
    out.set_meta("gait_speed",samples[int(samples.size()*.65)] if samples.size()>5 else default_speed)
    if moving: out.set_meta("gait_contacts",PackedFloat32Array(contact))
    return out
