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
var look_gate := preload("res://look_input.gd").new()
var web_mouse_locked := false
var angle_button: Button
var light_button: Button
var reflect_button: Button
var quality_button: Button
var high_quality := true
var relight: OmniLight3D
var player: CharacterBody3D
var player_capsule: CapsuleShape3D
var player_collider: CollisionShape3D
var crouch_ratio := 0.0
var was_jump := false
var motion: RefCounted
var motion_ready := false
const STANCE = preload("res://avatar_stance.gd")
var is_mobile := false
var touch_origin := Vector2.ZERO
var move_touch := -1
var touch_move := Vector2.ZERO
var touch_hint: Label
var lights: Array[SpotLight3D] = []

const AVATAR_NAMES = ["Deniz", "Emir", "Selin", "Aras"]
const AVATAR_HEIGHTS = [1.67, 1.78, 1.64, 1.76]
const AVATAR_COPY = ["Çizgili bluz · Koyu etek", "Koyu takım · Gömlek ve kravat", "Spor üst · Koyu pantolon", "Bordo gömlek · Kot"]
const AVATAR_PATHS := ["res://assets/Deniz.glb","res://assets/Emir.glb","res://assets/Selin.glb","res://assets/Aras.glb"]
var avatar_resources: Dictionary = {}
var bootstrapping := true
var display_catalog: Node3D
var loaded_car_models: Dictionary = {}
var avatar_pool: Array[Node3D] = []
var avatar_animators: Array[AnimationPlayer] = []
var native_motion_cache: Dictionary = {}
var gait_ready := false
var gait_velocity := Vector3.ZERO
var gait_sprint := false
# 0 ground, 1 anticipation, 2 airtime, 3 landing. Native only.
var jump_stage := 0
var jump_clock := 0.0
var jump_facing := 0.0
const PLAYER_PREFS = "user://avatar.cfg"
var selected_avatar := 0
var choosing := false
var third_person := false
var character_ui: Control
var play_controls: Control
var native_hud: Control
var native_hud_clock := 0.0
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


const CAR_IDS = ["city","coupe","utility"]
const CAR_POS = [Vector3(-3.45,0,.95), Vector3(-.25,0,.30), Vector3(3.0,0,.32)]
const CAR_YAW = [-12.0,11.0,-17.0]
var managed := false
var menu_mode := false
var game_pause := false
var player_started := false
var game_online := false
var front_camera: Camera3D
var orbit_time := 0.0
var play_time := 0.0
var link_timer := 0.0
var save_timer := 0.0
var cam_sensitivity := 1.0
var game_fov := 70.0
var max_view := 75.0
var texture_filter := BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
var using_shadows := true
var shadow_quality := "medium"
var shadow_reach := 22.0
var dynamic_shadows := false
var outdoor_sun_level := .78
var reflection_quality := "local"
var floor_gloss := .70
var glass_surface: ShaderMaterial
var gallery_sky: ShaderMaterial
var sky_light_key := Vector2(-1,-1)
var probe_light_key := Vector2(-1,-1)
const FURNITURE_CASTERS := ["res://assets/WorkDesk.glb","res://assets/SideTable.glb","res://assets/Lounge.glb","res://assets/ToolChest.glb","res://assets/FileCabinet.glb"]
var furniture_casters: Array[MeshInstance3D] = []
var base_scale := 1.0
var show_tutorial := true
var keys := {"forward":KEY_W,"back":KEY_S,"left":KEY_A,"right":KEY_D,"sprint":KEY_SHIFT,
    "interact":KEY_E,"drive":KEY_F,"brake":KEY_SPACE,"inventory":KEY_I,"menu":KEY_ESCAPE}
var car_bodies := {}
var owned_cars: Array = []
var current_driver_car := ""
var car_speed := 0.0
var my_id := ""
var room_id := ""
var peers := {}
var peer_anim := {}
var peer_goal := {}
var vehicle_goal := {}
const OFFICE_BASE := Vector3(1.20,.915,-4.24)
const OFFICE_SCREEN := Vector3(1.20,1.213,-4.192)
var office_camera: Camera3D
var office_hint: Label
var office_tween: Tween
var office_user := ""
var office_active := false
var office_area_near := false
var office_hint_timer := 0.0
var office_screen_mat: StandardMaterial3D
var office_wall: ORMMaterial3D
var office_busy_until := 0
var native_shell: CanvasLayer
var native_initializing := false
var scene_prepared := false
var native_lan: Node
var native_office: CanvasLayer
var native_lan_playing := false
var traffic_density := 50
var traffic_next := 5.0
var traffic_clock := 0.0
var traffic_cars: Array[Node3D] = []
var traffic_round := 0


func _ready() -> void:
    Engine.max_fps = 0 # The browser refresh cadence remains in charge on Web.
    managed = OS.has_feature("web") and bool(JavaScriptBridge.eval("Boolean(window.garajManaged)"))
    var cli := OS.get_cmdline_user_args()
    if not "--capture" in cli and (OS.get_name() == "Windows" and not OS.has_feature("editor") or "--native-shell-test" in cli):
        var shell_script := load("res://native_menu.gd") as Script
        if shell_script == null:
            push_error("Windows menu could not be loaded")
            return
        native_shell = shell_script.new() as CanvasLayer
        get_viewport().disable_3d = true
        add_child(native_shell)
        var lan_script := load("res://native_lan.gd") as Script
        if lan_script != null:
            native_lan=lan_script.new()
            add_child(native_lan)
            native_shell.lan=native_lan
            native_lan.match_started.connect(native_start_lan)
            native_lan.roster_updated.connect(func(room:Dictionary,uid:String):
                if native_lan_playing and scene_prepared: sync_room(room,uid)
            )
            native_lan.pose_received.connect(func(pose:Dictionary):
                if native_lan_playing and scene_prepared: read_peer(pose)
            )
            native_lan.disconnected.connect(native_close_lan)
        native_shell.start_requested.connect(native_start)
        native_shell.resume_requested.connect(native_resume)
        native_shell.menu_requested.connect(native_open_pause)
        native_shell.home_requested.connect(native_return_home)
        native_shell.autosave_requested.connect(native_save_snapshot)
        native_shell.settings_requested.connect(func(chosen: Dictionary):
            if scene_prepared: apply_game_settings(chosen)
        )
        native_shell.economy_changed.connect(func(data: Dictionary):
            if scene_prepared: set_owned_cars(data.get("owned",[]))
        )
        native_shell.drive_requested.connect(start_drive)
        var updater_script := load("res://native_updater.gd") as Script
        if updater_script != null:
            var updater: Node = updater_script.new()
            add_child(updater)
            updater.configure(String(ProjectSettings.get_setting("application/config/version","0.5.9")))
            updater.status_changed.connect(native_shell.update_status)
            native_shell.update_requested.connect(updater.check_or_install)
        return
    await build_playable_scene()

func native_start(data: Dictionary, reset: bool) -> void:
    if native_initializing: return
    if is_instance_valid(native_lan) and native_lan.active(): native_lan.leave()
    if not scene_prepared:
        native_initializing = true
        await build_playable_scene()
        native_initializing = false
        reset = true
    if reset:
        apply_message({"type":"play","state":data,"reset":true})
        apply_office_decor(data.get("office",{}).get("decor",{}))
    apply_game_settings(native_shell.engine_settings())
    native_resume()
    native_shell.finish_transition()

func native_resume() -> void:
    if not scene_prepared: return
    get_viewport().disable_3d = false
    apply_message({"type":"resume"})
    clear_look_input(true)
    if DisplayServer.get_name() != "headless":
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func native_save_snapshot() -> void:
    if scene_prepared and player_started and not native_lan_playing:
        native_shell.save_snapshot(save_state())

func native_open_pause() -> void:
    if not scene_prepared or not player_started or game_pause or office_active:
        return
    apply_message({"type":"pause"})
    play_controls.hide()
    var car_label := String(native_shell.CARS.get(current_driver_car,[""])[0])
    native_shell.open_pause(native_lan_playing,car_label)


func native_return_home() -> void:
    if not scene_prepared: return
    if native_lan_playing and is_instance_valid(native_lan):
        native_lan.leave()
        return
    native_save_snapshot()
    apply_message({"type":"pause"})
    play_controls.hide()
    get_viewport().disable_3d = true
    native_shell.open_home()

func native_start_lan(room:Dictionary,uid:String) -> void:
    if native_initializing: return
    native_shell.show_loading()
    native_lan_playing=true
    if not scene_prepared:
        native_initializing=true
        await build_playable_scene()
        native_initializing=false
    if not native_lan.in_match():
        native_lan_playing=false
        native_shell.open_multiplayer()
        return
    var seat:=maxi(0,room.get("members",[]).find_custom(func(m): return String(m.id)==uid))
    var avatar:=int(native_shell.state.get("avatar",posmod(seat,4)))
    var spawn:={"avatar":avatar,"x":-2.8+posmod(seat,4)*1.2,"z":2.8-float(seat/4.0)*1.6,"yaw":0.0,"pitch":0.0,"owned":[]}
    for car in traffic_cars: car.hide()
    apply_message({"type":"play","state":spawn,"reset":true,"multiplayer":true})
    sync_room(room,uid)
    apply_game_settings(native_shell.engine_settings())
    native_resume()
    native_shell.finish_transition()

func native_close_lan() -> void:
    if not native_lan_playing: return
    native_lan_playing=false
    game_online=false
    native_shell.running_slot=""
    if scene_prepared:
        sync_room(null,"")
        apply_message({"type":"pause"})
        play_controls.hide()
    get_viewport().disable_3d=true
    native_shell.open_multiplayer()

func native_enter_office() -> void:
    if is_instance_valid(native_office) or office_active: return
    focus_office()

func native_open_office() -> void:
    if is_instance_valid(native_office) or not office_active: return
    var office_script:=load("res://native_office.gd") as Script
    if office_script==null:
        leave_office()
        return
    native_office=office_script.new() as CanvasLayer
    add_child(native_office)
    native_office.closed.connect(native_leave_office)
    if is_instance_valid(native_shell.return_button): native_shell.return_button.hide()
    native_office.open(native_shell.office_payload(),{
        "get_state":native_shell.office_payload,
        "trade":native_shell.office_trade,
        "store_office":native_shell.store_office,
        "purchase_decor":func(key:String,value:String,cost:int) -> bool:
            var ok:bool=native_shell.office_decor(key,value,cost)
            if ok: apply_office_decor(native_shell.state.get("office",{}).get("decor",{}))
            return ok
    })
    get_viewport().disable_3d=true

func native_leave_office() -> void:
    if is_instance_valid(native_office):
        var previous:=native_office
        native_office=null
        previous.queue_free()
    leave_office()
    if is_instance_valid(native_shell.return_button): native_shell.return_button.show()
    native_resume()

func build_playable_scene() -> void:
    var split_load := managed or is_instance_valid(native_shell)
    if managed:
        RenderingServer.render_loop_enabled = false
    if split_load:
        await get_tree().process_frame
    if is_instance_valid(native_shell): native_shell.loading_step(16,"Işıklar hazırlanıyor")
    build_lighting()
    if split_load: await get_tree().process_frame
    if is_instance_valid(native_shell): native_shell.loading_step(33,"Galeri ve dokular yükleniyor")
    await build_room()
    if is_instance_valid(native_shell):
        native_shell.loading_step(62,"Çevre hazırlanıyor")
        build_native_landscape()
    if split_load: await get_tree().process_frame
    setup_walkway()
    setup_camera()
    if is_instance_valid(native_shell): native_shell.loading_step(82,"Kamera ve kontroller hazırlanıyor")
    if ResourceLoader.exists("res://motion_camera.gd"):
        motion = (load("res://motion_camera.gd") as Script).new()
        motion_ready = motion != null
        if motion_ready: motion.reset_view(pitch,yaw,0.0)
    setup_display_cars()
    is_mobile = get_viewport().get_visible_rect().size.aspect() < 0.95
    if OS.has_feature("web"):
        is_mobile = bool(JavaScriptBridge.eval("matchMedia('(pointer: coarse)').matches"))
    if split_load: await get_tree().process_frame
    setup_interface()
    apply_quality(not is_mobile)
    bootstrapping = false
    scene_prepared = true
    if is_instance_valid(native_shell): native_shell.loading_step(100,"Galeri hazır")
    if managed:
        setup_front_camera()
        show_front()
        link("ready")
    elif not is_instance_valid(native_shell) and not "--capture" in OS.get_cmdline_user_args():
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

func box(title: String, pos: Vector3, dim: Vector3, mat: Material, caster: bool = false) -> MeshInstance3D:
    var o := MeshInstance3D.new()
    var mesh := BoxMesh.new()
    mesh.size = dim
    o.mesh = mesh
    o.material_override = mat
    o.name = title
    o.set_meta("shadow_label",title)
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
    gallery_sky = ShaderMaterial.new()
    if is_instance_valid(native_shell) and ResourceLoader.exists("res://native_sky.gdshader"):
        gallery_sky.shader=load("res://native_sky.gdshader")
        var cloud_path:="res://native_ui/native-sky-cloud-mask.png"
        if ResourceLoader.exists(cloud_path):
            gallery_sky.set_shader_parameter("cloud_mask",load(cloud_path))
    else:
        gallery_sky.shader = preload("res://gallery_golden_sky.gdshader")
        gallery_sky.set_shader_parameter("panorama",preload("res://assets/GalleryKloppenheim06.hdr"))
    var sky := Sky.new()
    sky.sky_material = gallery_sky
    sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
    sky.radiance_size = Sky.RADIANCE_SIZE_128
    hdr.sky = sky
    hdr.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    hdr.ambient_light_color = Color("#f1e8df")
    hdr.ambient_light_energy = 0.44
    hdr.ambient_light_sky_contribution = 0.0
    hdr.adjustment_enabled = true
    hdr.adjustment_contrast = 1.06
    hdr.adjustment_saturation = 0.96
    hdr.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
    hdr.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    hdr.tonemap_exposure = 0.88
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
    sun.name = "Galeri güneşi"
    sun.rotation_degrees = Vector3(-34,-64,0)
    sun.light_color = Color("#ffe2be")
    sun.light_energy = 1.04
    sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
    sun.directional_shadow_max_distance = 22.0
    sun.directional_shadow_fade_start = .73
    sun.shadow_bias = .048
    sun.shadow_normal_bias = .62
    sun.shadow_opacity = .55
    sun.shadow_enabled = true
    add_child(sun)

    fill = OmniLight3D.new()
    fill.name = "Galeri armatür ışığı"
    fill.position = Vector3(0.3, 2.6, -0.9)
    fill.light_color = Color("#ffedda")
    fill.light_energy = 0.77
    fill.shadow_enabled = false
    fill.omni_range = 9.0
    fill.omni_attenuation = 1.3
    add_child(fill)
    relight = OmniLight3D.new()
    relight.name = "Banko üzerinde yumuşak dolgu"
    relight.position = Vector3(1.8,2.55,-3.30)
    relight.light_color = Color("#f3c298")
    relight.light_energy = 0.38
    relight.shadow_enabled = false
    relight.omni_range = 4.6
    add_child(relight)
    # Only the directional sun uses a shadow map; interior lights are cheap fills.
    for pos: Vector3 in [Vector3(-2.65,3.30,.15), Vector3(2.50,3.30,-3.3), Vector3(2.50,3.30,3.15)]:
        var lamp := SpotLight3D.new()
        lamp.light_color = Color("#ffe0ba")
        lamp.light_energy = .52
        lamp.shadow_enabled = false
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
    mirror.interior = false
    mirror.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
    mirror.intensity = 0.92
    mirror.max_distance = 17.0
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
    office_wall = wall
    var worn := orm("GalleryPlaster",Vector3.ONE,.49,Color("#788486"))
    var steel := orm("DrainIron",Vector3(.95,.95,1),.45,Color("#757f83"),.53)
    steel.metallic = .55
    var plaster := simple(Color("#625341"))
    var glass := ShaderMaterial.new()
    glass.shader = preload("res://quality_glass.gdshader")
    glass_surface = glass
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

    if managed or is_instance_valid(native_shell): await get_tree().process_frame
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

    # Long side glazing: the merged metal frame casts; glass itself never casts.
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
    frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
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
    if managed or is_instance_valid(native_shell): await get_tree().process_frame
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
    setup_office_props()
    if managed or is_instance_valid(native_shell): await get_tree().process_frame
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
    planter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(planter)
    prop("res://assets/Calathea.glb",Vector3(4.78,.34,-4.73),.93,33.0,"_b")
    if managed or is_instance_valid(native_shell): await get_tree().process_frame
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
    register_architectural_casters()

func register_architectural_casters() -> void:
    # Structural shadows stay constant; furniture casts within the same sun pass.
    var shell_names := ["Tavan kaplaması","Çelik kiriş gövdesi","Arka açık sıva","Arka gri alt duvar",
        "Sağ açık sıva","Sağ gri alt duvar","Giriş arkası sıva","Pencere kaide","Üst taşıyıcı",
        "Kapı çelik kılavuz","Kepenk kutusu","Kapı cam dikme"]
    for node in get_children():
        if not node is MeshInstance3D: continue
        for label in shell_names:
            if String(node.name).begins_with(label) or String(node.name).begins_with("@") and node.has_meta("shadow_label") and String(node.get_meta("shadow_label")).begins_with(label):
                node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
                break

func mark_moveable_meshes(model: Node3D) -> void:
    if not is_instance_valid(model): return
    for part: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
        part.layers = 2 # do not appear in the one-time static reflection capture
        part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if dynamic_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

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
    m.set_shader_parameter("intensity",strength*.43)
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
        child.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        if path in FURNITURE_CASTERS:
            furniture_casters.append(child)
        var b := (object.global_transform.affine_inverse() * child.global_transform) * child.get_aabb()
        bounds = bounds.merge(b) if set else b
        set = true
    if not set or bounds.size.y < .0001:
        return
    var factor := height / bounds.size.y
    object.scale = Vector3.ONE * factor
    object.rotation_degrees.y = rotate
    object.position = pos - Vector3(0,bounds.position.y*factor,0)

func setup_office_props() -> void:
    var packed := load("res://assets/OfficeMonitor.glb") as PackedScene if ResourceLoader.exists("res://assets/OfficeMonitor.glb") else null
    if packed == null:
        prop("res://assets/RetroScreen.glb",Vector3(1.36,.916,-4.30),.40,-8.0)
        return
    var shell := packed.instantiate() as Node3D
    shell.name = "Galeri OS monitörü"
    shell.position = OFFICE_BASE
    add_child(shell)
    for part: MeshInstance3D in shell.find_children("*","MeshInstance3D",true,false):
        part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    var screen := shell.find_child("screen",true,false) as MeshInstance3D
    if screen != null:
        office_screen_mat = simple(Color.WHITE,.31)
        var display := preload("res://assets/OfficeGlass.jpg")
        office_screen_mat.albedo_texture = display
        office_screen_mat.emission_texture = display
        office_screen_mat.emission_enabled = true
        office_screen_mat.emission = Color.WHITE
        office_screen_mat.emission_energy_multiplier = .42
        screen.material_override = office_screen_mat
    for item in [
        ["res://assets/OfficeInput.glb",Vector3(1.13,.918,-3.85),.034],
        ["res://assets/OfficeTower.glb",Vector3(1.97,.025,-4.10),.44]
    ]:
        if ResourceLoader.exists(item[0]):
            prop(item[0],item[1],item[2],0.0)

func wants_office() -> bool:
    if not current_driver_car.is_empty() or not is_instance_valid(player): return false
    var near_desk := Vector2(player.position.x-OFFICE_BASE.x,player.position.z+3.22).length()
    if is_instance_valid(native_shell):
        if near_desk>1.75: return false
        var distance_to_screen:=Vector2(player.position.x-OFFICE_SCREEN.x,player.position.z-OFFICE_SCREEN.z).length()
        if distance_to_screen<1.32: return true
        return -view.global_transform.basis.z.dot((OFFICE_SCREEN-view.global_position).normalized()) > .22
    if near_desk >= 1.55: return false
    var to_screen := (OFFICE_SCREEN-view.global_position).normalized()
    return -view.global_transform.basis.z.dot(to_screen) > .42

func setup_office_camera() -> void:
    office_camera = Camera3D.new()
    add_child(office_camera)
    office_camera.near = .035
    office_camera.far = 14
    office_camera.fov = 53

func focus_office() -> void:
    if office_active or not player_started or not wants_office():
        link("office-cancel")
        return
    office_active = true
    if not game_online: set_office_user("local")
    game_pause = true
    clear_look_input()
    play_controls.hide()
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    touch_move = Vector2.ZERO
    player.velocity = Vector3.ZERO
    if not is_instance_valid(office_camera): setup_office_camera()
    office_camera.global_transform = view.global_transform
    office_camera.make_current()
    if office_tween: office_tween.kill()
    var target := Transform3D(Basis.IDENTITY,OFFICE_SCREEN + Vector3(0,.009,.57))
    target = target.looking_at(OFFICE_SCREEN)
    office_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
    office_tween.tween_property(office_camera,"global_transform",target,.25)
    office_tween.tween_property(office_camera,"fov",42.0,.25).from(view.fov)
    office_tween.finished.connect(func():
        if office_active: link("office-focused")
    )

func leave_office() -> void:
    if not office_active: return
    office_active = false
    RenderingServer.render_loop_enabled = true
    if not game_online: set_office_user("")
    if office_tween: office_tween.kill()
    if menu_mode or not player_started: return
    view.make_current()
    game_pause = false
    play_controls.show()

func apply_office_decor(decor: Dictionary) -> void:
    if office_wall != null:
        office_wall.albedo_color = Color({"graphite":"#85828e","sand":"#cfb498"}.get(String(decor.get("wall","")),"#d4d2ca"))
    gallery_tile.albedo_color = Color("#afb4bc") if decor.get("floor","") == "stone" else Color("#f1f2f2")
    var warm := String(decor.get("lighting",""))
    if warm == "cool": relight.light_color = Color("#d8e8ff")
    elif warm == "warm": relight.light_color = Color("#ffb975")
    else: relight.light_color = Color("#f3c298")
    relight.light_energy = 1.18 if decor.get("studioLight","") == "installed" else .66

func setup_camera() -> void:
    player = CharacterBody3D.new()
    add_child(player)
    var capsule := CapsuleShape3D.new()
    capsule.radius = .23
    capsule.height = 1.65
    player_capsule = capsule
    var collider := CollisionShape3D.new()
    player_collider = collider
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
        view.fov = clampf(game_fov + maxf(0.0,1.0-area.x/area.y)*29.0,55.0,116.0)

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
    if motion_ready: motion.reset_view(pitch,yaw,crouch_ratio)

func set_lighting_period(daylight: bool) -> void:
    warm = daylight
    # A low sun reaches through the west glazing instead of washing out the ceiling.
    sun.rotation_degrees = Vector3(-19,-108,0) if warm else Vector3(-9,-78,0)
    sun.light_color = Color("#ffd29e") if warm else Color("#f4ac79")
    sun.light_energy = (.12 + (.92 if warm else .60)*outdoor_sun_level) if outdoor_sun_level > 0.0 else 0.0
    sun.visible = outdoor_sun_level > 0.0
    fill.light_energy = .73 if warm else .86
    sun.shadow_opacity = (.50 if shadow_quality == "low" else .84 if shadow_quality == "high" else .74) * (1.0 if warm else .87)
    var key := Vector2(1 if warm else 0,outdoor_sun_level)
    if gallery_sky != null and not sky_light_key.is_equal_approx(key):
        sky_light_key = key
        gallery_sky.set_shader_parameter("daytime",warm)
        var direction := sun.transform.basis.z.normalized()
        if is_instance_valid(native_shell):
            gallery_sky.set_shader_parameter("sun_dir",direction)
        else:
            var sun_uv := Vector2(fposmod(atan2(direction.x,-direction.z),TAU)/TAU,acos(clampf(direction.y,-1.0,1.0))/PI)
            gallery_sky.set_shader_parameter("sun_uv",sun_uv)
        gallery_sky.set_shader_parameter("sun_strength",outdoor_sun_level)
    if is_instance_valid(light_button):
        light_button.text = "Işık: sabah" if warm else "Işık: akşam"

func toggle_sun() -> void:
    set_lighting_period(not warm)

func set_reflections() -> void:
    shine = reflection_quality != "off"
    mirror.visible = reflection_quality == "local"
    mirror.intensity = lerpf(.75,1.20,floor_gloss)
    if mirror.visible and not probe_light_key.is_equal_approx(sky_light_key):
        probe_light_key = sky_light_key
        # UPDATE_ONCE recaptures on transform change, not on every gameplay frame.
        mirror.position.y = 1.05 if mirror.position.y > 1.05 else 1.052
    hdr.reflected_light_source = Environment.REFLECTION_SOURCE_SKY if shine else Environment.REFLECTION_SOURCE_DISABLED
    gallery_tile.roughness = lerpf(.85,.25,floor_gloss)
    gallery_tile.metallic_specular = lerpf(.27,.66,floor_gloss) if shine else .18
    if glass_surface != null:
        glass_surface.set_shader_parameter("sheen_scale", (0.0 if not shine else .72 if reflection_quality == "sky" else 1.05))
    if is_instance_valid(reflect_button):
        reflect_button.text = "Yansıma: açık" if shine else "Yansıma: kapalı"

func toggle_reflection() -> void:
    reflection_quality = "off" if shine else "local"
    set_reflections()

func apply_quality(on: bool) -> void:
    high_quality = on
    hdr.ssao_enabled = false
    hdr.glow_enabled = false
    relight.visible = on
    for lamp in lights:
        lamp.visible = on
    gallery_tile.normal_scale = .46 if on else .27
    set_reflections()
    var vp := get_viewport()
    vp.scaling_3d_scale = base_scale * (0.76 if is_mobile and not on else 1.0)
    vp.msaa_3d = Viewport.MSAA_DISABLED
    quality_button.text = "Kalite: üst" if on else "Kalite: hafif"

func configure_shadow_budget() -> void:
    using_shadows = shadow_quality != "off" and outdoor_sun_level > 0.0
    var high := shadow_quality == "high"
    var sky_cache_size := Sky.RADIANCE_SIZE_64 if shadow_quality in ["off","low"] else Sky.RADIANCE_SIZE_128
    if hdr.sky.radiance_size != sky_cache_size:
        hdr.sky.radiance_size = sky_cache_size
    sun.shadow_enabled = using_shadows
    sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if high else DirectionalLight3D.SHADOW_ORTHOGONAL
    sun.directional_shadow_split_1 = .36
    sun.directional_shadow_blend_splits = high
    sun.directional_shadow_max_distance = minf(shadow_reach,14.0) if shadow_quality == "low" else shadow_reach
    for item in furniture_casters:
        item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if using_shadows and shadow_quality != "low" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    for car: Node3D in car_bodies.values(): mark_moveable_meshes(car)
    for avatar: Node3D in avatar_pool: mark_moveable_meshes(avatar)
    for avatar: Node3D in peers.values(): mark_moveable_meshes(avatar)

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
    var inspect_button := Button.new()
    inspect_button.text = "İncele"
    inspect_button.pressed.connect(inspect_nearest)
    var perspective := Button.new()
    perspective.text = "Görüş"
    perspective.pressed.connect(toggle_perspective)
    var buttons: Array[Button] = [angle_button, light_button, reflect_button, quality_button, pick, perspective]
    if not OS.has_feature("web"): inspect_button.free()
    if OS.has_feature("web"):
        buttons.append(inspect_button)
        var versions := Button.new()
        versions.text = "Sürümler"
        versions.pressed.connect(func(): JavaScriptBridge.eval("location.assign('surumler.html')"))
        buttons.append(versions)
    for button: Button in buttons:
        button.custom_minimum_size = Vector2(43,44)
        button.add_theme_font_size_override("font_size",12)
        button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
        ribbon.add_child(button)
        if managed or is_instance_valid(native_shell): button.visible = is_mobile and button == inspect_button
    compact = Label.new()
    compact.add_theme_font_size_override("font_size",13)
    compact.add_theme_color_override("font_color",Color("#f5ddac"))
    compact.position = Vector2(20,18)
    root.add_child(compact)
    office_hint = Label.new()
    office_hint.text = "E  ·  Galeri OS"
    office_hint.position = Vector2(20,45)
    office_hint.add_theme_color_override("font_color",Color("#ffe1da"))
    office_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
    root.add_child(office_hint)
    office_hint.hide()
    if is_instance_valid(native_shell):
        compact.hide()
        var hud_script := load("res://native_hud.gd") as Script
        if hud_script != null:
            native_hud=hud_script.new()
            root.add_child(native_hud)
            native_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    if is_mobile:
        touch_hint = Label.new()
        touch_hint.text = "✥"
        root.add_child(touch_hint)
        touch_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
        touch_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
        touch_hint.position += Vector2(30,-138)
        touch_hint.add_theme_font_size_override("font_size",36)
        touch_hint.add_theme_color_override("font_color",Color(1.0,.91,.73,.60))

func _process(delta: float) -> void:
    if bootstrapping: return
    if managed:
        link_timer += delta
        if link_timer >= .035:
            link_timer = 0
            poll_link()
        if menu_mode:
            orbit_time += delta
            front_camera.position = Vector3(-2.20 + sin(orbit_time*.22)*1.45, 1.54+sin(orbit_time*.14)*.19, 4.80)
            front_camera.look_at(Vector3(.75,.75,-.5))
            return
        if not choosing and not game_pause:
            play_time += delta
            save_timer += delta
            if save_timer >= .09:
                save_timer = 0
                if game_online and not room_id.is_empty():
                    if current_driver_car.is_empty():
                        link("pose",{"pose":pose_data()})
                    else:
                        var c: Node3D = car_bodies[current_driver_car]
                        link("vehicle-pose",{"pose":{"type":"vehicle_pose","car_id":current_driver_car,"x":c.position.x,"y":c.position.y,"z":c.position.z,"yaw":wrapf(c.rotation.y,-PI,PI)}})
                if int(play_time*10) % 10 <= 1:
                    link("state",{"state":save_state()})
        render_peers(delta)
        office_hint_timer += delta
        if office_hint_timer >= .14:
            office_hint_timer = 0
            office_area_near = not choosing and not game_pause and wants_office()
            office_hint.visible = office_area_near and play_controls.visible
            if office_area_near:
                office_hint.text = ("İncele" if is_mobile else "E")+"  ·  Galeri OS" if office_user.is_empty() and Time.get_ticks_msec() > office_busy_until else "Bilgisayar kullanılıyor"
    if is_instance_valid(native_shell) and player_started and not game_pause and not choosing:
        play_time+=delta
        tick_native_traffic(delta)
        native_hud_clock+=delta
        if native_hud_clock>=.10 and is_instance_valid(native_hud):
            native_hud_clock=0.0
            var driver := not current_driver_car.is_empty() and car_bodies.has(current_driver_car)
            var km := int(round((car_bodies[current_driver_car] as CharacterBody3D).get_real_velocity().length()*3.6)) if driver else 0
            var binding := OS.get_keycode_string(int(keys.interact)) if not native_lan_playing and not driver and wants_office() else ""
            var move_labels := ""
            if show_tutorial:
                for control in ["forward","left","back","right"]:
                    move_labels+=OS.get_keycode_string(int(keys[control]))
            native_hud.update_data(driver,km,car_speed<0,native_lan_playing,show_tutorial,binding,move_labels,Input.mouse_mode==Input.MOUSE_MODE_CAPTURED)
        if native_lan_playing:
            render_peers(delta)
            save_timer+=delta
            if save_timer>=.085:
                save_timer=0.0
                native_lan.send_pose(pose_data())
    if choosing or game_pause or not show_tutorial:
        return
    if is_mobile:
        compact.text = "Sol taraf: yürü  ·  Sağ taraf: bak"
    elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        compact.text = "WASD: yürü  ·  Esc: Menü" if is_instance_valid(native_shell) else "WASD: yürü  ·  Esc: fareyi bırak"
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
    if bootstrapping or choosing or menu_mode or game_pause:
        return
    if managed and web_mouse_locked and not is_mobile:
        var packets: Variant = JavaScriptBridge.eval("window.garajTakeMouse()")
        if packets is String:
            var data: Variant = JSON.parse_string(packets)
            if data is Array:
                var now := Time.get_ticks_msec()
                for pair: Variant in data:
                    if pair is Array and pair.size() == 2:
                        look_gate.mouse(Vector2(float(pair[0]),float(pair[1])),now,get_viewport().get_visible_rect().size)
    var look: Vector2 = look_gate.take(cam_sensitivity * .0028)
    if not look.is_zero_approx(): turn_camera(look)
    if not current_driver_car.is_empty():
        move_car(delta)
        return
    var axis := touch_move
    axis.x += float(held("right") or Input.is_key_pressed(KEY_RIGHT)) - float(held("left") or Input.is_key_pressed(KEY_LEFT))
    axis.y += float(held("back") or Input.is_key_pressed(KEY_DOWN)) - float(held("forward") or Input.is_key_pressed(KEY_UP))
    axis = axis.limit_length()
    var direction := Vector3(axis.x,0.0,axis.y).rotated(Vector3.UP,yaw)
    var crouch: bool = Input.is_physical_key_pressed(KEY_C) or Input.is_physical_key_pressed(KEY_CTRL)
    if not crouch and crouch_ratio > .01:
        var origin := player.position + Vector3.UP * player_capsule.height
        var ray := PhysicsRayQueryParameters3D.create(origin,player.position+Vector3.UP*1.66,1,[player.get_rid()])
        if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty(): crouch = true
    crouch_ratio = move_toward(crouch_ratio,1.0 if crouch else 0.0,delta*5.4)
    player_capsule.height = lerpf(1.65,1.11,crouch_ratio)
    player_collider.position.y = player_capsule.height*.5+.01
    var sprint: bool = held("sprint") and crouch_ratio < .16
    var speed := lerpf(3.85 if sprint else 2.65,1.36,crouch_ratio)
    if gait_ready:
        speed=lerpf(2.70 if sprint else 1.38,.76,crouch_ratio)
    player.velocity.x = move_toward(player.velocity.x,direction.x * speed,delta * 18.0)
    player.velocity.z = move_toward(player.velocity.z,direction.z * speed,delta * 18.0)
    var jump := Input.is_physical_key_pressed(KEY_SPACE)
    var on_floor := player.is_on_floor()
    var tap := on_floor and jump and not was_jump and crouch_ratio < .28
    var authored_jump := gait_ready and active_anim.has_animation(&"garage_motion/JumpAir")
    player.velocity.y = -.5 if on_floor else maxf(-14.0,player.velocity.y-9.8*delta)
    if not authored_jump:
        if tap: player.velocity.y=3.8
    else:
        jump_clock=maxf(0.0,jump_clock-delta)
        if tap and jump_stage in [0,3]:
            jump_stage=1
            jump_clock=.115
            jump_facing=atan2(direction.x,direction.z) if direction.length_squared()>.04 else yaw+PI
        if jump_stage==1:
            if not on_floor:
                jump_stage=2
            elif jump_clock<=0.0:
                player.velocity.y=3.8
                jump_stage=2
        elif jump_stage==3 and jump_clock<=0.0:
            jump_stage=0
    was_jump = jump
    player.move_and_slide()
    if gait_ready:
        gait_velocity=player.get_real_velocity()*Vector3(1,0,1)
        gait_sprint=sprint
    if authored_jump:
        if player.is_on_floor() and jump_stage==2:
            jump_stage=3
            jump_clock=.215
        elif not on_floor and not player.is_on_floor() and jump_stage in [0,3] and player.velocity.y<-.85:
            jump_stage=2
            jump_facing=active_skin.rotation.y
    if is_instance_valid(active_skin): stance_ratio(active_skin,0.0 if gait_ready else crouch_ratio)
    if motion_ready and not third_person:
        var local_velocity := player.velocity.rotated(Vector3.UP,-yaw)
        motion.step(delta,local_velocity,player.is_on_floor(),sprint,crouch_ratio)
        yaw = motion.yaw
        pitch = motion.pitch
        view.position = Vector3.UP * motion.offset.y + Vector3(motion.offset.x,0,motion.offset.z).rotated(Vector3.UP,yaw)
        view.rotation = motion.camera_rotation
        if motion.step_crossed:
            link("footstep")
        if motion.landed: pass
        if authored_jump and jump_stage>0:
            play_avatar_clip(_jump_motion(jump_stage),gait_velocity.length())
    else:
        update_perspective(delta)

func clear_look_input(locked: bool = false) -> void:
    web_mouse_locked = managed and locked
    look_gate.clear(Time.get_ticks_msec(),locked)
    if managed: JavaScriptBridge.eval("window.garajClearLook()")
    if motion_ready: motion.clear_pending_look()

func _notification(what: int) -> void:
    if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
        clear_look_input()
        drag_id = -1
        move_touch = -1
        touch_move = Vector2.ZERO
        if not is_mobile and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
            Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _unhandled_input(event: InputEvent) -> void:
    if bootstrapping or not is_instance_valid(view) or menu_mode or game_pause:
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
            look_gate.touch(event.screen_relative, Time.get_ticks_msec())
    elif event is InputEventMouseButton and not is_mobile:
        if event.button_index == MOUSE_BUTTON_LEFT and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
            # Web pointer lock must be requested during this user gesture.
            clear_look_input(not managed)
            Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    elif event is InputEventMouseMotion and not managed and not is_mobile and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        look_gate.mouse(event.screen_relative,Time.get_ticks_msec(),get_viewport().get_visible_rect().size)
    elif event is InputEventKey and event.pressed and not event.echo:
        var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
        if key == int(keys.menu):
            if is_instance_valid(native_shell):
                native_open_pause()
                get_viewport().set_input_as_handled()
                return
            if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
                clear_look_input()
                Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
            elif managed:
                link("state",{"state":save_state()})
                link("return")
            return
        var uses_shell := managed or is_instance_valid(native_shell)
        if key == int(keys.interact) and uses_shell: inspect_nearest()
        if key == int(keys.drive) and uses_shell: request_drive()
        if key == int(keys.inventory) and uses_shell: link("inventory")
        if key == KEY_F5 and uses_shell: link("state",{"state":save_state()}); link("save")
        if not uses_shell and key == KEY_1: set_angle(0)
        if not uses_shell and key == KEY_2: set_angle(1)
        if not uses_shell and key == KEY_3: set_angle(2)
        if not uses_shell and key == KEY_4: set_angle(3)
        if not uses_shell and key == KEY_5: set_angle(4)
        if not uses_shell and event.keycode == KEY_Q: apply_quality(not high_quality)
        if not uses_shell and event.keycode == KEY_R: toggle_reflection()
        if not uses_shell and event.keycode == KEY_L: toggle_sun()
        if event.keycode == KEY_V: toggle_perspective()

func turn_camera(delta: Vector2) -> void:
    if motion_ready and not third_person and current_driver_car.is_empty():
        motion.add_look(delta,cam_sensitivity*.0028)
        return
    yaw = wrapf(yaw - delta.x * 0.0028 * cam_sensitivity,-PI,PI)
    pitch = clampf(pitch - delta.y * .0028 * cam_sensitivity,-1.46,1.26)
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

func start_character_picker(requested_avatar: int = -1) -> void:
    var config := ConfigFile.new()
    if config.load(PLAYER_PREFS) == OK:
        selected_avatar = clampi(int(config.get_value("player","avatar",0)),0,AVATAR_NAMES.size()-1)
    if requested_avatar >= 0: selected_avatar = requested_avatar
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
    # The web menu already shows the picker; only load the chosen gameplay rig.
    avatar_pool.resize(AVATAR_PATHS.size())
    avatar_animators.resize(AVATAR_PATHS.size())
    open_character_picker()

func set_display_cars_visible(value: bool) -> void:
    for id: String in car_bodies:
        var car: CharacterBody3D = car_bodies[id]
        if not is_instance_valid(car): continue
        var enabled: bool = value and id in owned_cars
        if enabled: ensure_car_visual(id)
        car.visible = enabled
        car.collision_layer = 1 if enabled else 0
        car.collision_mask = 1 if enabled else 0

func set_owned_cars(next: Array) -> void:
    if not current_driver_car.is_empty() and not current_driver_car in next:
        end_drive()
    owned_cars = next
    set_display_cars_visible(player_started and not choosing and not menu_mode)

func open_character_picker() -> void:
    if choosing or not is_instance_valid(character_ui):
        return
    choosing = true
    set_display_cars_visible(false)
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    preview_drag = -1
    move_touch = -1
    drag_id = -1
    touch_move = Vector2.ZERO
    play_controls.hide()
    character_ui.visible = not managed and not is_instance_valid(native_shell)
    preview_light.show()
    preview_view.make_current()
    select_avatar(selected_avatar)

func avatar_resource(index: int) -> PackedScene:
    if not avatar_resources.has(index):
        avatar_resources[index] = load(AVATAR_PATHS[index])
    return avatar_resources[index] as PackedScene

func build_avatar(index: int) -> void:
    if is_instance_valid(avatar_pool[index]): return
    var packed := avatar_resource(index)
    if packed == null: return
    var model := packed.instantiate() as Node3D
    preview_pivot.add_child(model)
    for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
        mesh.layers = 2
        mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if dynamic_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    fit_avatar_height(model,index)
    install_stance(model)
    model.hide()
    model.process_mode = Node.PROCESS_MODE_DISABLED
    avatar_pool[index] = model
    var players := model.find_children("*","AnimationPlayer",true,false)
    avatar_animators[index] = players[0] as AnimationPlayer if not players.is_empty() else null
    install_native_motion(avatar_animators[index],index)

func fit_avatar_height(model: Node3D, index: int) -> void:
    var inverse := model.global_transform.affine_inverse()
    var bounds := AABB()
    var first := true
    for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
        var box_: AABB = (inverse * mesh.global_transform) * mesh.get_aabb()
        bounds = box_ if first else bounds.merge(box_)
        first = false
    if bounds.size.y > .05:
        var f := float(AVATAR_HEIGHTS[index]) / bounds.size.y
        model.scale = Vector3.ONE*f
        model.position.y = -bounds.position.y*f

func select_avatar(index: int) -> void:
    selected_avatar = posmod(index, AVATAR_NAMES.size())
    build_avatar(selected_avatar)
    if not is_instance_valid(avatar_pool[selected_avatar]): return
    if active_skin == avatar_pool[selected_avatar] and active_skin.visible: return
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
    gait_ready = is_instance_valid(active_anim) and active_anim.has_animation(&"garage_motion/CrouchWalk")
    jump_stage=0
    jump_clock=0.0
    active_skin.rotation.y = 0.0
    active_skin.process_mode = Node.PROCESS_MODE_INHERIT
    active_skin.show()
    preview_pivot.rotation.y = -.12
    active_clip = StringName()
    play_avatar_clip(&"Idle")

func install_native_motion(player_anim: AnimationPlayer, avatar_index: int) -> void:
    # Web and unbundled public checkouts keep using their original animation library.
    if not is_instance_valid(native_shell) or not is_instance_valid(player_anim):
        return
    var name_ := String(AVATAR_PATHS[avatar_index]).get_file().get_basename()
    if not native_motion_cache.has(name_):
        var path := "res://native_motion/" + name_ + ".res"
        native_motion_cache[name_] = load(path) as AnimationLibrary if ResourceLoader.exists(path) else null
    if native_motion_cache[name_] != null and not player_anim.has_animation_library(&"garage_motion"):
        player_anim.add_animation_library(&"garage_motion",native_motion_cache[name_])


func _motion_clip(player_anim: AnimationPlayer, clip: StringName) -> StringName:
    var candidate := StringName("garage_motion/" + String(clip))
    if player_anim.has_animation(candidate): return candidate
    return &"Walk" if clip in [&"Run",&"CrouchWalk"] else (&"Idle" if clip==&"CrouchIdle" else clip)


func _gait_rate(anim: AnimationPlayer, clip: StringName, model: Node3D, speed: float) -> float:
    if clip not in [&"garage_motion/Walk",&"garage_motion/Run",&"garage_motion/CrouchWalk"]: return 1.0
    var authored := float(anim.get_animation(clip).get_meta("gait_speed",1.5))*absf(model.scale.y)
    return clampf(speed/maxf(authored,.25),.36,1.90)

func _gait_state(speed: float, crouch: float, sprinting: bool) -> StringName:
    if speed<.16: return &"CrouchIdle" if crouch>.48 else &"Idle"
    if crouch>.48: return &"CrouchWalk"
    return &"Run" if sprinting and speed>1.68 else &"Walk"

static func _play_motion_transition(anim: AnimationPlayer, clip: StringName, blend: float) -> void:
    var old := anim.current_animation
    var previous: Animation = anim.get_animation(old) if not old.is_empty() and anim.has_animation(old) else null
    var time := anim.current_animation_position if previous != null else 0.0
    var next := anim.get_animation(clip)
    anim.play(clip,blend)
    if previous==null or not previous.has_meta("gait_contacts") or not next.has_meta("gait_contacts"): return
    var old_contacts: PackedFloat32Array=previous.get_meta("gait_contacts")
    var next_contacts: PackedFloat32Array=next.get_meta("gait_contacts")
    var side := -1
    var since := INF
    for i in range(2):
        if old_contacts[i]<0.0 or next_contacts[i]<0.0: continue
        var age:=fposmod(time-old_contacts[i],previous.length)
        if age<since:
            since=age
            side=i
    if side>=0:
        anim.seek(fposmod(next_contacts[side]+since*next.length/previous.length,next.length),false)

func play_avatar_clip(clip: StringName, ground_speed: float = 0.0) -> void:
    if not is_instance_valid(active_anim): return
    var resolved:=_motion_clip(active_anim,clip)
    var blend:=.21 if clip in [&"Idle",&"CrouchIdle"] else .15
    if gait_ready and (String(resolved).contains("Crouch") != String(active_clip).contains("Crouch")): blend=.23
    if resolved!=active_clip and active_anim.has_animation(resolved):
        active_clip=resolved
        if String(clip).begins_with("Jump"):
            blend=.065
        else:
            active_anim.get_animation(resolved).loop_mode=Animation.LOOP_LINEAR
        _play_motion_transition(active_anim,resolved,blend)
    if gait_ready:
        active_anim.speed_scale=_gait_rate(active_anim,resolved,active_skin,ground_speed)
        return
    active_anim.speed_scale=1.20 if resolved==&"garage_motion/Walk" else (1.15 if resolved==&"garage_motion/Run" else (.72 if clip==&"CrouchWalk" else 1.0))

func finish_character_picker() -> void:
    if not choosing or not is_instance_valid(active_skin):
        return
    choosing = false
    set_display_cars_visible(true)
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
    if motion_ready: motion.reset_view(pitch,yaw,crouch_ratio)
    active_skin.visible = third_person
    update_perspective(0.0)

static func _jump_motion(stage: int) -> StringName:
    return [&"Idle",&"JumpPrep",&"JumpAir",&"JumpLand"][stage]

func update_perspective(delta: float) -> void:
    if not third_person:
        view.position = Vector3(0,1.58,0)
        view.rotation = Vector3(pitch,yaw,0)
        return
    var orbit := Vector3(.40,0.0,2.55).rotated(Vector3.UP,yaw)
    orbit.y = .50 - sin(pitch)*1.24
    var anchor := player.position + Vector3(0,1.43-(.36*crouch_ratio if gait_ready else 0.0),0)
    var query := PhysicsRayQueryParameters3D.create(anchor,anchor+orbit,1,[player.get_rid()])
    var hit := get_world_3d().direct_space_state.intersect_ray(query)
    var camera_pos := anchor + orbit
    if not hit.is_empty():
        camera_pos = hit.position - orbit.normalized()*.16
    view.global_position = camera_pos
    view.look_at(anchor + Vector3(0,sin(pitch)*.39,0))
    if is_instance_valid(active_skin):
        active_skin.visible = camera_pos.distance_to(anchor) >= 1.02
        if gait_ready:
            var speed := gait_velocity.length()
            var target_yaw := atan2(gait_velocity.x,gait_velocity.z) if speed>.19 else yaw+PI
            if jump_stage>0: target_yaw=jump_facing
            active_skin.rotation.y = lerp_angle(active_skin.rotation.y,target_yaw,1.0-exp(-delta*16.0)) if delta>0 else target_yaw
            play_avatar_clip(_jump_motion(jump_stage) if jump_stage>0 else _gait_state(speed,crouch_ratio,gait_sprint),speed)
            return
        active_skin.rotation.y = lerp_angle(active_skin.rotation.y,yaw+PI,minf(delta*13.0,1.0)) if delta > 0.0 else yaw+PI
        var moving := Vector2(player.velocity.x,player.velocity.z).length()>.28
        var crouched := crouch_ratio>.36 and is_instance_valid(native_shell)
        if not moving:
            play_avatar_clip(&"CrouchIdle" if crouched else &"Idle")
        elif crouched:
            play_avatar_clip(&"CrouchWalk")
        else:
            play_avatar_clip(&"Run" if held("sprint") and is_instance_valid(native_shell) else &"Walk")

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

func build_native_landscape() -> void:
    # Solid game geometry replaces the old panoramic fake terrain.
    var dirt:=simple(Color("#625846"),.99,0.0)
    box("Dış arazi",Vector3(-8,-.27,-3),Vector3(220,.26,220),dirt)
    var road:=orm("DrainIron",Vector3(.8,7.0,1),.17,Color("#373638"))
    road.metallic=0.0
    road.roughness=.94
    box("Galeri önündeki asfalt",Vector3(-11.5,-.10,0),Vector3(5.6,.12,158),road)
    var paint:=simple(Color("#b5a67b"),.96)
    for z in range(-32,37,8):
        box("Yol şeridi",Vector3(-11.5,-.036,float(z)),Vector3(.096,.008,2.9),paint)
    var hills:=SurfaceTool.new()
    hills.begin(Mesh.PRIMITIVE_TRIANGLES)
    for n in range(3):
        for k in range(12):
            var z0:=-115.0+float(k)*18.0
            var z1:=z0+18.0
            var inner:=-31.0-float(n)*22.0
            var a:=Vector3(inner,-.14,z0)
            var b:=Vector3(inner,-.14,z1)
            var c:=Vector3(inner-14.0,4.0+sin(float(k)*1.07+float(n))*3.1+float(n)*1.2,z0)
            var d:=Vector3(inner-14.0,4.0+sin(float(k+1)*1.07+float(n))*3.1+float(n)*1.2,z1)
            var e:=Vector3(inner-22.0,-.14,z0)
            var f:=Vector3(inner-22.0,-.14,z1)
            for v in [a,b,c,c,b,d,c,d,e,e,d,f]: hills.add_vertex(v)
    hills.generate_normals()
    var ridge:=MeshInstance3D.new()
    ridge.name="Gerçek dış arazi sırtları"
    ridge.mesh=hills.commit()
    var gravel:=simple(Color("#6a6757"),1.0)
    gravel.cull_mode=BaseMaterial3D.CULL_DISABLED
    ridge.material_override=gravel
    ridge.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(ridge)

func tick_native_traffic(delta:float) -> void:
    if traffic_density<=0 or native_lan_playing or not is_instance_valid(display_catalog): return
    traffic_clock+=delta
    for car in traffic_cars:
        if not car.visible: continue
        var direction:=float(car.get_meta("direction",1.0))
        car.position.z+=delta*direction*7.8
        if absf(car.position.z)>43.0: car.hide()
    if traffic_clock<traffic_next: return
    traffic_next=traffic_clock+lerpf(41.0,9.0,float(traffic_density)/100.0)
    var car:Node3D=null
    for candidate in traffic_cars:
        if not candidate.visible: car=candidate;break
    if not is_instance_valid(car) and traffic_cars.size()<2:
        car=display_catalog.spawn(posmod(traffic_round,3),Vector3.ZERO) as Node3D
        if car==null: return
        traffic_cars.append(car)
        for mesh:MeshInstance3D in car.find_children("*","MeshInstance3D",true,false):
            mesh.layers=2
            mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    if not is_instance_valid(car): return
    traffic_round+=1
    var sign_:=1.0 if traffic_round%2==0 else -1.0
    car.set_meta("direction",sign_)
    car.position=Vector3(-11.5+1.34*sign_,-.04,-42.0*sign_)
    car.rotation.y=0.0 if sign_>0.0 else PI
    car.show()

func setup_display_cars() -> void:
    var script := load("res://car_display.gd") as Script if ResourceLoader.exists("res://car_display.gd") else null
    if script == null:
        return
    display_catalog = script.new()
    add_child(display_catalog)
    for i in range(CAR_IDS.size()):
        var c := CharacterBody3D.new()
        c.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
        c.position = CAR_POS[i]
        add_child(c)
        var collider := CollisionShape3D.new()
        var shape := BoxShape3D.new()
        shape.size = Vector3(1.58,1.24,3.74)
        collider.shape = shape
        collider.position.y = .68
        c.add_child(collider)
        c.rotation_degrees.y = CAR_YAW[i]
        car_bodies[CAR_IDS[i]] = c
    set_display_cars_visible(false)

func ensure_car_visual(id: String) -> void:
    if loaded_car_models.has(id) or not is_instance_valid(display_catalog): return
    var c := car_bodies[id] as Node3D
    var model := display_catalog.call("spawn",CAR_IDS.find(id),Vector3.ZERO,0.0) as Node3D
    if model == null: return
    model.reparent(c,false)
    mark_moveable_meshes(c)
    loaded_car_models[id] = true

func setup_front_camera() -> void:
    front_camera = Camera3D.new()
    front_camera.fov = 61
    front_camera.far = 44
    add_child(front_camera)
    front_camera.position = Vector3(-2.2,1.65,4.8)
    front_camera.look_at(Vector3(.75,.75,-.5))

func show_front() -> void:
    menu_mode = true
    game_pause = true
    clear_look_input()
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    touch_move = Vector2.ZERO
    choosing = false
    set_display_cars_visible(false)
    if is_instance_valid(character_ui): character_ui.hide()
    if is_instance_valid(preview_light): preview_light.hide()
    if is_instance_valid(active_skin): active_skin.hide()
    leave_office()
    play_controls.hide()
    front_camera.make_current()

func link(type: String, payload: Dictionary = {}) -> void:
    if managed:
        payload["type"] = type
        JavaScriptBridge.eval("window.garajSend("+JSON.stringify(payload)+")")
    elif is_instance_valid(native_shell) and scene_prepared:
        match type:
            "inspect","inventory":
                if native_lan_playing: return
                apply_message({"type":"pause"})
                play_controls.hide()
                get_viewport().disable_3d = true
                native_shell.open_my_cars(String(payload.get("car_id","")))
            "office-request":
                if not native_lan_playing: native_enter_office()
            "office-focused":
                native_open_office()
            "drive-request":
                if not native_lan_playing: start_drive(String(payload.get("car_id","")))
            "save": native_save_snapshot()

func poll_link() -> void:
    var raw: Variant = JavaScriptBridge.eval("window.garajDrain()")
    if not raw is String:
        return
    var messages: Variant = JSON.parse_string(raw)
    if not messages is Array:
        return
    for m in messages:
        if m is Dictionary: apply_message(m)

func apply_message(m: Dictionary) -> void:
    match String(m.get("type","")):
        "settings": apply_game_settings(m.get("settings",{}))
        "look-capture": clear_look_input(bool(m.get("locked",false)) and not game_pause and not menu_mode)
        "menu": show_front()
        "preview":
            menu_mode = false
            var target_avatar := clampi(int(m.get("avatar",0)),0,3)
            if not is_instance_valid(character_ui): start_character_picker(target_avatar)
            elif not choosing: open_character_picker()
            select_avatar(target_avatar)
            RenderingServer.render_loop_enabled = true
        "rotate":
            if choosing: preview_pivot.rotate_y(float(m.get("direction",1))*.28)
        "play":
            var source: Dictionary = m.get("state",{})
            game_online = bool(m.get("multiplayer",false))
            menu_mode = false
            var target_avatar := clampi(int(source.get("avatar",0)),0,3)
            if not is_instance_valid(character_ui): start_character_picker(target_avatar)
            elif not choosing: open_character_picker()
            select_avatar(target_avatar)
            finish_character_picker()
            clear_look_input()
            if bool(m.get("reset",false)):
                if not current_driver_car.is_empty(): end_drive()
                set_angle(0)
                if source.has("x") and source.has("z"):
                    player.position = Vector3(clampf(float(source.x),-15.5,14),.02,clampf(float(source.z),-19,5.0))
                    yaw = wrapf(float(source.get("yaw",0)),-PI,PI)
                    pitch = clampf(float(source.get("pitch",0)),-1.46,1.26)
                    if motion_ready: motion.reset_view(pitch,yaw,0.0)
                    update_perspective(0)
                if not game_online:
                    var vehicle_positions: Dictionary = source.get("vehicles",{})
                    for i in range(CAR_IDS.size()):
                        var id: String = CAR_IDS[i]
                        if not car_bodies.has(id): continue
                        var fallback: Vector3 = CAR_POS[i]
                        var v: Dictionary = vehicle_positions.get(id,{})
                        car_bodies[id].position = Vector3(float(v.get("x",fallback.x)),0,float(v.get("z",fallback.z)))
                        car_bodies[id].rotation.y = float(v.get("yaw",deg_to_rad(CAR_YAW[i])))
            play_time = maxf(0,float(source.get("play_seconds",0)))
            game_pause = false
            player_started = true
            set_owned_cars(source.get("owned",[]))
            RenderingServer.render_loop_enabled = true
        "office-focus": focus_office()
        "office-leave": leave_office()
        "office-suspend-render":
            if office_active: RenderingServer.render_loop_enabled = false
        "office-decor": apply_office_decor(m.get("decor",{}))
        "office-busy": office_busy_until = Time.get_ticks_msec()+1800
        "pause":
            game_pause = true
            clear_look_input()
            Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        "resume":
            if player_started:
                game_pause = false
                menu_mode = false
                play_controls.show()
                view.make_current()
        "economy": set_owned_cars(m.get("economy",{}).get("owned",[]))
        "drive-granted": start_drive(String(m.get("car_id","")))
        "room": sync_room(m.get("room",null),String(m.get("user_id","")))
        "peer": read_peer(m.get("pose",{}))
        "online-event": read_online_event(m.get("event",{}))

func parse_key(code: String) -> int:
    if code.begins_with("Key") and code.length() == 4: return code.unicode_at(3)
    if code.begins_with("Digit") and code.length() == 6: return code.unicode_at(5)
    return int({"Space":KEY_SPACE,"Escape":KEY_ESCAPE,"ShiftLeft":KEY_SHIFT,"ShiftRight":KEY_SHIFT,
        "ArrowUp":KEY_UP,"ArrowDown":KEY_DOWN,"ArrowLeft":KEY_LEFT,"ArrowRight":KEY_RIGHT,
        "Tab":KEY_TAB,"Enter":KEY_ENTER,"ControlLeft":KEY_CTRL,"ControlRight":KEY_CTRL,
        "Backspace":KEY_BACKSPACE,"Period":KEY_PERIOD,"Comma":KEY_COMMA,
        "Minus":KEY_MINUS,"Equal":KEY_EQUAL}.get(code,0))

func held(action: String) -> bool:
    return Input.is_physical_key_pressed(int(keys.get(action,0)))

func apply_game_settings(s: Dictionary) -> void:
    cam_sensitivity = clampf(float(s.get("sensitivity",1.0)),.2,3.0)
    game_fov = clampf(float(s.get("fov",70.0)),55.0,105.0)
    show_tutorial = bool(s.get("tutorial",true))
    compact.visible = show_tutorial
    if is_instance_valid(touch_hint): touch_hint.visible = show_tutorial
    Engine.max_fps = clampi(int(s.get("fpsLimit",0)),0,144)
    max_view = clampf(float(s.get("viewDistance",80)),25,100)
    view.far = max_view
    if is_instance_valid(native_shell):
        traffic_density=clampi(int(s.get("traffic",50)),0,100)
        if traffic_density==0:
            for traffic_car in traffic_cars: traffic_car.hide()
    shadow_quality = String(s.get("shadowQuality","medium"))
    shadow_reach = clampf(float(s.get("shadowDistance",22)),8.0,38.0)
    dynamic_shadows = bool(s.get("dynamicShadows",false))
    outdoor_sun_level = clampf(float(s.get("sunStrength",78))/100.0,0.0,1.0)
    reflection_quality = String(s.get("reflectionQuality","local"))
    floor_gloss = clampf(float(s.get("floorGloss",70))/100.0,0.0,1.0)
    set_lighting_period(s.get("lightingPeriod","day") != "night")
    configure_shadow_budget()
    var height := float(String(s.get("resolution","auto")).get_slice("x",1)) if String(s.get("resolution","auto")).contains("x") else 0.0
    base_scale = clampf(height/maxf(320.0,get_viewport().get_visible_rect().size.y),.62,1.32) if height > 0 else 1.0
    var filters := {"low":BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS,"medium":BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS,"high":BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC}
    texture_filter = int(filters.get(s.get("textureQuality","high"),BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC))
    for mesh: MeshInstance3D in find_children("*","MeshInstance3D",true,false):
        if mesh.material_override is BaseMaterial3D:
            mesh.material_override.texture_filter = texture_filter
    var controls: Dictionary = s.get("controls",{})
    for action in keys.keys():
        var mapped := parse_key(String(controls.get(action,"")))
        if mapped != 0: keys[action] = mapped
    apply_quality(s.get("quality") != "low")
    adjust_camera_fov()
    if motion_ready: motion.apply_settings(s)

func nearest_car() -> String:
    var best := 3.3
    var found := ""
    for k: String in car_bodies:
        var c: Node3D = car_bodies[k]
        if not c.visible: continue
        var distance := c.position.distance_to(player.position)
        if distance < best:
            best = distance
            found = k
    return found

func inspect_nearest() -> void:
    if wants_office():
        link("office-request",{"pose":pose_data()})
        return
    var id := nearest_car()
    if id.is_empty():
        if not is_instance_valid(native_shell): link("inventory")
    else: link("inspect",{"car_id":id})

func request_drive() -> void:
    if not current_driver_car.is_empty(): end_drive(); return
    var id := nearest_car()
    if not id.is_empty(): link("drive-request",{"car_id":id})

func start_drive(id: String) -> void:
    if not car_bodies.has(id) or not car_bodies[id].visible or not current_driver_car.is_empty(): return
    current_driver_car = id
    car_speed = 0
    if is_instance_valid(active_skin): active_skin.hide()
    link("cue",{"name":"vehicle-start"})

func end_drive() -> void:
    if not car_bodies.has(current_driver_car): return
    var c: Node3D = car_bodies[current_driver_car]
    var id := current_driver_car
    current_driver_car = ""
    player.position = c.position + c.basis.x*1.34 + Vector3.UP*.05
    yaw = c.rotation.y
    if motion_ready: motion.reset_view(pitch,yaw,crouch_ratio)
    update_perspective(0.0)
    link("drive-exit",{"car_id":id})
    link("cue",{"name":"vehicle-stop"})

func move_car(delta: float) -> void:
    var c: CharacterBody3D = car_bodies[current_driver_car]
    var throttle := float(held("forward")) - float(held("back")) - touch_move.y
    var steer := float(held("left")) - float(held("right")) - touch_move.x
    var target := clampf(throttle,-1,1)*(5.8 if throttle>=0 else 2.6)
    car_speed = move_toward(car_speed,target,(13.0 if held("brake") else 4.9)*delta)
    if held("brake"): car_speed = move_toward(car_speed,0.0,13.0*delta)
    c.rotation.y = wrapf(c.rotation.y + steer*clampf(absf(car_speed)*.35,0,1.5)*delta*signf(car_speed),-PI,PI)
    c.velocity = -c.basis.z*car_speed
    c.move_and_slide()
    if c.get_slide_collision_count()>0: car_speed *= .42
    player.position = c.position + c.basis.x*1.28 + Vector3.UP*.16
    var anchor := c.position + Vector3(0,.98,0)
    var orbit := c.basis.z*4.6 + Vector3(0,1.5,0)
    var ray := PhysicsRayQueryParameters3D.create(anchor,anchor+orbit,1,[player.get_rid(),c.get_rid()])
    var hit := get_world_3d().direct_space_state.intersect_ray(ray)
    view.global_position = anchor+orbit if hit.is_empty() else hit.position-orbit.normalized()*.22
    view.look_at(anchor-c.basis.z*.65)

func pose_data() -> Dictionary:
    var anim_name := "idle" if Vector2(player.velocity.x,player.velocity.z).length() < .45 else ("run" if held("sprint") else "walk")
    if gait_ready:
        var state := _gait_state(gait_velocity.length(),crouch_ratio,gait_sprint)
        anim_name = "idle" if state in [&"Idle",&"CrouchIdle"] else ("run" if state==&"Run" else "walk")
    return {"x":player.position.x,"y":player.position.y,"z":player.position.z,"yaw":wrapf(yaw,-PI,PI),
        "avatar":selected_avatar,"crouch":crouch_ratio,"grounded":player.is_on_floor(),
        "animation":anim_name}

func save_state() -> Dictionary:
    var out := pose_data()
    out["pitch"] = pitch
    out["play_seconds"] = int(play_time)
    var cars := {}
    for id: String in car_bodies:
        var c: Node3D = car_bodies[id]
        cars[id] = {"x":c.position.x,"z":c.position.z,"yaw":c.rotation.y}
    out["vehicles"] = cars
    out["visible_cars"] = car_bodies.values().filter(func(car): return car.visible).size()
    out["lighting_period"] = "day" if warm else "night"
    out["shadow_mode"] = shadow_quality
    out["reflect_mode"] = reflection_quality
    return out

func sync_room(room: Variant, uid: String) -> void:
    my_id = uid
    var next := String(room.get("id","")) if room is Dictionary else ""
    if next != room_id:
        for p: String in peers.keys(): peers[p].queue_free()
        peers.clear();peer_anim.clear();peer_goal.clear();vehicle_goal.clear()
        room_id = next
    if not room is Dictionary:
        set_office_user("")
        return
    set_office_user(String(room.get("office_user_id","")))
    set_owned_cars(room.get("state",{}).get("cars",[]))
    var allowed := {}
    for m in room.get("members",[]):
        if m.get("connected",true): allowed[String(m.get("id",""))] = true
    for p: String in peers.keys():
        if not allowed.has(p):
            peers[p].queue_free()
            peers.erase(p);peer_anim.erase(p);peer_goal.erase(p)
    for pose in room.get("poses",[]): read_peer(pose)
    for vehicle in room.get("vehicles",[]): read_online_event(vehicle)

func read_peer(pose: Dictionary) -> void:
    var id := String(pose.get("user_id",""))
    if id.is_empty() or id == my_id or pose.size()<4 or not pose.has("x"): return
    var point := Vector3(float(pose.x),float(pose.y),float(pose.z))
    if not peers.has(id):
        var av := clampi(int(pose.get("avatar",0)),0,3)
        var packed := avatar_resource(av)
        if packed == null: return
        var skin := packed.instantiate() as Node3D
        add_child(skin)
        skin.position = point
        mark_moveable_meshes(skin)
        if is_instance_valid(native_shell):
            fit_avatar_height(skin,av)
            skin.set_meta("gait_floor_offset",skin.position.y)
            skin.position=point+Vector3.UP*float(skin.get_meta("gait_floor_offset"))
        install_stance(skin)
        peers[id]=skin
        var animators := skin.find_children("*","AnimationPlayer",true,false)
        if not animators.is_empty():
            peer_anim[id]=animators[0]
            install_native_motion(peer_anim[id],av)
    peer_goal[id] = {"pos":point,"yaw":float(pose.yaw)+PI,"crouch":clampf(float(pose.get("crouch",0)),0,1),"walk":String(pose.get("animation","")) in ["walk","run"],"run":pose.get("animation")=="run"}

func read_online_event(event: Dictionary) -> void:
    var k := String(event.get("type",""))
    var id := String(event.get("car_id",""))
    var who := String(event.get("user_id",""))
    if k == "office":
        set_office_user(who)
    elif k == "vehicle_enter" and who == my_id:
        start_drive(id)
    elif k == "vehicle_pose" and who != my_id and car_bodies.has(id):
        vehicle_goal[id] = event

func set_office_user(id: String) -> void:
    office_user = id
    if office_screen_mat != null:
        office_screen_mat.emission_energy_multiplier = .42 if id.is_empty() else .95

func _remote_jump(peer: Node3D, goal: Dictionary, delta: float) -> int:
    var target_y: float=goal.pos.y
    var floor_y := float(peer.get_meta("gait_floor_y",target_y))
    var phase := int(peer.get_meta("gait_jump",0))
    var left := maxf(0.0,float(peer.get_meta("gait_jump_left",0.0))-delta)
    if target_y-floor_y>.12:
        phase=2
    elif phase==2 and peer.position.y-float(peer.get_meta("gait_floor_offset",0.0))-floor_y<.12:
        phase=3
        left=.215
    elif phase==3 and left<=0.0:
        phase=0
    if phase==0:
        floor_y=lerpf(floor_y,target_y,1.0-exp(-delta*6.0))
    peer.set_meta("gait_floor_y",floor_y)
    peer.set_meta("gait_jump",phase)
    peer.set_meta("gait_jump_left",left)
    return phase

func render_peers(delta: float) -> void:
    for id: String in peer_goal:
        var goal: Dictionary = peer_goal[id]
        var peer: Node3D = peers[id]
        var old := peer.position
        var target: Vector3=goal.pos+Vector3.UP*float(peer.get_meta("gait_floor_offset",0.0))
        peer.position = peer.position.lerp(target,clampf(delta*12,0,1))
        if peer_anim.has(id) and peer_anim[id].has_animation(&"garage_motion/CrouchWalk"):
            var gait_anim: AnimationPlayer=peer_anim[id]
            var step := (peer.position-old)*Vector3(1,0,1)
            var raw_speed := minf(step.length()/maxf(.001,delta),4.0)
            var speed := lerpf(float(peer.get_meta("gait_speed",0.0)),raw_speed,1.0-exp(-delta*10.0))
            peer.set_meta("gait_speed",speed)
            var facing := atan2(step.x,step.z) if goal.walk and raw_speed>.16 else float(goal.yaw)
            peer.rotation.y=lerp_angle(peer.rotation.y,facing,1.0-exp(-delta*16.0))
            var request := _gait_state(speed if goal.walk else 0.0,float(goal.crouch),goal.run)
            var air := _remote_jump(peer,goal,delta) if gait_anim.has_animation(&"garage_motion/JumpAir") else 0
            var gait_clip := _motion_clip(gait_anim,_jump_motion(air) if air>0 else request)
            if gait_anim.assigned_animation!=gait_clip: _play_motion_transition(gait_anim,gait_clip,.09 if air>0 else .16)
            gait_anim.speed_scale=_gait_rate(gait_anim,gait_clip,peer,speed)
            stance_ratio(peer,.46 if id == office_user else 0.0,clampf(delta*12,0,1))
            continue
        peer.rotation.y = lerp_angle(peer.rotation.y,float(goal.yaw),clampf(delta*12,0,1))
        stance_ratio(peer,.46 if id == office_user else float(goal.crouch),clampf(delta*12,0,1))
        if peer_anim.has(id):
            var anim: AnimationPlayer = peer_anim[id]
            var crouched := float(goal.crouch)>.36 and is_instance_valid(native_shell)
            var requested := (&"CrouchWalk" if crouched else (&"Run" if goal.run else &"Walk")) if goal.walk else (&"CrouchIdle" if crouched else &"Idle")
            var clip := _motion_clip(anim,requested)
            if anim.current_animation != clip and anim.has_animation(clip):
                anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
                anim.play(clip,.21 if not goal.walk else .15)
            anim.speed_scale=1.20 if clip==&"garage_motion/Walk" else (1.15 if clip==&"garage_motion/Run" else (1.35 if goal.run else (.70 if float(goal.crouch)>.5 else 1.0)))
    for id: String in vehicle_goal:
        if id == current_driver_car: continue
        var g: Dictionary = vehicle_goal[id]
        var c: Node3D = car_bodies[id]
        c.position = c.position.lerp(Vector3(float(g.x),float(g.y),float(g.z)),clampf(delta*11,0,1))
        c.rotation.y = lerp_angle(c.rotation.y,float(g.yaw),clampf(delta*11,0,1))


func install_stance(avatar: Node3D) -> void:
    var rigs := avatar.find_children("*","Skeleton3D",true,false)
    if rigs.is_empty(): return
    var modifier: SkeletonModifier3D = STANCE.new()
    modifier.name = "LocalAndRemoteStance"
    rigs[0].add_child(modifier)
    avatar.set_meta("stance_ref",modifier)

func stance_ratio(avatar: Node3D, ratio: float, weight: float = 1.0) -> void:
    var modifier: Variant = avatar.get_meta("stance_ref",null)
    if is_instance_valid(modifier): modifier.ratio = lerpf(modifier.ratio,ratio,weight)
