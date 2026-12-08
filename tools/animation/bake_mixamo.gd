extends SceneTree
const RT=preload("res://tools/animation/mixamo_retarget.gd")
const FIT=preload("res://tools/animation/gait_fit.gd")
const JUMP=preload("res://tools/animation/jump_fit.gd")
func _initialize(): bake.call_deferred()
func bake():
    var donors=[]
    for label in ["Idle","Walk","Run"]:
        var p:PackedScene=load("res://private_mixamo/"+label+".fbx")
        if not p: push_error("Missing Mixamo file: "+label);quit(1);return
        var n:Node=p.instantiate()
        root.add_child(n)
        var sk:Skeleton3D=n.find_children("*","Skeleton3D",true,false)[0]
        var ap:AnimationPlayer=n.find_children("*","AnimationPlayer",true,false)[0]
        donors.append([label,sk,ap.get_animation(ap.get_animation_list()[0])])
    for label in ["Deniz","Emir","Selin","Aras"]:
        var n:Node=load("res://assets/"+label+".glb").instantiate()
        root.add_child(n)
        var rig:Skeleton3D=n.find_children("*","Skeleton3D",true,false)[0]
        var ap:AnimationPlayer=n.find_children("*","AnimationPlayer",true,false)[0]
        var library:=AnimationLibrary.new()
        var raw := {}
        var path := ap.get_node(ap.root_node).get_path_to(rig)
        for d in donors:
            var clip:=RT.convert(d[1],rig,d[2],path,true)
            if clip==null: push_error("Mapping incomplete: "+label+" "+d[0]);quit(1);return
            raw[d[0]]=clip
        for motion in ["Idle","Walk","Run","CrouchIdle","CrouchWalk"]:
            var crouch: bool=motion.begins_with("Crouch")
            var moving: bool=motion.ends_with("Walk") or motion=="Run"
            var clip := FIT.bake(rig,raw[motion.trim_prefix("Crouch")],raw.Idle,path,crouch,moving,motion=="Run")
            library.add_animation(motion,clip)
            print(label," ",motion," ",clip.get_meta("gait_speed"))
        for stage in JUMP.STYLE:
            library.add_animation(stage,JUMP.bake(rig,library.get_animation(&"Idle"),path,stage))
        if ResourceSaver.save(library,"res://native_motion/"+label+".res",ResourceSaver.FLAG_COMPRESS)!=OK:
            quit(1);return
        n.free()
    quit()
