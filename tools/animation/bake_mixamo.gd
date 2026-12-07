extends SceneTree
const RT=preload("res://tools/animation/mixamo_retarget.gd")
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
        for d in donors:
            var clip:=RT.convert(d[1],rig,d[2],ap.get_node(ap.root_node).get_path_to(rig),true)
            if clip==null: push_error("Mapping incomplete: "+label+" "+d[0]);quit(1);return
            library.add_animation(d[0],clip)
            print(label," ",d[0]," tracks=",clip.get_track_count()," duration=",clip.length)
        if ResourceSaver.save(library,"res://native_motion/"+label+".res",ResourceSaver.FLAG_COMPRESS)!=OK:
            quit(1);return
        n.free()
    quit()
