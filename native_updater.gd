extends Node
## Manual updates only. A checked and verified release is installed side by side
## with the current portable executable; neither the original nor saves are replaced.

signal status_changed(message: String, install_ready: bool, busy: bool, cached: bool)

const DELTA = preload("res://native_delta.gd")
const MANIFEST_URL := "https://joxer1.github.io/garaj-hikayesi-godot/windows-update.json"
const RELEASE_BASE := "https://github.com/Joxer1/garaj-hikayesi-godot/releases/download/"
const RELEASE_FILE := "Garaj-Hikayesi-Windows.exe"
const UPDATE_DIR := "user://updates"
const MAX_SIZE := 192 * 1024 * 1024
const MANIFEST_LIMIT := 8 * 1024
const HASH_CHUNK := 512 * 1024
const OFFER_TTL_MS := 10 * 60 * 1000
const DOWNLOAD_CHUNK := 8 * 1024 * 1024
const TRANSFER_TIMEOUT := 1800.0

var _current_version := ""
var _offer: Dictionary = {}
var _offer_checked_at := 0
var _busy := false
var _request: HTTPRequest
var _temp_file := ""
var _stage_folder := ""
var _download_size := 0
var _download_offset := 0
var _last_progress := -1
var _progress_elapsed := 0.0
var _delta_output := ""
var _delta_transfer := false


func configure(current_version: String) -> void:
    _current_version = current_version
    process_mode = Node.PROCESS_MODE_ALWAYS
    set_process(false)


func check_or_install() -> void:
    if _busy:
        return
    if OS.get_name() != "Windows" or OS.has_feature("editor"):
        status_changed.emit("Otomatik indirme yalnızca Windows oyun paketinde kullanılabilir.", false, false, false)
        return
    if version_parts(_current_version).is_empty():
        status_changed.emit("Bu paketin sürüm numarası doğrulanamadı.", false, false, false)
        return
    if _offer.is_empty() or (not _has_cached_package(_offer) and Time.get_ticks_msec() - _offer_checked_at >= OFFER_TTL_MS):
        _check()
    else:
        _install()


func _check() -> void:
    _busy = true
    _offer.clear()
    status_changed.emit("Güncellemeler kontrol ediliyor…", false, true, false)
    _request = _make_request(MANIFEST_LIMIT, 15.0, 0)
    var err := _request.request(MANIFEST_URL, PackedStringArray(["Accept: application/json"]))
    if err != OK:
        _finish("Güncelleme sunucusuna ulaşılamadı. Tekrar deneyebilirsin.")
        return
    var response: Array = await _request.request_completed
    _clear_request()
    if int(response[0]) != HTTPRequest.RESULT_SUCCESS or int(response[1]) != HTTPClient.RESPONSE_OK:
        _finish("Güncelleme bilgisi alınamadı. İnternet bağlantını kontrol edip tekrar dene.")
        return
    var raw: PackedByteArray = response[3]
    var manifest: Variant = JSON.parse_string(raw.get_string_from_utf8())
    var release := validate_manifest(manifest)
    if release.is_empty():
        _finish("Güncelleme bilgileri doğrulanamadı. Hiçbir dosya indirilmedi.")
        return
    if not version_is_newer(String(release.version), _current_version):
        _finish("Bu Windows sürümü güncel (" + _current_version + ").")
        return
    _offer = release
    _offer_checked_at = Time.get_ticks_msec()
    if _has_cached_package(release):
        _finish("Windows " + String(release.version) + " zaten indirildi.", true)
    else:
        var patch := _delta_for_installed(release)
        var size_note := " (uyumluysa yaklaşık %.1f MB)" % (float(patch.size)/1000000.0) if not patch.is_empty() else ""
        _finish("Windows " + String(release.version) + " hazır" + size_note + ". İndirmek ve açmak için tekrar tıkla.", true)


func _release_folder(release: Dictionary) -> String:
    return ProjectSettings.globalize_path(UPDATE_DIR.path_join("v" + String(release.version)))


func _cache_folder(release: Dictionary) -> String:
    # The prefix is only a directory label. Integrity still checks all 64 hex characters.
    return _release_folder(release).path_join("u-" + String(release.sha256).left(16))


func _package_candidates(release: Dictionary) -> PackedStringArray:
    var folder := _release_folder(release)
    var paths := PackedStringArray([_cache_folder(release).path_join(RELEASE_FILE),
        folder.path_join("sha256-" + String(release.sha256)).path_join(RELEASE_FILE)])
    if not DirAccess.dir_exists_absolute(folder):
        return paths
    for name in DirAccess.get_directories_at(folder):
        if name.begins_with("build-"):
            paths.append(folder.path_join(name).path_join(RELEASE_FILE))
    return paths


func _file_length(path: String) -> int:
    var file := FileAccess.open(path, FileAccess.READ)
    if file == null:
        return -1
    var size := file.get_length()
    file.close()
    return size


func _has_cached_package(release: Dictionary) -> bool:
    if release.is_empty():
        return false
    for path in _package_candidates(release):
        if _file_length(path) == int(release.size):
            return true
    return false


func _install() -> void:
    var release := _offer.duplicate()
    if not version_is_newer(String(release.version), _current_version):
        _finish("Bu sürüm artık güncelleme olarak kullanılmıyor.")
        return
    _busy = true
    status_changed.emit("Windows paketi hazırlanıyor…", false, true, false)
    # Prefer the canonical cache; older builds are also reusable after full verification.
    for candidate in _package_candidates(release):
        if await _verified_exe(candidate, release):
            _launch(candidate, String(release.version))
            return

    var folder := _release_folder(release)
    var cache_dir := _cache_folder(release)
    if DirAccess.make_dir_recursive_absolute(cache_dir) != OK and not DirAccess.dir_exists_absolute(cache_dir):
        _finish("Güncelleme klasörüne yazılamadı.", true)
        return
    _stage_folder = folder.path_join("transfer-%s-%s" % [OS.get_process_id(), Time.get_ticks_usec()])
    if DirAccess.make_dir_absolute(_stage_folder) != OK:
        _stage_folder = ""
        _finish("Geçici indirme klasörü oluşturulamadı.", true)
        return
    _temp_file = _stage_folder.path_join("segment.part")
    var final_path := cache_dir.path_join(RELEASE_FILE)
    var partial := final_path + ".part"
    var legacy_partial := folder.path_join("sha256-" + String(release.sha256)).path_join(RELEASE_FILE + ".part")
    if _file_length(partial) <= 0 and _file_length(legacy_partial) > 0:
        _rename_update(legacy_partial, partial)
    var complete_source := partial
    for name in DirAccess.get_directories_at(folder):
        if not name.begins_with("transfer-") or name == _stage_folder.get_file(): continue
        var retained := folder.path_join(name).path_join("segment.part")
        if _file_length(retained) == int(release.size) and await _verified_exe(retained,release):
            complete_source=retained
            break
    if complete_source==partial and _file_length(partial) < 0:
        var delta_status := await _try_delta(release)
        if delta_status==ERR_CONNECTION_ERROR:
            _finish("Küçük güncellemenin indirmesi kesildi. Tekrar deneyebilirsin.",true)
            return
        if delta_status==OK: complete_source=_delta_output
    _download_size = int(release.size)
    _last_progress = -1
    while complete_source==partial:
        var offset := maxi(0, _file_length(partial))
        if offset > _download_size:
            if DirAccess.remove_absolute(partial) != OK:
                _finish("Geçici paket temizlenemedi.", true)
                return
            offset = 0
        if offset == _download_size:
            break
        var end := mini(offset + DOWNLOAD_CHUNK, _download_size) - 1
        _download_offset = offset
        _progress_elapsed = 0.25
        _request = _make_request(_download_size, TRANSFER_TIMEOUT, 5)
        _request.accept_gzip = false
        _request.download_file = _temp_file
        var headers := PackedStringArray(["Range: bytes=%d-%d" % [offset, end], "Accept-Encoding: identity"])
        if _request.request(String(release.url), headers) != OK:
            _finish("İndirme başlatılamadı. Tekrar deneyebilirsin.", true)
            return
        set_process(true)
        var response: Array = await _request.request_completed
        set_process(false)
        _clear_request()
        var result := int(response[0])
        var response_code := int(response[1])
        var bytes := _file_length(_temp_file)
        if result != HTTPRequest.RESULT_SUCCESS:
            _finish("İndirme kesildi. Tamamlanan kısımlar korundu; tekrar tıkla.", true)
            return
        if response_code == HTTPClient.RESPONSE_OK and bytes == _download_size:
            # Some mirrors ignore Range. Verify and publish this complete response directly.
            complete_source = _temp_file
            break
        elif response_code == HTTPClient.RESPONSE_PARTIAL_CONTENT and bytes == end - offset + 1 and valid_range(response[2], offset, end, _download_size):
            if not _append_segment(_temp_file, partial, offset):
                _finish("İndirme diske yazılamadı veya başka bir güncelleyici açık.", true)
                return
            DirAccess.remove_absolute(_temp_file)
        else:
            _finish("Sunucu beklenen paketi göndermedi. Tekrar deneyebilirsin.", true)
            return

    status_changed.emit("Paketin boyutu ve SHA-256 özeti doğrulanıyor…", false, true, false)
    if not await _verified_exe(complete_source, release):
        DirAccess.remove_absolute(complete_source)
        _finish("Paket doğrulanamadı ve açılmadı. Tekrar indirmen gerekiyor.", true)
        return
    var published := await _publish_verified_package(complete_source, final_path, release)
    if published.is_empty():
        # If this server ignored Range, keep the verified full file in its transfer folder.
        if complete_source == _delta_output and _rename_update(_delta_output,_temp_file)==OK:
            _delta_output=""
            complete_source=_temp_file
        if complete_source == _temp_file:
            _temp_file = ""
            _stage_folder = ""
        _finish("Paket doğrulandı, ancak kaydedilemedi. İndirme korunuyor. Tekrar dene veya ZIP’i kullan.", true)
        return
    _launch(published, String(release.version))


func _delta_for_installed(release: Dictionary) -> Dictionary:
    for patch: Dictionary in release.get("deltas",[]):
        if patch.from_version==_current_version:
            return patch
    return {}

func _try_delta(release: Dictionary) -> Error:
    var patch := _delta_for_installed(release)
    var base := OS.get_executable_path()
    if patch.is_empty(): return ERR_UNAVAILABLE
    status_changed.emit("Küçük güncelleme için mevcut paket doğrulanıyor…",false,true,false)
    if not await _verified_exe(base,{"size":patch.base_size,"sha256":patch.base_sha256}):
        return ERR_UNAVAILABLE
    _download_size=int(patch.size)
    _download_offset=0
    _last_progress=-1
    _progress_elapsed=.25
    _delta_transfer=true
    _request=_make_request(_download_size,TRANSFER_TIMEOUT,5)
    _request.accept_gzip=false
    _request.download_file=_temp_file
    if _request.request(patch.url,PackedStringArray(["Accept-Encoding: identity"]))!=OK:
        _clear_request()
        _delta_transfer=false
        return ERR_CONNECTION_ERROR
    set_process(true)
    var done: Array=await _request.request_completed
    set_process(false)
    _clear_request()
    _delta_transfer=false
    if int(done[0])!=HTTPRequest.RESULT_SUCCESS:
        DirAccess.remove_absolute(_temp_file)
        return ERR_CONNECTION_ERROR
    if int(done[1])!=HTTPClient.RESPONSE_OK or not await _verified_file(_temp_file,patch,false):
        DirAccess.remove_absolute(_temp_file)
        return ERR_UNAVAILABLE
    status_changed.emit("Değişen parçalar uygulanıyor…",false,true,false)
    _delta_output=_stage_folder.path_join("rebuilt.exe")
    var applied := await DELTA.apply(get_tree(),base,_temp_file,_delta_output,int(patch.base_size),int(release.size))
    DirAccess.remove_absolute(_temp_file)
    if not applied or not await _verified_exe(_delta_output,release):
        DirAccess.remove_absolute(_delta_output)
        _delta_output=""
        return ERR_UNAVAILABLE
    return OK

func _rename_update(from: String, to: String) -> Error:
    return DirAccess.rename_absolute(from, to)


func _publish_verified_package(source: String, destination: String, release: Dictionary) -> String:
    # Avoid trying to replace anything already on disk. Windows can keep an executable open.
    if not FileAccess.file_exists(destination) and not DirAccess.dir_exists_absolute(destination):
        for delay in [0.0, 0.30, 0.85]:
            if delay > 0.0:
                await get_tree().create_timer(delay).timeout
            if _rename_update(source, destination) == OK:
                return destination
    elif await _verified_exe(destination, release):
        return destination
    # Some Windows file-sharing modes permit a read/copy but deny moving the same source.
    # Copy into a fresh folder; never run a partial or a copy with a mismatched digest.
    var folder := _release_folder(release).path_join("build-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])
    if DirAccess.make_dir_absolute(folder) != OK:
        return ""
    var candidate := folder.path_join(RELEASE_FILE)
    if await _copy_package(source, candidate, int(release.size)) and await _verified_exe(candidate, release):
        DirAccess.remove_absolute(source)
        return candidate
    DirAccess.remove_absolute(candidate)
    DirAccess.remove_absolute(folder)
    return ""


func _copy_package(source: String, target: String, size: int) -> bool:
    var input := FileAccess.open(source,FileAccess.READ)
    if input == null or input.get_length() != size:
        return false
    var output := FileAccess.open(target,FileAccess.WRITE)
    if output == null:
        return false
    var left := size
    var since := Time.get_ticks_usec()
    while left > 0:
        var chunk := input.get_buffer(mini(left,HASH_CHUNK))
        if chunk.is_empty(): break
        output.store_buffer(chunk)
        if output.get_error() != OK: break
        left -= chunk.size()
        if left > 0 and Time.get_ticks_usec() - since > 6000:
            await get_tree().process_frame
            since = Time.get_ticks_usec()
    output.flush()
    var ok := left == 0 and output.get_error() == OK
    output.close()
    input.close()
    return ok


static func valid_range(headers: PackedStringArray, start: int, end: int, total: int) -> bool:
    var expected := "bytes %d-%d/%d" % [start, end, total]
    var found := false
    for line in headers:
        var colon := line.find(":")
        if colon < 0 or line.left(colon).to_lower() != "content-range":
            continue
        if found or line.substr(colon + 1).strip_edges() != expected:
            return false
        found = true
    return found


func _append_segment(segment: String, partial: String, offset: int) -> bool:
    if maxi(0, _file_length(partial)) != offset:
        return false
    var src := FileAccess.open(segment, FileAccess.READ)
    if src == null:
        return false
    var dest := FileAccess.open(partial, FileAccess.WRITE_READ if offset == 0 else FileAccess.READ_WRITE)
    if dest == null:
        return false
    dest.seek(offset)
    var left := src.get_length()
    while left > 0:
        var data := src.get_buffer(mini(HASH_CHUNK, left))
        if data.is_empty():
            break
        dest.store_buffer(data)
        if dest.get_error() != OK:
            break
        left -= data.size()
    dest.flush()
    var written := left == 0 and dest.get_error() == OK
    if not written: dest.resize(offset)
    dest.close()
    src.close()
    return written


func _launch(path: String, version: String) -> void:
    var process_id := OS.create_process(path, PackedStringArray(), false)
    if process_id <= 0:
        _finish("Windows yeni sürümü açamadı. Mevcut oyun açık kaldı.", true)
        return
    status_changed.emit("Windows " + version + " açılıyor…", false, true, false)
    await get_tree().create_timer(2.0).timeout
    if not OS.is_process_running(process_id):
        _finish("Yeni sürüm hemen kapandı. Mevcut oyun açık kaldı.", true)
        return
    _finish("Windows " + version + " açıldı.")
    get_tree().quit()


func _make_request(limit: int, seconds: float, redirects: int) -> HTTPRequest:
    var request := HTTPRequest.new()
    request.use_threads = true
    request.body_size_limit = limit
    request.timeout = seconds
    request.max_redirects = redirects
    add_child(request)
    return request


func _clear_request() -> void:
    if is_instance_valid(_request):
        _request.queue_free()
    _request = null


func _finish(message: String, install_ready: bool = false) -> void:
    set_process(false)
    _clear_request()
    _cleanup_temp()
    _busy = false
    if not install_ready:
        _offer.clear()
    status_changed.emit(message, install_ready, false, install_ready and _has_cached_package(_offer))


func _cleanup_temp() -> void:
    if not _temp_file.is_empty() and FileAccess.file_exists(_temp_file):
        DirAccess.remove_absolute(_temp_file)
    _temp_file = ""
    if not _delta_output.is_empty():
        if FileAccess.file_exists(_delta_output): DirAccess.remove_absolute(_delta_output)
        _delta_output=""
    if not _stage_folder.is_empty():
        DirAccess.remove_absolute(_stage_folder)
        _stage_folder = ""


func _exit_tree() -> void:
    if is_instance_valid(_request):
        _request.cancel_request()
    _cleanup_temp()


func _process(delta: float) -> void:
    _progress_elapsed += delta
    if not is_instance_valid(_request) or _download_size <= 0 or _progress_elapsed < 0.25:
        return
    _progress_elapsed = 0.0
    var ratio := float(_download_offset + maxi(0, _request.get_downloaded_bytes())) / float(_download_size)
    var percent := clampi(int(ratio * 100.0), 0, 100)
    if _last_progress != percent:
        _last_progress = percent
        status_changed.emit(("Değişen parçalar indiriliyor… %" if _delta_transfer else "Windows paketi indiriliyor… %") + str(percent), false, true, false)


func _verified_exe(path: String, release: Dictionary) -> bool:
    return await _verified_file(path,release,true)

func _verified_file(path: String, release: Dictionary, is_exe: bool) -> bool:
    var file := FileAccess.open(path, FileAccess.READ)
    if file == null or file.get_length() != int(release.size):
        return false
    if is_exe and file.get_buffer(2) != PackedByteArray([0x4d, 0x5a]):
        return false
    file.seek(0)
    var context := HashingContext.new()
    if context.start(HashingContext.HASH_SHA256) != OK:
        return false
    var frame_start := Time.get_ticks_usec()
    var left := file.get_length()
    while left > 0:
        var chunk := file.get_buffer(mini(HASH_CHUNK, left))
        if chunk.is_empty() or context.update(chunk) != OK:
            return false
        left -= chunk.size()
        if left > 0 and Time.get_ticks_usec() - frame_start >= 6000:
            await get_tree().process_frame
            frame_start = Time.get_ticks_usec()
    file.close()
    return context.finish().hex_encode() == String(release.sha256)


static func version_parts(version: String) -> PackedInt32Array:
    if version.length() > 17:
        return PackedInt32Array()
    var segments := version.split(".")
    if segments.size() != 3:
        return PackedInt32Array()
    var result := PackedInt32Array()
    for segment in segments:
        if segment.is_empty() or segment.length() > 5 or (segment.length() > 1 and segment.begins_with("0")):
            return PackedInt32Array()
        for c in segment:
            if c < "0" or c > "9":
                return PackedInt32Array()
        result.append(int(segment))
    return result


static func version_is_newer(candidate: String, installed: String) -> bool:
    var a := version_parts(candidate)
    var b := version_parts(installed)
    if a.is_empty() or b.is_empty():
        return false
    for index in range(3):
        if a[index] != b[index]:
            return a[index] > b[index]
    return false


static func validate_manifest(value: Variant) -> Dictionary:
    if not value is Dictionary:
        return {}
    var doc: Dictionary = value
    if not doc.get("version") is String or not doc.get("url") is String or not doc.get("sha256") is String:
        return {}
    var version: String = doc.version
    if version_parts(version).is_empty():
        return {}
    var expected_url := RELEASE_BASE + "v" + version + "/" + RELEASE_FILE
    if doc.url != expected_url:
        return {}
    var sha256: String = doc.sha256.to_lower()
    if sha256.length() != 64:
        return {}
    for c in sha256:
        if c not in "0123456789abcdef":
            return {}
    if typeof(doc.get("size")) not in [TYPE_INT, TYPE_FLOAT]:
        return {}
    var size := float(doc.size)
    if not is_finite(size) or size < 64.0 or size > float(MAX_SIZE) or floorf(size) != size:
        return {}
    var release := {"version":version, "url":expected_url, "sha256":sha256, "size":int(size)}
    var entries: Variant=doc.get("deltas")
    if entries is Array and entries.size()<=12:
        var valid: Array[Dictionary]=[]
        var seen: Dictionary={}
        for entry in entries:
            if not entry is Dictionary: continue
            var from: Variant=entry.get("from_version")
            if not from is String or not version_is_newer(version,from) or seen.has(from): continue
            var base_sha := _digest(entry.get("base_sha256"))
            var patch_sha := _digest(entry.get("sha256"))
            var patch_size := _length(entry.get("size"),17,int(size*.75))
            var base_size := _length(entry.get("base_size"),64,MAX_SIZE)
            var patch_name := "Garaj-Hikayesi-Windows-from-"+String(from)+".gupd"
            if base_sha.is_empty() or patch_sha.is_empty() or patch_size<0 or base_size<0 or entry.get("file")!=patch_name: continue
            seen[from]=true
            valid.append({"from_version":from,"size":patch_size,"base_size":base_size,"sha256":patch_sha,"base_sha256":base_sha,
                "url":RELEASE_BASE+"v"+version+"/"+patch_name})
        if not valid.is_empty(): release.deltas=valid
    return release

static func _digest(value: Variant) -> String:
    if not value is String or value.length()!=64: return ""
    var digest: String=value.to_lower()
    for c in digest:
        if c not in "0123456789abcdef": return ""
    return digest

static func _length(value: Variant, minimum: int, maximum: int) -> int:
    if not (value is int or value is float): return -1
    var n:=float(value)
    return int(n) if is_finite(n) and n>=minimum and n<=maximum and floorf(n)==n else -1
