extends SceneTree

# Run with the Cloudflare Worker or a WebSocket test bridge on port 42097.
const Lobby = preload("res://native_lan.gd")

func _initialize() -> void:
    _run.call_deferred()

func until(predicate: Callable, timeout: float = 24.0) -> bool:
    var end := Time.get_ticks_msec() + int(timeout * 1000)
    while not predicate.call() and Time.get_ticks_msec() < end:
        await process_frame
    return predicate.call()

func _ui_text(node: Node) -> String:
    var result := ""
    if node is Button or node is Label: result=node.text
    if node is LineEdit: result=node.placeholder_text
    if node is OptionButton:
        for i in node.item_count: result+=" "+node.get_item_text(i)
    for child in node.get_children(): result+=" "+_ui_text(child)
    return result

func _run() -> void:
    ProjectSettings.set_setting("garaj/online/relay_url","ws://127.0.0.1:42097")
    var game: Node=load("res://studio.tscn").instantiate()
    root.add_child(game)
    var shell: Node=game.native_shell
    var open_room: Button
    for node in shell.find_children("*","Button",true,false):
        if node.text=="Çok Oyunculu" or "Çok Oyunculu" in _ui_text(node):
            open_room=node
            break
    if open_room != null:
        open_room.pressed.emit()
    else:
        shell.open_multiplayer()
    assert(shell.current_page=="multiplayer")
    assert(not ("Yerel ağ" in _ui_text(shell) or "Wi-Fi" in _ui_text(shell) or "IPv4" in _ui_text(shell)))
    var host: Node=game.native_lan
    var friend := Lobby.new()
    var extra := Lobby.new()
    for peer in [friend,extra]:
        root.add_child(peer)
    var inputs: Array[Node]=host._view.find_children("*","LineEdit",true,false)
    inputs[0].text="Ev Sahibi"
    inputs[1].text="Deneme Odası"
    host._view.find_children("*","OptionButton",true,false)[0].select(0)
    host._host_btn.pressed.emit()
    assert(host.active())
    assert(await until(func():return Lobby.valid_room_code(host._room_id)))
    assert(host._invite.visible)
    var friend_view:=VBoxContainer.new()
    root.add_child(friend_view)
    friend.build(friend_view,"Deniz")
    var code: LineEdit
    for field: LineEdit in friend_view.find_children("*","LineEdit",true,false):
        if field.placeholder_text=="12 karakterli oda kodu": code=field
    assert(code!=null)
    code.text=host._room_id.to_lower()
    code.text_submitted.emit(code.text)
    assert(friend.active())
    assert(await until(func():return friend._members.size()==2 and host._members.size()==2))
    assert(extra.connect_online("Fazla",host._room_id,0,false)==OK)
    assert(await until(func():return not extra.active()))
    assert(extra._status=="Oda dolu.")
    friend.start_match()
    assert(not host.in_match())
    host._start_btn.pressed.emit()
    assert(await until(func():return host.in_match() and friend.in_match()))
    var received: Array = []
    friend.pose_received.connect(func(pose:Dictionary):received.append(pose))
    host.send_pose({"x":2,"y":0,"z":1,"yaw":1,"avatar":1,"animation":"walk"})
    assert(await until(func():return not received.is_empty()))
    assert(received.back().user_id=="1" and received.back().x==2.0)
    host.leave()
    assert(await until(func():return not friend.active()))
    print("PASS: two Godot clients, invite code, capacity, host start, pose relay, disconnect")
    quit()
