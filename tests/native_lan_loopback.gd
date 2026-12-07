extends SceneTree

const LAN := preload("res://native_lan.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var host := LAN.new()
    var one := LAN.new()
    var two := LAN.new()
    for peer in [host,one,two]:
        root.add_child(peer)
    var observed := {"host_count":0,"one_count":0,"two_count":0,"one_started":false,"two_started":false,"host_x":-1.0,"one_x":-1.0,"two_x":-1.0}
    host.roster_updated.connect(func(room: Dictionary, _id: String): observed.host_count = room.get("members",[]).size())
    one.roster_updated.connect(func(room: Dictionary, _id: String): observed.one_count = room.get("members",[]).size())
    two.roster_updated.connect(func(room: Dictionary, _id: String): observed.two_count = room.get("members",[]).size())
    one.match_started.connect(func(_room: Dictionary, _id: String): observed.one_started = true)
    two.match_started.connect(func(_room: Dictionary, _id: String): observed.two_started = true)
    host.pose_received.connect(func(pose: Dictionary): observed.host_x = pose.x)
    one.pose_received.connect(func(pose: Dictionary): observed.one_x = pose.x)
    two.pose_received.connect(func(pose: Dictionary): observed.two_x = pose.x)
    if host.host_game("Deneme sahibi","Garaj QA",3) != OK:
        fail("host creation failed")
        return
    if one.join_game("Deneme bir","127.0.0.1") != OK or two.join_game("Deneme iki","127.0.0.1") != OK:
        fail("client creation failed")
        return
    var timeout := Time.get_ticks_msec() + 4000
    while observed.one_count != 3 or observed.two_count != 3 or observed.host_count != 3:
        if Time.get_ticks_msec() > timeout:
            fail("roster: %s" % observed)
            return
        await process_frame
    host.start_match()
    while not observed.one_started or not observed.two_started:
        if Time.get_ticks_msec() > timeout:
            fail("start: %s" % observed)
            return
        await process_frame
    while observed.two_x != 6.0 or observed.host_x != 6.0 or observed.one_x != 8.0:
        one.send_pose({"x":6.0,"y":1.0,"z":7.0,"yaw":0.0,"animation":"walk"})
        host.send_pose({"x":8.0,"y":1.0,"z":9.0,"yaw":0.0,"animation":"walk"})
        if Time.get_ticks_msec() > timeout:
            fail("poses: %s" % observed)
            return
        await process_frame
    two.leave()
    while observed.one_count != 2 or observed.host_count != 2:
        if Time.get_ticks_msec() > timeout:
            fail("disconnect: %s" % observed)
            return
        await process_frame
    host.leave()
    while one.active():
        if Time.get_ticks_msec() > timeout:
            fail("host closing did not disconnect the client")
            return
        await process_frame
    print("LAN loopback PASS: 3 players, real roster, host-only start, relay, client leave, host close")
    quit()

func fail(reason: String) -> void:
    push_error(reason)
    quit(1)
