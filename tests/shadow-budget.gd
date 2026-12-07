extends SceneTree

func _initialize() -> void:
    _run.call_deferred()

func _run() -> void:
    var scene: Node3D = load("res://studio.tscn").instantiate()
    root.add_child(scene)
    var sun: DirectionalLight3D = scene.get("sun")
    var fill: OmniLight3D = scene.get("fill")
    var probe: ReflectionProbe = scene.get("mirror")
    var sky: Environment = scene.get("hdr")
    var floor_material: ORMMaterial3D = scene.get("gallery_tile")
    scene.apply_game_settings({"shadowQuality":"medium","lightingPeriod":"day","quality":"medium","reflectionQuality":"local"})
    for lamp: Light3D in scene.find_children("*","Light3D",true,false):
        assert(lamp.shadow_enabled == (lamp==sun))
    assert(probe.visible and probe.box_projection and not probe.enable_shadows)
    assert(probe.update_mode == ReflectionProbe.UPDATE_ONCE)
    assert(probe.cull_mask == 1)
    assert(sky.ambient_light_energy < .5 and sky.tonemap_exposure < 1.0)
    var furniture: Array = scene.get("furniture_casters")
    assert(furniture.size() > 10 and furniture.size() < 35)
    for mesh: MeshInstance3D in furniture:
        assert(mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
    var sunny_direction := sun.transform.basis.z.normalized()
    var sky_material: ShaderMaterial = scene.get("gallery_sky")
    assert(sky_material.get_shader_parameter("panorama").resource_path == "res://assets/GalleryKloppenheim06.hdr")
    var expected_uv := Vector2(fposmod(atan2(sunny_direction.x,-sunny_direction.z),TAU)/TAU,acos(sunny_direction.y)/PI)
    assert(sky_material.get_shader_parameter("sun_uv").is_equal_approx(expected_uv))
    assert(sky.sky.radiance_size == Sky.RADIANCE_SIZE_128)
    scene.apply_game_settings({"shadowQuality":"low"})
    assert(sky.sky.radiance_size == Sky.RADIANCE_SIZE_64)
    assert(scene.get("avatar_resources").size() <= 1)
    assert(scene.get("loaded_car_models").is_empty())
    scene.ensure_car_visual("city")
    assert(scene.get("loaded_car_models").size() == 1)
    var car := scene.get("car_bodies").city as Node3D
    assert(not car.find_children("*","MeshInstance3D",true,false).is_empty())
    for piece: MeshInstance3D in car.find_children("*","MeshInstance3D",true,false):
        assert(piece.layers == 2 and piece.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
    scene.apply_game_settings({"shadowQuality":"high","lightingPeriod":"night","quality":"high","shadowDistance":30,
        "reflectionQuality":"sky","dynamicShadows":true,"floorGloss":100,"sunStrength":69})
    assert(sun.shadow_enabled and sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS)
    assert(is_equal_approx(sun.directional_shadow_max_distance,30))
    assert(not probe.visible and sky.reflected_light_source == Environment.REFLECTION_SOURCE_SKY)
    assert(floor_material.roughness < .45)
    for piece: MeshInstance3D in car.find_children("*","MeshInstance3D",true,false):
        assert(piece.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
    scene.apply_game_settings({"shadowQuality":"off","lightingPeriod":"night","quality":"low","reflectionQuality":"off","sunStrength":0})
    assert(not sun.shadow_enabled and not sun.visible)
    assert(not probe.visible and sky.reflected_light_source == Environment.REFLECTION_SOURCE_DISABLED)
    for mesh: MeshInstance3D in furniture:
        assert(mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
    assert(not sun.transform.basis.z.normalized().is_equal_approx(sunny_direction))
    assert(fill.visible and fill.light_energy > .7 and fill.light_energy < 1.0)
    print("PASS bounded real sun shadows, independently adjustable reflections, optional vehicle casting and consistent evening fill")
    quit()
