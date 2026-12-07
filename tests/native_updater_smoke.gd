extends SceneTree

const Updater = preload("res://native_updater.gd")
var failed := false


func _initialize() -> void:
    call_deferred("_run")


func _expect(result: bool, message: String) -> void:
    if not result:
        failed = true
        push_error(message)


func _run() -> void:
    _expect(Updater.version_is_newer("0.10.1", "0.9.9"), "Compare version segments numerically")
    _expect(not Updater.version_is_newer("0.5.9", "0.6.0"), "Reject downgrade")
    _expect(not Updater.version_is_newer("0.5.9", "0.5.9"), "Skip same-version releases")
    for invalid in ["v0.6.0", "0.6", "0.6.00", "0.6.0-pre", "../6.0", " 0.6.0", "+0.6.0"]:
        _expect(Updater.version_parts(invalid).is_empty(), "Reject malformed version " + invalid)
    var manifest := {"version":"0.6.0", "url":Updater.RELEASE_BASE + "v0.6.0/" + Updater.RELEASE_FILE,
        "sha256":"a".repeat(64), "size":15000000.0}
    _expect(Updater.validate_manifest(manifest).size() == 4, "Accept a strictly pinned manifest")
    var malformed := [
        ["url", "https://unknown.example/" + Updater.RELEASE_FILE],
        ["url", Updater.RELEASE_BASE + "v0.5.9/" + Updater.RELEASE_FILE],
        ["url", manifest.url + "?redirect=evil"],
        ["url", String(manifest.url).replace("https", "http")],
        ["sha256", "g".repeat(64)],
        ["sha256", "-".rpad(64, "a")],
        ["sha256", ""],
        ["size", Updater.MAX_SIZE + 1],
        ["size", 0],
        ["size", "5000"],
        ["size", NAN],
        ["size", 64.4],
    ]
    for item: Array in malformed:
        var copy := manifest.duplicate()
        copy[item[0]] = item[1]
        _expect(Updater.validate_manifest(copy).is_empty(), "Reject invalid " + item[0] + ": " + str(item[1]))

    var updater := Updater.new()
    root.add_child(updater)
    updater.configure("0.5.9")
    var fake_path := "user://garaj-updater-test-" + str(Time.get_ticks_usec()) + ".part"
    var fake := PackedByteArray([0x4d, 0x5a])
    fake.resize(512)
    var file := FileAccess.open(fake_path, FileAccess.WRITE)
    if file == null:
        push_error("Test could not open temporary file")
        quit(1)
        return
    file.store_buffer(fake)
    file.close()
    var release := {"size":512, "sha256":FileAccess.get_sha256(fake_path)}
    _expect(await updater._verified_exe(fake_path, release), "Accept matching magic, size and SHA-256")
    release.sha256 = "f".repeat(64)
    _expect(not await updater._verified_exe(fake_path, release), "Reject SHA-256 mismatch")
    release.sha256 = FileAccess.get_sha256(fake_path)
    release.size = 511
    _expect(not await updater._verified_exe(fake_path, release), "Reject actual size mismatch")
    DirAccess.remove_absolute(ProjectSettings.globalize_path(fake_path))
    _expect(not await updater._verified_exe(fake_path, release), "Reject missing download")
    if not failed:
        print("PASS: strict versions, pinned repository URL, metadata bounds, PE prefix, size and digest checks")
    quit(1 if failed else 0)
