extends Node
## Windows lobby. Direct ENet on LAN; TLS WebSocket for invite-code internet rooms.
signal match_started(room: Dictionary, local_id: String)
signal pose_received(pose: Dictionary)
signal roster_updated(room: Dictionary, local_id: String)
signal disconnected

const PORT := 28745
const LIMIT := 8
const FRAME_CADENCE := 70
const HANDSHAKE_TIMEOUT := 8000
const PACKET_LIMIT := 12288
var _peer: ENetMultiplayerPeer
var _online: WebSocketPeer
var _invite: Button
var _online_mode := true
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
var _pose_times: Dictionary = {}
var _pending: Dictionary = {}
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
    return _peer != null or _online != null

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

func host_game(username: String, title: String, capacity: int = LIMIT) -> Error:
    if active():
        return ERR_ALREADY_IN_USE
    var name_ok := _valid_name(username, 24)
    var room_ok := _valid_name(title, 32)
    if name_ok.is_empty() or room_ok.is_empty():
        _set_status("Oyuncu ve oda adı en az 2 karakter olmalı.")
        return ERR_INVALID_PARAMETER
    var peer := ENetMultiplayerPeer.new()
    var err := peer.create_server(PORT, clampi(capacity, 2, LIMIT) - 1, 2)
    if err != OK:
        _set_status("Oda açılamadı: UDP %s kapısını kontrol et." % PORT)
        return err
    _use_peer(peer)
    _host = true
    _local_id = 1
    _nickname = name_ok
    _room_name = room_ok
    _room_id = "lan-%s-%s" % [Time.get_unix_time_from_system(), randi()]
    _capacity = clampi(capacity, 2, LIMIT)
    _members[1] = name_ok
    _set_status("Oda açık. Arkadaşların aynı ağdan şu adresle katılabilir: %s" % _lan_addresses())
    _emit_roster()
    return OK

func join_game(username: String, address: String) -> Error:
    if active():
        return ERR_ALREADY_IN_USE
    var name_ok := _valid_name(username, 24)
    var addr := address.strip_edges()
    if name_ok.is_empty() or not addr.is_valid_ip_address() or not _allowed_address(addr):
        _set_status("Oyuncu adını ve sahibin yerel IPv4 adresini yaz (örn. 192.168.1.20).")
        return ERR_INVALID_PARAMETER
    var peer := ENetMultiplayerPeer.new()
    var err := peer.create_client(addr, PORT, 2)
    if err != OK:
        _set_status("Bağlanılamadı. Adresi ve güvenlik duvarını kontrol et.")
        return err
    _use_peer(peer)
    _nickname = name_ok
    _deadline = Time.get_ticks_msec() + HANDSHAKE_TIMEOUT
    _set_status("Odaya bağlanılıyor…")
    return OK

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
        _set_status("İnternet sunucusu henüz bağlı değil. Aynı ağ için Yerel Ağ'ı seçebilirsin.")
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
                        _accept_pose(cleaned,id,false)
    if _online != null and (_online.get_ready_state() == WebSocketPeer.STATE_CLOSED or (_deadline > 0 and Time.get_ticks_msec() > _deadline)):
        var reason := _online.get_close_reason().strip_edges().left(125)
        leave(reason if not reason.is_empty() else "İnternet bağlantısı kapandı. Oda koduyla tekrar deneyebilirsin.")

func _allowed_address(addr: String) -> bool:
    var parts := addr.split(".")
    if parts.size() != 4:
        return false
    var a := int(parts[0])
    var b := int(parts[1])
    return a in [10,127] or (a == 192 and b == 168) or (a == 172 and b >= 16 and b <= 31) or (a == 169 and b == 254)

func _lan_addresses() -> String:
    var addresses := PackedStringArray()
    for a in IP.get_local_addresses():
        if not a.begins_with("127.") and _allowed_address(a):
            addresses.append(a)
    return " / ".join(addresses) if not addresses.is_empty() else "Yerel ağ adresi bulunamadı."

func _use_peer(peer: ENetMultiplayerPeer) -> void:
    _peer = peer
    _peer.peer_connected.connect(_peer_joined)
    _peer.peer_disconnected.connect(_peer_left)
    _refresh_ui()

func leave(reason: String = "Odadan ayrıldın.") -> void:
    var existed := active()
    if _peer != null:
        _peer.close()
    _peer = null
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
    _pose_times.clear()
    _pending.clear()
    _set_status(reason)
    _emit_roster()
    if existed:
        disconnected.emit()

func _exit_tree() -> void:
    if _peer != null:
        _peer.close()
    if _online != null:
        _online.close()

func _peer_joined(id: int) -> void:
    if _host:
        var connection := _peer.get_peer(id)
        var source := connection.get_remote_address().trim_prefix("::ffff:") if connection != null else ""
        if _started or not _allowed_address(source):
            _disconnect_if_current.call_deferred(_peer,id)
        else:
            _pending[id] = Time.get_ticks_msec() + HANDSHAKE_TIMEOUT
    elif id == 1:
        _local_id = _peer.get_unique_id()
        _send({"kind":"hello","name":_nickname}, 1)

func _disconnect_if_current(peer: ENetMultiplayerPeer, id: int) -> void:
    if _peer == peer:
        _peer.disconnect_peer(id)

func _peer_left(id: int) -> void:
    if not _host and id == 1:
        _leave_if_current.call_deferred(_peer, "Oda sahibi bağlantıyı kapattı.")
    elif _host:
        _pending.erase(id)
        _poses.erase(id)
        _pose_times.erase(id)
        if _members.erase(id):
            _broadcast_room()

func _leave_if_current(peer: ENetMultiplayerPeer, reason: String) -> void:
    if _peer == peer:
        leave(reason)

func _process(_delta: float) -> void:
    if not active():
        return
    if _online != null:
        _process_online()
        return
    _peer.poll()
    if not active():
        return
    var received := 0
    while active() and _peer.get_available_packet_count() > 0 and received < 96:
        received += 1
        var from := _peer.get_packet_peer()
        var data := _peer.get_packet()
        if not data.is_empty() and data.size() <= PACKET_LIMIT:
            var packet: Variant = JSON.parse_string(data.get_string_from_utf8())
            if packet is Dictionary:
                _receive(packet, from)
    var now := Time.get_ticks_msec()
    if not active():
        return
    if not _host and ((_deadline > 0 and now > _deadline) or _peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED):
        leave("Odaya bağlanılamadı. Aynı ağda olduğunu, adresi ve güvenlik duvarını kontrol et.")
    if _host:
        for id in _pending.keys():
            if now >= int(_pending[id]):
                _pending.erase(id)
                _peer.disconnect_peer(int(id))

func _send(data: Dictionary, target: int, reliable := true) -> void:
    if not active():
        return
    _peer.set_target_peer(target)
    _peer.set_transfer_mode(MultiplayerPeer.TRANSFER_MODE_RELIABLE if reliable else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED)
    _peer.set_transfer_channel(1 if reliable else 2)
    _peer.put_packet(JSON.stringify(data).to_utf8_buffer())

func _receive(packet: Dictionary, from: int) -> void:
    var kind: Variant = packet.get("kind")
    if _host:
        if kind == "hello" and _pending.has(from) and not _started:
            var accepted := _valid_name(packet.get("name"),24)
            _pending.erase(from)
            if accepted.is_empty() or _members.size() >= _capacity:
                _peer.disconnect_peer(from)
                return
            _members[from] = accepted
            _broadcast_room()
        elif kind == "pose" and _started and _members.has(from):
            var now := Time.get_ticks_msec()
            if now - int(_pose_times.get(from, -1000)) < 40:
                return
            _pose_times[from] = now
            var pose := _clean_pose(packet.get("pose"), from)
            if not pose.is_empty():
                _accept_pose(pose, from, true)
    elif from == 1:
        if kind == "room":
            var room: Variant = packet.get("room")
            if room is Dictionary:
                _apply_room(room)
        elif kind == "pose" and _started:
            var raw: Variant = packet.get("pose")
            if raw is Dictionary and raw.get("user_id","") is String and raw.get("user_id","").is_valid_int():
                var id := int(raw["user_id"])
                var pose := _clean_pose(raw,id)
                if _members.has(id) and not pose.is_empty():
                    _accept_pose(pose,id,false)

func start_match() -> void:
    if not active() or not _host or _started:
        return
    if _online != null:
        _online.send_text(JSON.stringify({"kind":"start"}))
        return
    _started = true
    _peer.refuse_new_connections = true
    for id in _pending.keys():
        _peer.disconnect_peer(int(id))
    _pending.clear()
    _broadcast_room()
    match_started.emit(_room(),str(_local_id))

func _room() -> Dictionary:
    var members := []
    for id in _members.keys():
        members.append({"id":str(id),"name":_members[id],"connected":true})
    return {"id":_room_id,"name":_room_name,"members":members,"poses":_poses.values(),"state":{"cars":[]},"vehicles":[],"started":_started,"capacity":_capacity,"host_id":"1","mode":"Ortak galeri","map":"Galeri"}

func _broadcast_room() -> void:
    for id in _members.keys():
        if id != 1:
            _send({"kind":"room","room":_room()},int(id))
    _emit_roster()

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
    if _online != null:
        _set_status("Oyun başladı." if _started else "Oda kodu: %s  •  %s" % [_room_id, "Kodu arkadaşlarınla paylaş." if _host else "Oda sahibinin başlatması bekleniyor."])
    else:
        _set_status("Oyun başladı." if _started else "Odaya katıldın. Oda sahibinin oyunu başlatması bekleniyor.")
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

func _accept_pose(pose: Dictionary, from: int, relay: bool) -> void:
    _poses[from] = pose
    if from != _local_id:
        pose_received.emit(pose)
    if relay:
        for id in _members.keys():
            if id != 1 and id != from:
                _send({"kind":"pose","pose":pose},int(id),false)

func send_pose(pose: Dictionary) -> void:
    if not in_match() or Time.get_ticks_msec() < _next_send:
        return
    _next_send = Time.get_ticks_msec() + FRAME_CADENCE
    var clean := _clean_pose(pose,_local_id)
    if clean.is_empty():
        return
    if _online != null:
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
        return
    if _host:
        _accept_pose(clean,_local_id,true)
    else:
        _send({"kind":"pose","pose":clean},1,false)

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
    heading.text = "ODA LİSTESİ  /  YEREL AĞ"
    heading.add_theme_font_size_override("font_size",23)
    main.add_child(heading)
    var connection := OptionButton.new()
    connection.add_item("İnternet • Oda kodu")
    connection.add_item("Yerel ağ • Aynı Wi-Fi")
    var available := not _online_url().is_empty()
    connection.set_item_disabled(0,not available)
    connection.select(0 if available and (_online != null or (_peer == null and _online_mode)) else 1)
    connection.disabled = active()
    main.add_child(connection)
    var note := Label.new()
    note.text = "Aynı Wi-Fi / yerel ağ • 8 oyuncuya kadar • Hesap ve şifre yok\nOda sahibinin yerel IP adresiyle katıl. İnternet oda listesi değildir."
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
        if connection.selected == 0: connect_online(player_name.text,room_title.text,count.get_selected_id(),true)
        else: host_game(player_name.text,room_title.text,count.get_selected_id())
    )
    create.add_child(_host_btn)
    var join := VBoxContainer.new()
    join.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    columns.add_child(join)
    var join_label := Label.new()
    join_label.text = "ODAYA KATIL"
    join.add_child(join_label)
    var address := LineEdit.new()
    address.placeholder_text = "Oda sahibinin yerel IP adresi"
    address.max_length = 15
    join.add_child(address)
    _join_btn = Button.new()
    _join_btn.text = "Katıl"
    _join_btn.pressed.connect(func() -> void:
        if connection.selected == 0: connect_online(player_name.text,address.text,0,false)
        else: join_game(player_name.text,address.text)
    )
    var connection_labels := func(index: int):
        _online_mode = index == 0
        note.text = "Farklı internet bağlantılarından • 8 oyuncuya kadar • Kayıt yok\nOda sahibi kodu paylaşır; arkadaşlar kodla katılır." if _online_mode else "Aynı Wi-Fi / yerel ağ • 8 oyuncuya kadar • Kayıt yok\nOda sahibinin yerel IPv4 adresiyle katıl."
        address.placeholder_text = "12 karakterli oda kodu" if _online_mode else "Oda sahibinin yerel IPv4 adresi"
    connection.item_selected.connect(connection_labels)
    connection_labels.call(connection.selected)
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
    var targets:Array[Control]=[_roster,room_title,address]
    var set_mode:=func(index:int):
        heading.text=["ODA BULUŞMASI","ODA OLUŞTUR","ODAYA KATIL"][index]
        for i in range(nav_buttons.size()): nav_buttons[i].set_pressed_no_signal(i==index)
        create.visible=index!=2
        join.visible=index!=1
        if index>0: targets[index].grab_focus()
    for i in range(3):
        var tab:=Button.new()
        tab.text=["Oda Listesi","Oda Oluştur","Odaya Katıl"][i]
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
