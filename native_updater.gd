extends Node
## Manual updates only. A checked and verified release is installed side by side
## with the current portable executable; neither the original nor saves are replaced.

signal status_changed(message: String, install_ready: bool, busy: bool)

const MANIFEST_URL := "https://joxer1.github.io/garaj-hikayesi-godot/windows-update.json"
const RELEASE_BASE := "https://github.com/Joxer1/garaj-hikayesi-godot/releases/download/"
const RELEASE_FILE := "Garaj-Hikayesi-Windows.exe"
const UPDATE_DIR := "user://updates"
const MAX_SIZE := 192 * 1024 * 1024
const MANIFEST_LIMIT := 8 * 1024
const HASH_CHUNK := 512 * 1024
const OFFER_TTL_MS := 10 * 60 * 1000

var _current_version := ""
var _offer: Dictionary = {}
var _offer_checked_at := 0
var _busy := false
var _request: HTTPRequest
var _temp_file := ""
var _stage_folder := ""
var _download_size := 0
var _last_progress := -1
var _progress_elapsed := 0.0


func configure(current_version: String) -> void:
    _current_version = current_version
    process_mode = Node.PROCESS_MODE_ALWAYS
    set_process(false)


func check_or_install() -> void:
    if _busy:
        return
    if OS.get_name() != "Windows" or OS.has_feature("editor"):
        status_changed.emit("Otomatik indirme yalnızca Windows oyun paketinde kullanılabilir.", false, false)
        return
    if version_parts(_current_version).is_empty():
        status_changed.emit("Bu paketin sürüm numarası doğrulanamadı.", false, false)
        return
    if _offer.is_empty() or Time.get_ticks_msec() - _offer_checked_at >= OFFER_TTL_MS:
        _check()
    else:
        _install()


func _check() -> void:
    _busy = true
    _offer.clear()
    status_changed.emit("Güncellemeler kontrol ediliyor…", false, true)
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
    _finish("Windows " + String(release.version) + " hazır. İndirmek ve açmak için tekrar tıkla.", true)


func _install() -> void:
    var release := _offer.duplicate()
    if not version_is_newer(String(release.version), _current_version):
        _finish("Bu sürüm artık güncelleme olarak kullanılmıyor.")
        return
    _busy = true
    status_changed.emit("Windows paketi hazırlanıyor…", false, true)
    var folder := ProjectSettings.globalize_path(UPDATE_DIR.path_join("v" + String(release.version)))
    if DirAccess.make_dir_recursive_absolute(folder) != OK and not DirAccess.dir_exists_absolute(folder):
        _finish("Güncelleme klasörüne yazılamadı.", true)
        return
    # Reuse a previously installed, matching package without downloading it again.
    # An update window never replaces another installer’s files or the old executable.
    var packages := DirAccess.get_directories_at(folder)
    packages.sort()
    packages.reverse()
    var checked := 0
    for name in packages:
        if not name.begins_with("build-"):
            continue
        var existing := folder.path_join(name).path_join(RELEASE_FILE)
        if not FileAccess.file_exists(existing):
            continue
        checked += 1
        if await _verified_exe(existing, release):
            _launch(existing, String(release.version))
            return
        if checked >= 8:
            break

    var install_name := "build-%s-%s" % [OS.get_process_id(), Time.get_ticks_usec()]
    _stage_folder = folder.path_join(install_name)
    if DirAccess.make_dir_absolute(_stage_folder) != OK:
        _stage_folder = ""
        _finish("Yeni sürüm için ayrı bir klasör oluşturulamadı.", true)
        return
    var final_path := _stage_folder.path_join(RELEASE_FILE)
    _temp_file = final_path + ".part"
    _download_size = int(release.size)
    _last_progress = -1
    _progress_elapsed = 0.0
    _request = _make_request(_download_size, 300.0, 5)
    _request.download_file = _temp_file
    var err := _request.request(String(release.url))
    if err != OK:
        _finish("İndirme başlatılamadı. Tekrar deneyebilirsin.", true)
        return
    set_process(true)
    var response: Array = await _request.request_completed
    set_process(false)
    _clear_request()
    if int(response[0]) != HTTPRequest.RESULT_SUCCESS or int(response[1]) != HTTPClient.RESPONSE_OK:
        _finish("İndirme tamamlanamadı. Yarım kalan paket silindi.", true)
        return

    status_changed.emit("Paketin boyutu ve SHA‑256 özeti doğrulanıyor…", false, true)
    if not await _verified_exe(_temp_file, release):
        _finish("Paket doğrulanamadı. Açılmadı ve indirilen dosya silindi.")
        return
    if DirAccess.rename_absolute(_temp_file, final_path) != OK:
        _finish("Paket kaydedilemedi. Mevcut oyun değiştirilmedi.", true)
        return
    _temp_file = ""
    _stage_folder = ""
    _launch(final_path, String(release.version))


func _launch(path: String, version: String) -> void:
    var process_id := OS.create_process(path, PackedStringArray(), false)
    if process_id <= 0:
        _finish("Windows yeni sürümü açamadı. Mevcut oyun açık kaldı.", true)
        return
    status_changed.emit("Windows " + version + " açılıyor…", false, true)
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
    status_changed.emit(message, install_ready, false)


func _cleanup_temp() -> void:
    if not _temp_file.is_empty() and FileAccess.file_exists(_temp_file):
        DirAccess.remove_absolute(_temp_file)
    _temp_file = ""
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
    var ratio := float(maxi(0, _request.get_downloaded_bytes())) / float(_download_size)
    var percent := clampi(int(ratio * 100.0), 0, 100)
    if _last_progress != percent:
        _last_progress = percent
        status_changed.emit("Windows paketi indiriliyor… %" + str(percent), false, true)


func _verified_exe(path: String, release: Dictionary) -> bool:
    var file := FileAccess.open(path, FileAccess.READ)
    if file == null or file.get_length() != int(release.size):
        return false
    if file.get_buffer(2) != PackedByteArray([0x4d, 0x5a]):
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
    return {"version":version, "url":expected_url, "sha256":sha256, "size":int(size)}
