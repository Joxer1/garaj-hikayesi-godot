extends Node
## Windows lobby. TLS WebSocket for invite-code internet rooms.
signal match_started(room: Dictionary, local_id: String)
signal pose_received(pose: Dictionary)
signal roster_updated(room: Dictionary, local_id: String)
signal disconnected

const LIMIT := 8
const FRAME_CADENCE := 70
const PACKET_LIMIT := 12288
var _online: WebSocketPeer
var _invite: Button
var _online_last_pose: Dictionary = {}
var _online_last_tick := 0
var _host := false
var _started := false
var _room_name := ""
var _room_id := ""
var _nickname := ""
var _local_id := 0
var _capacity := LIMIT
var _members: Dictionary = {}
var _poses: Dictionary = {}
var _next_send := 0
var _deadline := 0
var _status := ""
var _view: VBoxContainer
var _status_label: Label
var _roster: Label
var _start_btn: Button
var _leave_btn: Button
var _host_btn: Button
var _join_btn: Button

func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS

func active() -> bool:
    return _online != null

func in_match() -> bool:
    return active() and _started

func _valid_name(value: Variant, max_length: int) -> String:
    if not value is String:
        return ""
    var clean := String(value).strip_edges()
    if clean.length() < 2 or clean.length() > max_length:
        return ""
    for i in clean.length():
        var c := clean.unicode_at(i)
        if c < 32 or (c >= 127 and c <= 159) or (c >= 8234 and c <= 8238) or (c >= 8294 and c <= 8297):
            return ""
    return clean

func _online_url() -> String:
    var value := String(ProjectSettings.get_setting("garaj/online/relay_url", "")).strip_edges().trim_suffix("/")
    if OS.has_feature("editor") and value.begins_with("ws://127.0.0.1:"):
        return value
    return value if value.begins_with("wss://") else ""

func connect_online(username: String, input: String, capacity: int, creating: bool) -> Error:
    if active():
        return ERR_ALREADY_IN_USE
    var name_ok := _valid_name(username, 24)
    var entry := _valid_name(input, 32) if creating else input.strip_edges().to_upper().replace("-", "").replace(" ", "")
    if name_ok.is_empty() or entry.is_empty() or (not creating and not valid_room_code(entry)):
        _set_status("Oyuncu adını ve geçerli oda %s yaz." % ("adını" if creating else "kodunu"))
        return ERR_INVALID_PARAMETER
    var endpoint := _online_url()
    if endpoint.is_empty():
        _set_status("İnternet sunucusu kullanılamıyor. Güncellemeleri kontrol edip tekrar dene.")
        return ERR_UNCONFIGURED
    var path := "/v1/create?name=%s&title=%s&capacity=%d" % [name_ok.uri_encode(),entry.uri_encode(),clampi(capacity,2,LIMIT)] if creating else "/v1/join/%s?name=%s" % [entry,name_ok.uri_encode()]
    var socket := WebSocketPeer.new()
    socket.inbound_buffer_size = 64 * 1024
    socket.outbound_buffer_size = 16 * 1024
    socket.max_queued_packets = 32
    var err := socket.connect_to_url(endpoint + path)
    if err != OK:
        _set_status("İnternet sunucusuna bağlanılamadı.")
        return err
    _online = socket
    _nickname = name_ok
    _host = creating
    _deadline = Time.get_ticks_msec() + 22000
    _set_status("İnternet odasına bağlanılıyor…")
    return OK

static func valid_room_code(code: String) -> bool:
    if code.length() != 12:
        return false
    for c in code:
        if c not in "0123456789ABCDEF":
            return false
    return true

func _process_online() -> void:
    _online.poll()
    var count := 0
    while _online != null and _online.get_available_packet_count() > 0 and count < 32:
        count += 1
        var bytes := _online.get_packet()
        if bytes.size() > PACKET_LIMIT:
            leave("Oda verisi geçersiz.")
            return
        var packet: Variant = JSON.parse_string(bytes.get_string_from_utf8())
        if not packet is Dictionary:
            continue
        if packet.get("kind") == "error":
            leave(String(packet.get("message", "İnternet odasına bağlanılamadı.")).left(160))
            return
        if packet.get("kind") == "room":
            var room: Variant = packet.get("room")
            if not room is Dictionary or not valid_room_code(String(room.get("id", ""))):
                continue
            var assigned: Variant = packet.get("id")
            if not (assigned is float or assigned is int) or int(assigned) < 1 or int(assigned) > LIMIT:
                continue
            if _local_id != 0 and _local_id != int(assigned):
                continue
            _local_id = int(assigned)
            _host = _local_id == 1
            _apply_room(room)
        if packet.get("kind") == "pose" and _started:
            var raw: Variant = packet.get("pose")
            if raw is Dictionary and raw.get("user_id") is String and raw.user_id.is_valid_int():
                var id := int(raw.user_id)
                if id != _local_id and _members.has(id):
                    var cleaned := _clean_pose(raw,id)
                    if not cleaned.is_empty():
                        _accept_pose(cleaned,id)
    if _online != null and (_online.get_ready_state() == WebSocketPeer.STATE_CLOSED or (_deadline > 0 and Time.get_ticks_msec() > _deadline)):
        var reason := _online.get_close_reason().strip_edges().left(125)
        leave(reason if not reason.is_empty() else "İnternet bağlantısı kapandı. Oda koduyla tekrar deneyebilirsin.")

func leave(reason: String = "Odadan ayrıldın.") -> void:
    var existed := active()
    if _online != null:
        _online.close()
    _online = null
    _online_last_pose.clear()
    _online_last_tick = 0
    _host = false
    _started = false
    _room_name = ""
    _room_id = ""
    _local_id = 0
    _deadline = 0
    _next_send = 0
    _members.clear()
    _poses.clear()
    _set_status(reason)
    _emit_roster()
    if existed:
        disconnected.emit()

func _exit_tree() -> void:
    if _online != null:
        _online.close()

func _process(_delta: float) -> void:
    if _online != null:
        _process_online()

func start_match() -> void:
    if active() and _host and not _started:
        _online.send_text(JSON.stringify({"kind":"start"}))

func _room() -> Dictionary:
    var members := []
    for id in _members.keys():
        members.append({"id":str(id),"name":_members[id],"connected":true})
    return {"id":_room_id,"name":_room_name,"members":members,"poses":_poses.values(),"state":{"cars":[]},"vehicles":[],"started":_started,"capacity":_capacity,"host_id":"1","mode":"Ortak galeri","map":"Galeri"}

func _apply_room(room: Dictionary) -> void:
    var rid := _valid_name(room.get("id"),64)
    var rname := _valid_name(room.get("name"),32)
    var members: Variant = room.get("members")
    if rid.is_empty() or rname.is_empty() or not members is Array or members.size() > LIMIT:
        return
    var fresh := {}
    for entry in members:
        if not entry is Dictionary or not entry.get("id") is String or not entry["id"].is_valid_int():
            return
        var label := _valid_name(entry.get("name"),24)
        if label.is_empty():
            return
        fresh[int(entry["id"])] = label
    if not fresh.has(_local_id) or not fresh.has(1):
        return
    _members = fresh
    for id in _poses.keys():
        if not _members.has(id):
            _poses.erase(id)
    _room_id = rid
    _room_name = rname
    var capacity: Variant = room.get("capacity",LIMIT)
    _capacity = clampi(int(capacity),2,LIMIT) if capacity is float or capacity is int else LIMIT
    _deadline = 0
    var before := _started
    _started = room.get("started",false) == true
    var poses: Variant = room.get("poses")
    if poses is Array:
        for raw in poses:
            if raw is Dictionary and raw.get("user_id","") is String and raw["user_id"].is_valid_int():
                var id := int(raw["user_id"])
                var pose := _clean_pose(raw,id)
                if _members.has(id) and not pose.is_empty():
                    _poses[id] = pose
    _set_status("Oyun başladı." if _started else "Oda kodu: %s  •  %s" % [_room_id, "Kodu arkadaşlarınla paylaş." if _host else "Oda sahibinin başlatması bekleniyor."])
    _emit_roster()
    if _started and not before:
        match_started.emit(_room(),str(_local_id))

func _emit_roster() -> void:
    _refresh_ui()
    roster_updated.emit(_room() if active() and not _room_id.is_empty() else {}, str(_local_id) if active() else "")

func _clean_pose(raw: Variant, id: int) -> Dictionary:
    if not raw is Dictionary:
        return {}
    for field in ["x","y","z","yaw"]:
        var v: Variant = raw.get(field)
        if (not v is float and not v is int) or not is_finite(float(v)) or absf(float(v)) > 10000.0:
            return {}
    var crouch: Variant = raw.get("crouch",0.0)
    var avatar: Variant = raw.get("avatar",0)
    var animation: Variant = raw.get("animation","idle")
    return {"user_id":str(id),"x":float(raw.x),"y":float(raw.y),"z":float(raw.z),
        "yaw":wrapf(float(raw.yaw),-PI,PI),
        "crouch":clampf(float(crouch),0.0,1.0) if (crouch is float or crouch is int) and is_finite(float(crouch)) else 0.0,
        "avatar":int(clampf(float(avatar),0.0,3.0)) if (avatar is float or avatar is int) and is_finite(float(avatar)) else 0,
        "animation":animation if animation in ["idle","walk","run"] else "idle"}

func _accept_pose(pose: Dictionary, from: int) -> void:
    _poses[from] = pose
    if from != _local_id:
        pose_received.emit(pose)

func send_pose(pose: Dictionary) -> void:
    if not in_match() or Time.get_ticks_msec() < _next_send:
        return
    _next_send = Time.get_ticks_msec() + FRAME_CADENCE
    var clean := _clean_pose(pose,_local_id)
    if clean.is_empty():
        return
    var now := Time.get_ticks_msec()
    if now - _online_last_tick < 165 or _online.get_current_outbound_buffered_amount() > 4096:
        return
    for field in ["x","y","z","yaw","crouch"]:
        clean[field] = snappedf(float(clean[field]),0.02)
    if clean == _online_last_pose and now - _online_last_tick < 25000:
        return
    if _online.send_text(JSON.stringify({"kind":"pose","pose":clean})) == OK:
        _online_last_pose = clean
        _online_last_tick = now

func build(parent: Control, username: String, default_capacity: int = LIMIT) -> Control:
    _view = VBoxContainer.new()
    _view.add_theme_constant_override("separation",10)
    parent.add_child(_view)
    var shell:=HBoxContainer.new()
    shell.add_theme_constant_override("separation",19)
    _view.add_child(shell)
    var sidebar:=VBoxContainer.new()
    sidebar.custom_minimum_size.x=136
    sidebar.add_theme_constant_override("separation",7)
    shell.add_child(sidebar)
    var main:=VBoxContainer.new()
    main.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    main.add_theme_constant_override("separation",10)
    shell.add_child(main)
    var heading := Label.new()
    heading.text = "İNTERNET ODALARI"
    heading.add_theme_font_size_override("font_size",23)
    main.add_child(heading)
    var note := Label.new()
    note.text = "En fazla 8 oyuncu. Oda kur ve çıkan kodu arkadaşlarınla paylaş."
    note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    main.add_child(note)
    var player_name := LineEdit.new()
    player_name.placeholder_text = "Oyuncu adı"
    player_name.text = _nickname if active() else username
    player_name.max_length = 24
    main.add_child(player_name)
    var columns := HBoxContainer.new()
    columns.add_theme_constant_override("separation",16)
    main.add_child(columns)
    var create := VBoxContainer.new()
    create.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    columns.add_child(create)
    var create_label := Label.new()
    create_label.text = "ODA OLUŞTUR"
    create.add_child(create_label)
    var room_title := LineEdit.new()
    room_title.placeholder_text = "Oda adı"
    room_title.text = "Garaj Odası"
    room_title.max_length = 32
    create.add_child(room_title)
    var count := OptionButton.new()
    for n in range(2,9):
        count.add_item("%s oyuncu" % n,n)
    count.select(clampi(default_capacity,2,LIMIT)-2)
    create.add_child(count)
    _host_btn = Button.new()
    _host_btn.text = "Oda Oluştur"
    _host_btn.pressed.connect(func() -> void:
        connect_online(player_name.text,room_title.text,count.get_selected_id(),true)
    )
    create.add_child(_host_btn)
    var join := VBoxContainer.new()
    join.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    columns.add_child(join)
    var join_label := Label.new()
    join_label.text = "ODAYA KATIL"
    join.add_child(join_label)
    var code := LineEdit.new()
    code.placeholder_text = "12 karakterli oda kodu"
    code.max_length = 17
    join.add_child(code)
    _join_btn = Button.new()
    _join_btn.text = "Odaya Katıl"
    var join_room := func() -> void:
        connect_online(player_name.text,code.text,0,false)
    _join_btn.pressed.connect(join_room)
    code.text_submitted.connect(func(_text: String) -> void: join_room.call())
    join.add_child(_join_btn)
    _roster = Label.new()
    _roster.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    main.add_child(_roster)
    var actions := HBoxContainer.new()
    main.add_child(actions)
    _start_btn = Button.new()
    _start_btn.text = "Oyunu Başlat"
    _start_btn.pressed.connect(start_match)
    actions.add_child(_start_btn)
    _invite = Button.new()
    _invite.text = "Oda Kodunu Kopyala"
    _invite.pressed.connect(func() -> void:
        if _online != null and valid_room_code(_room_id):
            DisplayServer.clipboard_set(_room_id)
            _set_status("Oda kodu kopyalandı: " + _room_id)
    )
    actions.add_child(_invite)
    _leave_btn = Button.new()
    _leave_btn.text = "Odadan Ayrıl"
    _leave_btn.pressed.connect(func() -> void: leave())
    actions.add_child(_leave_btn)
    _status_label = Label.new()
    _status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    main.add_child(_status_label)
    var nav_buttons:Array[Button]=[]
    var targets:Array[Control]=[_roster,room_title,code]
    var set_mode:=func(index:int):
        heading.text=["İNTERNET ODALARI","ODA OLUŞTUR","ODAYA KATIL"][index]
        for i in range(nav_buttons.size()): nav_buttons[i].set_pressed_no_signal(i==index)
        create.visible=index!=2
        join.visible=index!=1
        if index>0: targets[index].grab_focus()
    for i in range(3):
        var tab:=Button.new()
        tab.text=["Genel Bakış","Oda Oluştur","Odaya Katıl"][i]
        tab.toggle_mode=true
        tab.alignment=HORIZONTAL_ALIGNMENT_LEFT
        tab.custom_minimum_size.y=39
        tab.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
        for kind in ["normal","hover","pressed"]:
            var style:=StyleBoxFlat.new()
            style.bg_color=Color("#16212d") if kind=="normal" else Color("#256471")
            style.border_color=Color("#384758" if kind=="normal" else "#90f8ff")
            style.set_border_width_all(1)
            style.set_corner_radius_all(4)
            style.set_content_margin_all(8)
            tab.add_theme_stylebox_override(kind,style)
        tab.pressed.connect(set_mode.bind(i))
        sidebar.add_child(tab)
        nav_buttons.append(tab)
    set_mode.call(0)
    _refresh_ui()
    return _view

func _set_status(status: String) -> void:
    _status = status
    _refresh_ui()

func _refresh_ui() -> void:
    if not is_instance_valid(_view):
        return
    _host_btn.disabled = active()
    _join_btn.disabled = active()
    _start_btn.visible = active() and _host and not _started
    _leave_btn.visible = active()
    _invite.visible = _online != null and valid_room_code(_room_id)
    _status_label.text = _status
    var labels := PackedStringArray()
    for id in _members.keys():
        labels.append(String(_members[id]) + (" (Oda sahibi)" if id == 1 else ""))
    _roster.text = ("%s   •   %s/%s\n%s" % [_room_name,_members.size(),_capacity,"  ·  ".join(labels)]) if not _room_name.is_empty() else ""
