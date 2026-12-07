extends SceneTree

# Run with the Cloudflare Worker running locally on port 19876.
const Lobby = preload("res://native_lan.gd")

func _initialize() -> void:
    _run.call_deferred()

func until(predicate: Callable, timeout: float = 6.0) -> bool:
    var end := Time.get_ticks_msec() + int(timeout * 1000)
    while not predicate.call() and Time.get_ticks_msec() < end:
        await process_frame
    return predicate.call()

func _run() -> void:
    ProjectSettings.set_setting("garaj/online/relay_url","ws://127.0.0.1:19876")
    var host := Lobby.new()
    var friend := Lobby.new()
    var extra := Lobby.new()
    for peer in [host,friend,extra]:
        root.add_child(peer)
    assert(host.connect_online("Ev Sahibi","Deneme Odası",2,true)==OK)
    assert(await until(func():return Lobby.valid_room_code(host._room_id)))
    assert(friend.connect_online("Deniz",host._room_id,0,false)==OK)
    assert(await until(func():return friend._members.size()==2 and host._members.size()==2))
    assert(extra.connect_online("Fazla",host._room_id,0,false)==OK)
    assert(await until(func():return not extra.active()))
    assert(extra._status=="Oda dolu.")
    friend.start_match()
    assert(not host.in_match())
    host.start_match()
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
