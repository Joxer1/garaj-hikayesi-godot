extends SceneTree
const Delta=preload("res://native_delta.gd")
const Updater=preload("res://native_updater.gd")

func _initialize() -> void:
    test.call_deferred()

func test() -> void:
    var args := OS.get_cmdline_user_args()
    assert(args.size()==5,"Required: OLD.exe NEW.exe PATCH METADATA_JSON OUTPUT.exe")
    var manifest: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(args[3]))
    var exe: Dictionary=manifest.release
    var patch: Dictionary=manifest.patch
    var doc:=exe.duplicate()
    doc.deltas=[patch]
    var checked:=Updater.validate_manifest(doc)
    assert(checked.deltas.size()==1 and checked.deltas[0].from_version==patch.from_version)
    assert(checked.deltas[0].url==Updater.RELEASE_BASE+"v"+exe.version+"/"+patch.file)
    var malformed:=doc.duplicate(true)
    malformed.deltas[0].file="../forbidden.gupd"
    assert(not Updater.validate_manifest(malformed).has("deltas"))
    malformed=doc.duplicate(true)
    malformed.deltas[0].size=exe.size
    assert(not Updater.validate_manifest(malformed).has("deltas"))
    var updater:=Updater.new()
    root.add_child(updater)
    assert(await updater._verified_exe(args[0],{"size":patch.base_size,"sha256":patch.base_sha256}))
    assert(await updater._verified_file(args[2],patch,false))
    assert(await Delta.apply(self,args[0],args[2],args[4],patch.base_size,exe.size))
    assert(await updater._verified_exe(args[4],checked))
    assert(FileAccess.get_sha256(args[4])==FileAccess.get_sha256(args[1]))
    DirAccess.remove_absolute(args[4])
    var tiny:=args[4]+".bad"
    var f:=FileAccess.open(tiny,FileAccess.WRITE)
    f.store_buffer("GHDP".to_ascii_buffer())
    f.store_32(patch.base_size)
    f.store_32(exe.size)
    f.store_8(0)
    f.store_32(16)
    f.store_32(patch.base_size)
    f.close()
    assert(not await Delta.apply(self,args[0],tiny,args[4],patch.base_size,exe.size))
    assert(not FileAccess.file_exists(args[4]))
    DirAccess.remove_absolute(tiny)
    print("PASS: real release reconstructed byte-for-byte, strict manifest and invalid range rejected")
    quit()
