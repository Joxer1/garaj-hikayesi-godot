extends Node3D

const ASSET = "res://assets/"
var view: Camera3D
var sun: DirectionalLight3D
var fill: OmniLight3D
var mirror: ReflectionProbe
var gallery_tile: ORMMaterial3D
var hdr: Environment
var compact: Label
var angle := 0
var warm := true
var shine := true
var measure := 0.0
var yaw := 0.0
var pitch := 0.0
var drag_id := -1
var angle_button: Button
var light_button: Button
var reflect_button: Button
var quality_button: Button
var high_quality := true
var relight: OmniLight3D
var player: CharacterBody3D
var is_mobile := false
var touch_origin := Vector2.ZERO
var move_touch := -1
var touch_move := Vector2.ZERO
var touch_hint: Label
var lights: Array[SpotLight3D] = []

const AVATAR_NAMES = ["Deniz", "Emir", "Selin", "Aras"]
const AVATAR_HEIGHTS = [1.67, 1.78, 1.64, 1.76]
const AVATAR_COPY = ["Çizgili bluz · Koyu etek", "Koyu takım · Gömlek ve kravat", "Spor üst · Koyu pantolon", "Bordo gömlek · Kot"]
const AVATAR_SCENES = [
    preload("res://assets/Deniz.glb"), preload("res://assets/Emir.glb"),
    preload("res://assets/Selin.glb"), preload("res://assets/Aras.glb")
]
var avatar_pool: Array[Node3D] = []
var avatar_animators: Array[AnimationPlayer] = []
const PLAYER_PREFS = "user://avatar.cfg"
var selected_avatar := 0
var choosing := false
var third_person := false
var character_ui: Control
var play_controls: Control
var char_info: Label
var char_name: Label
var char_buttons: Array[Button] = []
var preview_pivot: Node3D
var preview_view: Camera3D
var preview_light: OmniLight3D
var active_skin: Node3D
var active_anim: AnimationPlayer
var active_clip := StringName()
var preview_drag := -1

func _ready() -> void:
    Engine.max_fps = 0 # The browser refresh cadence remains in charge on Web.
    build_lighting()
    build_room()
    setup_walkway()
    setup_camera()
    is_mobile = get_viewport().get_visible_rect().size.aspect() < 0.95
    if OS.has_feature("web"):
        is_mobile = bool(JavaScriptBridge.eval("matchMedia('(pointer: coarse)').matches"))
    setup_interface()
    apply_quality(not is_mobile)
    if not "--capture" in OS.get_cmdline_user_args():
        start_character_picker()
    if "--capture" in OS.get_cmdline_user_args():
        await get_tree().create_timer(1.7).timeout
        var img := get_viewport().get_texture().get_image()
        if img and not img.is_empty():
            img.save_png("user://garaj-lab.png")
        get_tree().quit()

func simple(tint: Color, rough: float = 0.78, metal: float = 0.0) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = tint
    m.roughness = rough
    m.metallic = metal
    return m

func orm(stem: String, tile: Vector3, depth: float, spectrum: Color = Color.WHITE, metallic: float = 0.0, color_asset: String = "") -> ORMMaterial3D:
    var m := ORMMaterial3D.new()
    m.albedo_color = spectrum
    m.albedo_texture = load(ASSET + (stem + "Color" if color_asset.is_empty() else color_asset) + ".jpg")
    m.orm_texture = load(ASSET + stem + "ORM.png")
    m.normal_enabled = true
    m.normal_texture = load(ASSET + stem + "Normal.jpg")
    m.normal_scale = depth
    m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
    m.uv1_scale = tile
    # Adjust metallic behavior via the ORM asset; use specular on concrete initially.
    m.metallic_specular = 0.64 if metallic > 0.0 else 0.42
    return m

func box(title: String, pos: Vector3, dim: Vector3, mat: Material, caster: bool = true) -> MeshInstance3D:
    var o := MeshInstance3D.new()
    var mesh := BoxMesh.new()
    mesh.size = dim
    o.mesh = mesh
    o.material_override = mat
    o.name = title
    o.position = pos
    if not caster:
        o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(o)
    return o

func finish_panel(name_: String, pos: Vector3, dim: Vector3, mat: Material) -> void:
    var object := box(name_,pos,dim,mat)
    var arrays := object.mesh.surface_get_arrays(0)
    var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
    var uvs := PackedVector2Array()
    uvs.resize(points.size())
    for i in range(points.size()):
        var v := points[i] + pos
        var n := normals[i]
        if absf(n.z) > .9:
            uvs[i] = Vector2(v.x * signf(n.z), -v.y)/2.1
        elif absf(n.x) > .9:
            uvs[i] = Vector2(-v.z * signf(n.x), -v.y)/2.1
        else:
            uvs[i] = Vector2(v.x, v.z * signf(n.y))/1.8
    arrays[Mesh.ARRAY_TEX_UV] = uvs
    var panel := ArrayMesh.new()
    panel.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    object.mesh = panel

func build_lighting() -> void:
    var world := WorldEnvironment.new()
    hdr = Environment.new()
    hdr.background_mode = Environment.BG_SKY
    var panorama := PanoramaSkyMaterial.new()
    panorama.panorama = preload("res://assets/sunset.hdr")
    panorama.energy_multiplier = 0.83
    var sky := Sky.new()
    sky.sky_material = panorama
    sky.radiance_size = Sky.RADIANCE_SIZE_128
    hdr.sky = sky
    hdr.sky_rotation = Vector3(0, deg_to_rad(24), 0)
    hdr.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    hdr.ambient_light_color = Color("#eac6a8")
    hdr.ambient_light_energy = 0.44
    hdr.adjustment_enabled = true
    hdr.adjustment_contrast = 1.07
    hdr.adjustment_saturation = 0.93
    hdr.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
    hdr.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    hdr.tonemap_exposure = 1.0
    hdr.glow_intensity = 0.39
    hdr.glow_strength = 0.75
    hdr.glow_bloom = 0.034
    hdr.glow_hdr_threshold = 1.18
    hdr.ssao_radius = 1.1
    hdr.ssao_intensity = 1.38
    hdr.ssao_power = 1.45
    world.environment = hdr
    add_child(world)

    sun = DirectionalLight3D.new()
    sun.name = "Akşam güneşi"
    sun.rotation_degrees = Vector3(-23, -66, 0)
    sun.light_color = Color("#ffca93")
    sun.light_energy = 1.60
    sun.shadow_enabled = true
    # One map avoids cascade seams crossing the thin window frames while walking.
    sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
    sun.directional_shadow_max_distance = 22.0
    sun.directional_shadow_fade_start = 0.72
    sun.light_angular_distance = 0.0
    sun.shadow_bias = 0.035
    sun.shadow_normal_bias = 0.72
    add_child(sun)

    fill = OmniLight3D.new()
    fill.name = "Galeri armatür ışığı"
    fill.position = Vector3(0.3, 2.6, -0.9)
    fill.light_color = Color("#ffbc78")
    fill.light_energy = 1.95
    fill.omni_range = 9.0
    fill.omni_attenuation = 1.3
    add_child(fill)
    relight = OmniLight3D.new()
    relight.name = "Banko üzerinde yumuşak dolgu"
    relight.position = Vector3(1.8,2.55,-3.30)
    relight.light_color = Color("#f3c298")
    relight.light_energy = 0.66
    relight.omni_range = 4.6
    add_child(relight)
    # Local warm pools under the fixtures; only the sun renders shadow maps.
    for pos: Vector3 in [Vector3(-2.65,3.30,.15), Vector3(2.50,3.30,-3.3), Vector3(2.50,3.30,3.15)]:
        var lamp := SpotLight3D.new()
        lamp.light_color = Color("#ffe0ba")
        lamp.light_energy = 1.05
        lamp.spot_range = 5.5
        lamp.spot_angle = 51.0
        lamp.spot_attenuation = 0.82
        lamp.position = pos
        lamp.rotation_degrees.x = -83.0
        add_child(lamp)
        lights.append(lamp)

    mirror = ReflectionProbe.new()
    mirror.name = "Bir kez hesaplanan içeriden yansıma"
    mirror.position = Vector3(0.0, 1.05, 0.0)
    mirror.size = Vector3(12.5, 4.4, 11.8)
    mirror.box_projection = true
    mirror.interior = true
    mirror.intensity = 0.88
    mirror.enable_shadows = false
    mirror.cull_mask = 1 # Static geometry only; the selected avatar is on layer 2.
    mirror.update_mode = ReflectionProbe.UPDATE_ONCE
    add_child(mirror)

func build_room() -> void:
    gallery_tile = orm("ShowroomTile",Vector3(4.05,3.77,1.0),.46,Color("#f1f2f2"))
    gallery_tile.metallic = 0.0
    gallery_tile.metallic_specular = .59
    var dark := simple(Color("#302c24"),0.42,0.65)
    dark.albedo_texture = preload("res://assets/IronColor.jpg")
    dark.albedo_color = Color("#f8eee5")
    var wood := orm("Wood",Vector3(1.46,1.15,1.0),0.46)
    var ceiling := orm("Wood",Vector3(1.05,1.85,1),.48,Color("#94a2ad"))
    var wall := orm("GalleryPlaster",Vector3.ONE,.44,Color("#d4d2ca"))
    var worn := orm("GalleryPlaster",Vector3.ONE,.49,Color("#788486"))
    var steel := orm("DrainIron",Vector3(.95,.95,1),.45,Color("#757f83"),.53)
    steel.metallic = .55
    var plaster := simple(Color("#625341"))
    var glass := ShaderMaterial.new()
    glass.shader = preload("res://quality_glass.gdshader")
    build_tile_and_drain()
    var paving := orm("Paving",Vector3(7.2,5.4,1),0.66,Color("#b5a797"))
    box("Dış taş zemin",Vector3(-1,-0.17,-12.6),Vector3(31.0,0.20,14.9),paving,false)
    box("Sol taş geçit",Vector3(-7.47,-0.16,-1.80),Vector3(2.52,0.19,12.50),paving,false)
    for i in range(6):
        box("Beton dış bordür",Vector3(-7.92,0.012,-5.45+i*1.55),Vector3(0.17,0.18,1.52),plaster)
    finish_panel("Tavan kaplaması",Vector3(0,3.84,0),Vector3(12.4,0.16,11.5),ceiling)
    for i in range(5):
        var bz := -5.05+i*2.50
        finish_panel("Çelik kiriş gövdesi",Vector3(0,3.644,bz),Vector3(12.25,.16,.105),steel)
        box("Çelik başlık üst",Vector3(0,3.737,bz),Vector3(12.25,.029,.22),steel)
        box("Çelik başlık alt",Vector3(0,3.550,bz),Vector3(12.25,.031,.22),steel)
    for i in range(12):
        box("Tavan birleşimi",Vector3(-5.57+i*1.01,3.742,0),Vector3(.021,.014,11.32),dark,false)
    for z: float in [-3.3, .15, 3.15]:
        for x: float in [-2.65, 2.50]:
            box("Armatür çelik askısı",Vector3(x,3.529,z),Vector3(1.38,.085,.13),steel,false)
            prop("res://assets/CeilingFixture.glb",Vector3(x,3.437,z),.053,0.0,"_d")

    # Backwall right of opening, and side wall. Split lower wear is masked in the texture.
    finish_panel("Arka açık sıva",Vector3(1.62,2.40,-5.55),Vector3(8.84,2.97,0.24),wall)
    finish_panel("Arka gri alt duvar",Vector3(1.62,0.425,-5.55),Vector3(8.84,0.85,0.24),worn)
    finish_panel("Sağ açık sıva",Vector3(6.03,2.40,0),Vector3(0.24,2.97,11.25),wall)
    finish_panel("Sağ gri alt duvar",Vector3(6.03,0.425,0),Vector3(0.24,0.85,11.25),worn)
    box("Mat metal geçiş profili",Vector3(1.62,.854,-5.408),Vector3(8.84,.027,.022),steel,false)
    box("Mat metal yan geçiş profili",Vector3(5.895,.854,0),Vector3(.022,.027,11.25),steel,false)
    finish_panel("Giriş arkası sıva",Vector3(0,1.90,5.62),Vector3(12.2,3.80,0.22),wall)
    box("Beton süpürgelik",Vector3(1.62,0.065,-5.387),Vector3(8.84,0.13,0.070),plaster)
    box("Beton süpürgelik",Vector3(5.871,0.065,0),Vector3(0.072,0.13,11.25),plaster)

    # Long, sightline-clear side glazing: mullions cast real sunlight shadows, panes don't.
    box("Pencere kaide",Vector3(-6.02,0.21,0),Vector3(0.22,0.42,11.22),plaster)
    box("Üst taşıyıcı",Vector3(-6.02,3.65,0),Vector3(0.26,0.34,11.24),dark)
    var window_profiles := SurfaceTool.new()
    window_profiles.begin(Mesh.PRIMITIVE_TRIANGLES)
    var gaskets := SurfaceTool.new()
    gaskets.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in range(11):
        var z := -5.59+i*1.12
        add_iron(window_profiles,Vector3(-6.01,1.95,z),Vector3(.145,3.19,.066))
        add_iron(window_profiles,Vector3(-5.936,1.95,z),Vector3(.028,3.19,.086))
        add_iron(gaskets,Vector3(-5.97,1.95,z),Vector3(.024,3.17,.104))
    for y: float in [.47,1.47,2.36,3.48]:
        add_iron(window_profiles,Vector3(-6.0,y,0),Vector3(.134,.045,11.18))
        add_iron(window_profiles,Vector3(-5.937,y,0),Vector3(.030,.063,11.18))
        add_iron(gaskets,Vector3(-5.971,y,0),Vector3(.014,.073,11.17))
    var frame := MeshInstance3D.new()
    frame.name = "Hafif çelik cam profilleri"
    frame.mesh = window_profiles.commit()
    frame.material_override = steel
    add_child(frame)
    var seal := MeshInstance3D.new()
    seal.mesh = gaskets.commit()
    seal.material_override = simple(Color("#252626"),.93)
    seal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(seal)
    glass_pane(Vector3(-6.025,1.95,0),Vector2(11.14,3.00),PI/2,glass)
    for x: float in [-5.92,-2.85]:
        box("Kapı çelik kılavuz",Vector3(x,1.89,-5.50),Vector3(0.17,3.75,0.23),dark)
    box("Kepenk kutusu",Vector3(-4.37,3.57,-5.52),Vector3(3.18,0.47,0.23),ceiling)
    for y: float in [2.63,3.21]:
        box("Kapı üst cam kayıt",Vector3(-4.37,y,-5.52),Vector3(3.16,0.09,0.18),dark)
    for x: float in [-5.21,-4.38,-3.57]:
        box("Kapı cam dikme",Vector3(x,2.922,-5.52),Vector3(0.068,0.54,0.13),dark)
    glass_pane(Vector3(-4.37,2.922,-5.535),Vector2(3.05,.52),0.0,glass)
    box("Giriş eşik",Vector3(-4.37,0.008,-5.50),Vector3(3.05,0.018,0.30),dark,false)
    # Furnishings use scanned PBR materials; the textile is one surface.
    var rug := simple(Color.WHITE,0.96)
    rug.albedo_texture = preload("res://assets/ShowroomRug.jpg")
    rug.normal_texture = preload("res://assets/ShowroomRugNormal.jpg")
    rug.normal_enabled = true
    rug.normal_scale = .42
    rug.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
    var carpet := MeshInstance3D.new()
    var carpet_mesh := PlaneMesh.new()
    carpet_mesh.size = Vector2(3.45,2.55)
    carpet.mesh = carpet_mesh
    carpet.position = Vector3(3.4,.024,-3.80)
    carpet.material_override = rug
    carpet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(carpet)

    prop("res://assets/WorkDesk.glb",Vector3(.77,.004,-4.08),.91,0.0)
    prop("res://assets/RetroScreen.glb",Vector3(1.36,.916,-4.30),.40,-8.0)
    prop("res://assets/FileCabinet.glb",Vector3(2.64,.006,-5.08),1.74,0.0)
    var ivory := simple(Color("#b8a788"),0.53)
    # Ready-made photogrammetry/PBR pieces, kept at real-world scale.
    prop("res://assets/Lounge.glb",Vector3(0.48,0.01,-3.10),0.86,147.0)
    prop("res://assets/Lounge.glb",Vector3(3.48,0.025,-4.33),0.85,-20.0)
    var planter := MeshInstance3D.new()
    var pot := CylinderMesh.new()
    pot.top_radius = 0.205
    pot.bottom_radius = 0.152
    pot.height = 0.36
    pot.radial_segments = 28
    planter.mesh = pot
    planter.material_override = simple(Color("#694637"),0.72)
    planter.position = Vector3(4.78,.18,-4.73)
    add_child(planter)
    prop("res://assets/Calathea.glb",Vector3(4.78,.34,-4.73),.93,33.0,"_b")
    prop("res://assets/ToolChest.glb",Vector3(-1.75,0.01,-4.98),0.78,8.0)
    prop("res://assets/WallClock.glb",Vector3(4.20,2.24,-5.36),0.44,0.0)
    var ledger := simple(Color("#524039"),0.82)
    for i in range(3):
        box("Tezgahta katalog",Vector3(0.34 + i*.05,0.925 + i*.016,-4.05),Vector3(.26,.015,.21),ledger if i%2==0 else ivory,false)
    put_print(Vector3(-1.70,1.98,-5.399),preload("res://assets/TechnicalPrint1.jpg"),dark)
    put_print(Vector3(4.96,1.95,-5.399),preload("res://assets/TechnicalPrint2.jpg"),dark)
    floor_contact(Vector3(0.81,.003,-4.05), Vector2(3.5,1.45), .43)
    floor_contact(Vector3(.48,.005,-3.10), Vector2(1.22,1.13), .38)
    floor_contact(Vector3(-1.75,.004,-4.98), Vector2(1.45,.83), .50)
    floor_contact(Vector3(3.48,.033,-4.31), Vector2(1.12,1.01), .38)
    floor_contact(Vector3(4.78,.005,-4.73), Vector2(.72,.70), .45)
    prop("res://assets/SideTable.glb",Vector3(3.69,0.03,-3.26),0.49,26.0)
    floor_contact(Vector3(3.69,.034,-3.26),Vector2(1.27,1.27),.32)

# Build the cutout into the floor itself, so the channel reads as recessed
# rather than an orange decal fighting the tile for depth.
func add_tile_rect(slab: SurfaceTool, x0: float, z0: float, x1: float, z1: float) -> void:
    var corners: Array[Vector2] = [Vector2(x0,z0),Vector2(x1,z0),Vector2(x0,z1),Vector2(x1,z1)]
    for i: int in [0,1,2,2,1,3]:
        var pt := corners[i]
        slab.set_normal(Vector3.UP)
        slab.set_uv(Vector2((pt.x+6.05)/12.10,(pt.y+5.625)/11.25))
        slab.add_vertex(Vector3(pt.x,0.0,pt.y))

func add_iron(grate: SurfaceTool, pos: Vector3, size: Vector3) -> void:
    var segment := BoxMesh.new()
    segment.size = size
    grate.append_from(segment,0,Transform3D(Basis.IDENTITY,pos))

func build_tile_and_drain() -> void:
    const X0 = -3.785
    const X1 = 2.085
    const Z0 = 3.798
    const Z1 = 4.042
    var slab := SurfaceTool.new()
    slab.begin(Mesh.PRIMITIVE_TRIANGLES)
    add_tile_rect(slab,-6.05,-5.625,6.05,Z0)
    add_tile_rect(slab,-6.05,Z1,6.05,5.625)
    add_tile_rect(slab,-6.05,Z0,X0,Z1)
    add_tile_rect(slab,X1,Z0,6.05,Z1)
    slab.generate_tangents()
    var floor_mesh := MeshInstance3D.new()
    floor_mesh.name = "Cilalı mermer fayans"
    floor_mesh.mesh = slab.commit()
    floor_mesh.material_override = gallery_tile
    floor_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(floor_mesh)

    var well := simple(Color("#181613"),.96)
    box("Gömülü drenaj kanalı",Vector3(-.85,-.092,3.92),Vector3(5.87,.06,.244),well,false)
    for z: float in [3.815,4.025]:
        box("Kanalın iç duvarı",Vector3(-.85,-.056,z),Vector3(5.87,.075,.034),well,false)
    var grate := SurfaceTool.new()
    grate.begin(Mesh.PRIMITIVE_TRIANGLES)
    for z: float in [3.812,4.028]:
        add_iron(grate,Vector3(-.85,-.015,z),Vector3(5.87,.035,.028))
    for i in range(12):
        var cx := X0 + .24458 + float(i)*.48916
        # Twelve removable modules. Open slots, rounded-in two-tier ribs.
        for ax: float in [-.230,.230]:
            add_iron(grate,Vector3(cx+ax,-.013,3.92),Vector3(.022,.031,.195))
        for j in range(8):
            var x := cx-.185+float(j)*.0528
            add_iron(grate,Vector3(x,-.014,3.92),Vector3(.029,.025,.195))
            add_iron(grate,Vector3(x,-.001,3.92),Vector3(.022,.005,.184))
        add_iron(grate,Vector3(cx,-.026,3.92),Vector3(.46,.023,.024))
    var iron := orm("DrainIron",Vector3(.8,.9,1),.46,Color("#8b8c8b"),.45)
    iron.metallic = .52
    var grate_mesh := MeshInstance3D.new()
    grate_mesh.name = "Döküm drenaj ızgarası"
    grate_mesh.mesh = grate.commit()
    grate_mesh.material_override = iron
    grate_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(grate_mesh)

func glass_pane(pos: Vector3, size: Vector2, yaw_: float, mat: Material) -> void:
    var pane := MeshInstance3D.new()
    pane.name = "Tek yüzeyli galeri camı"
    var sheet := QuadMesh.new()
    sheet.size = size
    pane.mesh = sheet
    pane.material_override = mat
    pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    pane.position = pos
    pane.rotation.y = yaw_
    add_child(pane)

func put_print(pos: Vector3, texture: Texture2D, frame: Material) -> void:
    box("Atölye baskısı · çerçeve",pos,Vector3(.53,.73,.041),frame,false)
    var card := MeshInstance3D.new()
    var quad := QuadMesh.new()
    quad.size = Vector2(.49,.686)
    card.mesh = quad
    card.position = pos + Vector3(0,0,.022)
    var paper := simple(Color.WHITE,.94)
    paper.albedo_texture = texture
    paper.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
    card.material_override = paper
    card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(card)

func floor_contact(pos: Vector3, size: Vector2, strength: float) -> void:
    var m := ShaderMaterial.new()
    m.shader = preload("res://floor_contact.gdshader")
    m.set_shader_parameter("intensity",strength)
    var quad := PlaneMesh.new()
    quad.size = size
    var stamp := MeshInstance3D.new()
    stamp.mesh = quad
    stamp.position = pos
    stamp.material_override = m
    stamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(stamp)

func prop(path: String, pos: Vector3, height: float, rotate: float, one_variant: String = "") -> void:
    var packed := load(path) as PackedScene
    if packed == null:
        return
    var object := packed.instantiate() as Node3D
    if not one_variant.is_empty():
        for variant in object.get_children():
            if not String(variant.name).ends_with(one_variant):
                object.remove_child(variant)
                variant.queue_free()
    add_child(object)
    var bounds := AABB()
    var set := false
    for child: MeshInstance3D in object.find_children("*","MeshInstance3D",true,false):
        var b := (object.global_transform.affine_inverse() * child.global_transform) * child.get_aabb()
        bounds = bounds.merge(b) if set else b
        set = true
    if not set or bounds.size.y < .0001:
        return
    var factor := height / bounds.size.y
    object.scale = Vector3.ONE * factor
    object.rotation_degrees.y = rotate
    object.position = pos - Vector3(0,bounds.position.y*factor,0)

func setup_camera() -> void:
    player = CharacterBody3D.new()
    add_child(player)
    var capsule := CapsuleShape3D.new()
    capsule.radius = .23
    capsule.height = 1.65
    var collider := CollisionShape3D.new()
    collider.shape = capsule
    collider.position.y = .835
    player.add_child(collider)
    view = Camera3D.new()
    view.near = 0.14
    view.far = 75.0
    view.fov = 62.0
    player.add_child(view)
    view.position.y = 1.58
    adjust_camera_fov()
    get_viewport().size_changed.connect(adjust_camera_fov)
    set_angle(0)

func adjust_camera_fov() -> void:
    var area := get_viewport().get_visible_rect().size
    if area.y > 1.0:
        view.fov = lerpf(92.0,62.0,clampf((area.x/area.y-0.45)/0.85,0.0,1.0))

func set_angle(index: int) -> void:
    view.position = Vector3(0,1.58,0)
    angle = index
    if index == 0:
        player.position = Vector3(-0.40,.02,3.78)
        view.look_at(Vector3(-1.45,1.43,-4.10))
    elif index == 1:
        player.position = Vector3(-2.87,.02,1.77)
        view.look_at(Vector3(1.33,1.06,-3.92))
    elif index == 2:
        player.position = Vector3(2.66,.02,-0.74)
        view.look_at(Vector3(3.87,0.78,-4.03))
    elif index == 3:
        player.position = Vector3(2.42,.02,2.70)
        view.look_at(Vector3(-2.51,.10,-3.40))
    else:
        player.position = Vector3(-2.95,.02,2.48)
        view.look_at(Vector3(-.31,.011,3.92))
    player.velocity = Vector3.ZERO
    yaw = view.rotation.y
    pitch = view.rotation.x

func toggle_sun() -> void:
    warm = not warm
    sun.visible = warm
    fill.light_energy = 1.95 if warm else 2.42
    light_button.text = "Güneş: açık" if warm else "Güneş: kapalı"

func toggle_reflection() -> void:
    shine = not shine
    mirror.visible = shine and high_quality
    hdr.reflected_light_source = Environment.REFLECTION_SOURCE_SKY if shine else Environment.REFLECTION_SOURCE_DISABLED
    reflect_button.text = "Yansıma: açık" if shine else "Yansıma: kapalı"

func apply_quality(on: bool) -> void:
    high_quality = on
    hdr.ssao_enabled = on and not OS.has_feature("web")
    hdr.glow_enabled = on
    relight.visible = on
    for lamp in lights:
        lamp.visible = on
    mirror.visible = on and shine
    mirror.intensity = .91
    gallery_tile.normal_scale = .46 if on else .27
    var vp := get_viewport()
    vp.scaling_3d_scale = 0.76 if is_mobile and not on else 1.0
    vp.msaa_3d = Viewport.MSAA_DISABLED
    quality_button.text = "Kalite: üst" if on else "Kalite: hafif"

func setup_interface() -> void:
    var plane := CanvasLayer.new()
    add_child(plane)
    var root := Control.new()
    plane.add_child(root)
    root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    play_controls = root
    root.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var theme_override := Theme.new()
    theme_override.default_font_size = 17
    root.theme = theme_override
    var ribbon := GridContainer.new()
    ribbon.columns = 4 if get_viewport().get_visible_rect().size.x < 460 else 7
    get_viewport().size_changed.connect(func(): ribbon.columns = 4 if get_viewport().get_visible_rect().size.x < 460 else 7)
    root.add_child(ribbon)
    ribbon.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
    ribbon.grow_horizontal = Control.GROW_DIRECTION_BOTH
    ribbon.grow_vertical = Control.GROW_DIRECTION_BEGIN
    ribbon.position.y -= 15
    ribbon.add_theme_constant_override("h_separation",4)
    ribbon.add_theme_constant_override("v_separation",4)
    angle_button = Button.new()
    angle_button.text = "Kamera"
    angle_button.pressed.connect(func(): set_angle((angle+1)%5))
    light_button = Button.new()
    light_button.text = "Güneş: açık"
    light_button.pressed.connect(toggle_sun)
    reflect_button = Button.new()
    reflect_button.text = "Yansıma: açık"
    reflect_button.pressed.connect(toggle_reflection)
    quality_button = Button.new()
    quality_button.text = "Kalite: üst"
    quality_button.pressed.connect(func(): apply_quality(not high_quality))
    var pick := Button.new()
    pick.text = "Karakter"
    pick.pressed.connect(open_character_picker)
    var perspective := Button.new()
    perspective.text = "Görüş"
    perspective.pressed.connect(toggle_perspective)
    var buttons: Array[Button] = [angle_button, light_button, reflect_button, quality_button, pick, perspective]
    if OS.has_feature("web"):
        var versions := Button.new()
        versions.text = "Sürümler"
        versions.pressed.connect(func(): JavaScriptBridge.eval("location.assign('surumler.html')"))
        buttons.append(versions)
    for button: Button in buttons:
        button.custom_minimum_size = Vector2(43,44)
        button.add_theme_font_size_override("font_size",12)
        button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
        ribbon.add_child(button)
    compact = Label.new()
    compact.add_theme_font_size_override("font_size",13)
    compact.add_theme_color_override("font_color",Color("#f5ddac"))
    compact.position = Vector2(20,18)
    root.add_child(compact)
    if is_mobile:
        touch_hint = Label.new()
        touch_hint.text = "✥"
        root.add_child(touch_hint)
        touch_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
        touch_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
        touch_hint.position += Vector2(30,-138)
        touch_hint.add_theme_font_size_override("font_size",36)
        touch_hint.add_theme_color_override("font_color",Color(1.0,.91,.73,.60))

func _process(_delta: float) -> void:
    if choosing:
        return
    if is_mobile:
        compact.text = "Sol taraf: yürü  ·  Sağ taraf: bak"
    elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        compact.text = "WASD: yürü  ·  Esc: fareyi bırak"
    else:
        compact.text = "Yürümek için WASD  ·  Etrafa bakmak için sahneye tıkla"

func solid(pos: Vector3, size: Vector3) -> void:
    var body := StaticBody3D.new()
    add_child(body)
    body.position = pos
    var collider := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = size
    collider.shape = shape
    body.add_child(collider)

func setup_walkway() -> void:
    # Room and courtyard share a level collision floor; the real doorway stays clear.
    solid(Vector3(0,-.2,-7.4),Vector3(35,.4,27.2))
    solid(Vector3(-6.02,1.5,.0),Vector3(.20,3,11.25))
    solid(Vector3(6.03,1.5,0),Vector3(.24,3,11.25))
    solid(Vector3(0,1.5,5.62),Vector3(12.2,3,.22))
    solid(Vector3(1.62,1.5,-5.55),Vector3(8.84,3,.24))
    solid(Vector3(-6.08,1.5,-5.52),Vector3(.20,3,.25))
    # Coarse collision for props rather than costly mesh colliders.
    solid(Vector3(.77,.45,-4.08),Vector3(2.31,.91,1.09))
    solid(Vector3(.48,.41,-3.1),Vector3(.72,.82,.70))
    solid(Vector3(3.48,.41,-4.33),Vector3(.72,.82,.70))
    solid(Vector3(3.69,.25,-3.26),Vector3(.78,.50,.78))
    solid(Vector3(-1.75,.39,-4.98),Vector3(.91,.78,.55))
    solid(Vector3(4.78,.35,-4.73),Vector3(.51,.70,.51))
    solid(Vector3(2.64,.87,-5.08),Vector3(1.07,1.74,.47))
    # Keep the walk within completed, textured geometry.
    solid(Vector3(-8.63,1.25,.0),Vector3(.18,2.5,11.25))
    solid(Vector3(-7.4,1.25,4.42),Vector3(2.45,2.5,.18))
    solid(Vector3(-.5,1.25,-20.03),Vector3(31,2.5,.16))
    solid(Vector3(-16.49,1.25,-12.66),Vector3(.16,2.5,14.85))
    solid(Vector3(14.49,1.25,-12.66),Vector3(.16,2.5,14.85))
    solid(Vector3(-12.57,1.25,-5.18),Vector3(7.9,2.5,.16))
    solid(Vector3(10.26,1.25,-5.18),Vector3(8.42,2.5,.16))

func _physics_process(delta: float) -> void:
    if choosing:
        return
    var axis := touch_move
    axis.x += float(Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT))
    axis.y += float(Input.is_physical_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP))
    axis = axis.limit_length()
    var direction := Vector3(axis.x,0.0,axis.y).rotated(Vector3.UP,yaw)
    var speed := 3.85 if Input.is_key_pressed(KEY_SHIFT) else 2.65
    player.velocity.x = move_toward(player.velocity.x,direction.x * speed,delta * 18.0)
    player.velocity.z = move_toward(player.velocity.z,direction.z * speed,delta * 18.0)
    player.velocity.y = -0.5 if player.is_on_floor() else maxf(-6.0,player.velocity.y - 9.8 * delta)
    player.move_and_slide()
    update_perspective(delta)

func _notification(what: int) -> void:
    if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
        drag_id = -1
        move_touch = -1
        touch_move = Vector2.ZERO
        if not is_mobile and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
            Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _unhandled_input(event: InputEvent) -> void:
    if not is_instance_valid(view):
        return
    if choosing:
        picker_input(event)
        return
    if event is InputEventScreenTouch:
        if event.pressed:
            if event.position.x < get_viewport().get_visible_rect().size.x*.46 and move_touch < 0:
                move_touch = event.index
                touch_origin = event.position
                if is_instance_valid(touch_hint):
                    touch_hint.global_position = touch_origin - touch_hint.size/2
            elif drag_id < 0:
                drag_id = event.index
        elif event.index == move_touch:
            move_touch = -1
            touch_move = Vector2.ZERO
        elif event.index == drag_id:
            drag_id = -1
    elif event is InputEventScreenDrag:
        if event.index == move_touch:
            touch_move = ((event.position - touch_origin) / 47.0).limit_length()
            if touch_move.length() < .14:
                touch_move = Vector2.ZERO
        elif event.index == drag_id:
            turn_camera(event.relative)
    elif event is InputEventMouseButton and not is_mobile:
        if event.button_index == MOUSE_BUTTON_LEFT and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
            # Web pointer lock must be requested directly during user input.
            Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    elif event is InputEventMouseMotion and not is_mobile and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        turn_camera(event.screen_relative)
    elif event is InputEventKey and event.pressed and not event.echo:
        if event.keycode == KEY_ESCAPE and not is_mobile:
            Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        if event.keycode == KEY_1: set_angle(0)
        if event.keycode == KEY_2: set_angle(1)
        if event.keycode == KEY_3: set_angle(2)
        if event.keycode == KEY_4: set_angle(3)
        if event.keycode == KEY_5: set_angle(4)
        if event.keycode == KEY_Q: apply_quality(not high_quality)
        if event.keycode == KEY_R: toggle_reflection()
        if event.keycode == KEY_L: toggle_sun()
        if event.keycode == KEY_V: toggle_perspective()

func turn_camera(delta: Vector2) -> void:
    yaw -= delta.x * 0.0028
    pitch = clampf(pitch - delta.y * 0.0028,deg_to_rad(-87.0),deg_to_rad(72.0))
    if not third_person:
        view.rotation = Vector3(pitch,yaw,0)

func setup_character_ui() -> void:
    var layer := CanvasLayer.new()
    layer.layer = 2
    add_child(layer)
    character_ui = Control.new()
    layer.add_child(character_ui)
    character_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    character_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var backdrop := Panel.new()
    character_ui.add_child(backdrop)
    backdrop.position = Vector2(16,16)
    backdrop.size = Vector2(278,111)
    backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var bg := StyleBoxFlat.new()
    bg.bg_color = Color(0.066,.059,.047,.90)
    bg.border_color = Color("#aa8a5a")
    bg.set_border_width_all(1)
    bg.set_corner_radius_all(9)
    backdrop.add_theme_stylebox_override("panel",bg)
    var heading := Label.new()
    heading.text = "KARAKTER SEÇ  /  4  AVATAR"
    heading.add_theme_font_size_override("font_size",12)
    heading.add_theme_color_override("font_color",Color("#e8b870"))
    heading.position = Vector2(14,9)
    backdrop.add_child(heading)
    char_name = Label.new()
    char_name.position = Vector2(14,28)
    char_name.add_theme_font_size_override("font_size",30)
    backdrop.add_child(char_name)
    char_info = Label.new()
    char_info.position = Vector2(14,76)
    char_info.add_theme_font_size_override("font_size",13)
    backdrop.add_child(char_info)

    var footer := VBoxContainer.new()
    character_ui.add_child(footer)
    footer.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
    footer.grow_horizontal = Control.GROW_DIRECTION_BOTH
    footer.grow_vertical = Control.GROW_DIRECTION_BEGIN
    footer.position.y -= 14
    footer.add_theme_constant_override("separation",7)
    var line := HBoxContainer.new()
    line.add_theme_constant_override("separation",5)
    footer.add_child(line)
    var group := ButtonGroup.new()
    for i in range(AVATAR_NAMES.size()):
        var button := Button.new()
        button.text = AVATAR_NAMES[i]
        button.custom_minimum_size = Vector2(65,43)
        button.toggle_mode = true
        button.button_group = group
        button.pressed.connect(select_avatar.bind(i))
        line.add_child(button)
        char_buttons.append(button)
    var enter := Button.new()
    enter.text = "Galeriye gir"
    enter.custom_minimum_size = Vector2(0,47)
    enter.add_theme_font_size_override("font_size",17)
    var fill_style := StyleBoxFlat.new()
    fill_style.bg_color = Color("#eac080")
    fill_style.set_corner_radius_all(6)
    enter.add_theme_stylebox_override("normal",fill_style)
    var hover := fill_style.duplicate() as StyleBoxFlat
    hover.bg_color = Color("#fed49b")
    enter.add_theme_stylebox_override("hover",hover)
    for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
        enter.add_theme_color_override(state,Color("#211811"))
    enter.pressed.connect(finish_character_picker)
    footer.add_child(enter)
    var guide := Label.new()
    guide.text = "Çevirmek için sürükle"
    guide.add_theme_font_size_override("font_size",12)
    guide.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    footer.add_child(guide)

func start_character_picker() -> void:
    var config := ConfigFile.new()
    if config.load(PLAYER_PREFS) == OK:
        selected_avatar = clampi(int(config.get_value("player","avatar",0)),0,AVATAR_NAMES.size()-1)
    setup_character_ui()
    preview_pivot = Node3D.new()
    preview_pivot.position = Vector3(.15,.008,1.24)
    add_child(preview_pivot)
    preview_view = Camera3D.new()
    preview_view.fov = 39.0
    preview_view.far = 40.0
    add_child(preview_view)
    preview_view.position = Vector3(.15,1.04,5.12)
    preview_view.look_at(Vector3(.15,.77,1.24))
    preview_light = OmniLight3D.new()
    preview_light.light_color = Color("#fff3e7")
    preview_light.light_energy = .90
    preview_light.omni_range = 5.5
    preview_light.position = Vector3(.64,2.24,3.45)
    add_child(preview_light)
    # Instance once. Selection never reads a GLB from disk, frees a skin,
    # rebuilds its skeleton, or instantiates a replacement.
    for i in range(AVATAR_SCENES.size()):
        build_avatar(i)
    open_character_picker()

func open_character_picker() -> void:
    if choosing or not is_instance_valid(character_ui):
        return
    choosing = true
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    preview_drag = -1
    move_touch = -1
    drag_id = -1
    touch_move = Vector2.ZERO
    play_controls.hide()
    character_ui.show()
    preview_light.show()
    preview_view.make_current()
    select_avatar(selected_avatar)

func build_avatar(index: int) -> void:
    var model := AVATAR_SCENES[index].instantiate() as Node3D
    preview_pivot.add_child(model)
    var inverse := model.global_transform.affine_inverse()
    var bounds := AABB()
    var first := true
    for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
        mesh.layers = 2
        var box_: AABB = (inverse * mesh.global_transform) * mesh.get_aabb()
        bounds = box_ if first else bounds.merge(box_)
        first = false
    if bounds.size.y > .05:
        var f := float(AVATAR_HEIGHTS[index]) / bounds.size.y
        model.scale = Vector3.ONE*f
        model.position.y = -bounds.position.y*f
    model.hide()
    model.process_mode = Node.PROCESS_MODE_DISABLED
    avatar_pool.append(model)
    var players := model.find_children("*","AnimationPlayer",true,false)
    avatar_animators.append(players[0] as AnimationPlayer if not players.is_empty() else null)

func select_avatar(index: int) -> void:
    selected_avatar = posmod(index, AVATAR_NAMES.size())
    char_name.text = AVATAR_NAMES[selected_avatar]
    char_info.text = AVATAR_COPY[selected_avatar]
    char_buttons[selected_avatar].set_pressed_no_signal(true)
    if is_instance_valid(active_skin):
        active_skin.hide()
        if is_instance_valid(active_anim):
            active_anim.pause()
        if active_skin.get_parent() != preview_pivot:
            active_skin.reparent(preview_pivot,false)
        active_skin.process_mode = Node.PROCESS_MODE_DISABLED
    active_skin = avatar_pool[selected_avatar]
    active_anim = avatar_animators[selected_avatar]
    active_skin.rotation.y = 0.0
    active_skin.process_mode = Node.PROCESS_MODE_INHERIT
    active_skin.show()
    preview_pivot.rotation.y = -.12
    active_clip = StringName()
    play_avatar_clip(&"Idle")

func play_avatar_clip(clip: StringName) -> void:
    if not is_instance_valid(active_anim) or clip == active_clip or not active_anim.has_animation(clip):
        return
    active_clip = clip
    active_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
    active_anim.play(clip,.16)

func finish_character_picker() -> void:
    if not choosing or not is_instance_valid(active_skin):
        return
    choosing = false
    character_ui.hide()
    preview_light.hide()
    active_skin.reparent(player,false)
    active_skin.rotation.y = yaw + PI
    active_skin.visible = third_person
    play_controls.show()
    view.make_current()
    var config := ConfigFile.new()
    config.set_value("player","avatar",selected_avatar)
    config.save(PLAYER_PREFS)
    update_perspective(0.0)

func toggle_perspective() -> void:
    if choosing or not is_instance_valid(active_skin):
        return
    third_person = not third_person
    active_skin.visible = third_person
    update_perspective(0.0)

func update_perspective(delta: float) -> void:
    if not third_person:
        view.position = Vector3(0,1.58,0)
        view.rotation = Vector3(pitch,yaw,0)
        return
    var orbit := Vector3(.40,0.0,2.55).rotated(Vector3.UP,yaw)
    orbit.y = .50 - sin(pitch)*1.24
    var anchor := player.position + Vector3(0,1.43,0)
    var query := PhysicsRayQueryParameters3D.create(anchor,anchor+orbit,1,[player.get_rid()])
    var hit := get_world_3d().direct_space_state.intersect_ray(query)
    var camera_pos := anchor + orbit
    if not hit.is_empty():
        camera_pos = hit.position - orbit.normalized()*.16
    view.global_position = camera_pos
    view.look_at(anchor + Vector3(0,sin(pitch)*.39,0))
    if is_instance_valid(active_skin):
        active_skin.visible = camera_pos.distance_to(anchor) >= 1.02
        active_skin.rotation.y = lerp_angle(active_skin.rotation.y,yaw+PI,minf(delta*13.0,1.0)) if delta > 0.0 else yaw+PI
        play_avatar_clip(&"Walk" if Vector2(player.velocity.x,player.velocity.z).length() > .28 else &"Idle")

func picker_input(event: InputEvent) -> void:
    if event is InputEventScreenTouch:
        if event.pressed and preview_drag < 0:
            preview_drag = event.index
        elif not event.pressed and preview_drag == event.index:
            preview_drag = -1
    elif event is InputEventScreenDrag and event.index == preview_drag:
        preview_pivot.rotate_y(event.relative.x*.008)
    elif event is InputEventMouseMotion and not is_mobile and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
        preview_pivot.rotate_y(event.relative.x*.008)
    elif event is InputEventKey and event.pressed and not event.echo:
        match event.keycode:
            KEY_LEFT: select_avatar(selected_avatar-1)
            KEY_RIGHT: select_avatar(selected_avatar+1)
            KEY_1: select_avatar(0)
            KEY_2: select_avatar(1)
            KEY_3: select_avatar(2)
            KEY_4: select_avatar(3)
            KEY_ENTER, KEY_KP_ENTER: finish_character_picker()
