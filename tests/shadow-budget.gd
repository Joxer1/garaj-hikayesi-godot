extends SceneTree

func _initialize() -> void:
    _run.call_deferred()

func _run() -> void:
    var scene: Node3D = load("res://studio.tscn").instantiate()
    root.add_child(scene)
    var shade: MeshInstance3D = scene.get("gallery_shade")
    var mat: ShaderMaterial = shade.material_override
    scene.apply_game_settings({"shadowQuality":"medium","lightingPeriod":"day","quality":"medium"})
    var shade_strength: float = mat.get_shader_parameter("strength")
    var lights := scene.find_children("*","Light3D",true,false)
    for lamp: Light3D in lights:
        assert(not lamp.shadow_enabled, "Real-time shadow map enabled: " + str(lamp.name))
    var stable_transform := shade.transform
    var stable_fill: float = scene.get("fill").light_energy
    scene.apply_game_settings({"shadowQuality":"medium","lightingPeriod":"night","quality":"medium"})
    assert(shade.visible)
    assert(shade.transform == stable_transform)
    assert(is_equal_approx(mat.get_shader_parameter("strength"),shade_strength))
    assert(is_equal_approx(scene.get("fill").light_energy,stable_fill))
    scene.apply_game_settings({"shadowQuality":"low","lightingPeriod":"night","quality":"low"})
    assert(not shade.visible)
    assert(not scene.get("hdr").ssao_enabled)
    print("PASS ",lights.size()," lights without shadow maps; fixed day/evening mask/fill; low budget switch")
    quit()
