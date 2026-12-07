extends SceneTree

# Integration fixture: python3 tests/updater_fixture.py, then run headless
# with isolated XDG_DATA_HOME and this script.
const Updater = preload("res://native_updater.gd")
const SIZE := Updater.DOWNLOAD_CHUNK + 4096

class RecordingUpdater extends "res://native_updater.gd":
    var launched := ""
    func _launch(path: String, _version: String) -> void:
        launched = path

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var bytes := PackedByteArray()
    bytes.resize(SIZE)
    bytes.fill(42)
    bytes[0] = 0x4d
    bytes[1] = 0x5a
    var hash := HashingContext.new()
    hash.start(HashingContext.HASH_SHA256)
    hash.update(bytes)
    var release := {"version":"987.1.0", "url":"http://127.0.0.1:19766/test", "sha256":hash.finish().hex_encode(), "size":SIZE}
    var updater := RecordingUpdater.new()
    root.add_child(updater)
    updater.configure("0.5.11")
    updater._offer = release
    var base := updater._package_candidates(release)[0]
    await updater._install()
    if updater._file_length(base + ".part") != Updater.DOWNLOAD_CHUNK or not updater.launched.is_empty():
        push_error("Interrupted transfer did not retain exactly the first completed range")
        quit(1)
        return
    await updater._install()
    if updater.launched != base or not await updater._verified_exe(base, release):
        push_error("Second attempt did not resume and produce a verified EXE")
        quit(1)
        return
    updater.queue_free()
    await process_frame
    var restarted := RecordingUpdater.new()
    root.add_child(restarted)
    restarted.configure("0.5.11")
    # Fixture rejects later HTTP calls, so opening this file proves local reuse.
    restarted._offer = release
    if not restarted._has_cached_package(release):
        push_error("Restart failed to detect the cache")
        quit(1)
        return
    await restarted._install()
    if restarted.launched != base:
        push_error("Restart failed to open the cached verified EXE")
        quit(1)
        return
    print("PASS: completed range survives interruption, next request resumes, cached EXE opens without HTTP")
    quit()
