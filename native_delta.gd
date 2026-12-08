extends RefCounted
## Stream a checked byte-range patch into a different file. The running EXE is never modified.
const CHUNK := 512 * 1024

static func apply(tree: SceneTree, base_path: String, patch_path: String, output_path: String, base_size: int, result_size: int) -> bool:
    if output_path in [base_path,patch_path]: return false
    var source := FileAccess.open(base_path,FileAccess.READ)
    var patch := FileAccess.open(patch_path,FileAccess.READ)
    if source == null or patch == null or source.get_length()!=base_size or patch.get_length()<17: return false
    if patch.get_buffer(4).get_string_from_ascii()!="GHDP" or patch.get_32()!=base_size or patch.get_32()!=result_size: return false
    var output := FileAccess.open(output_path,FileAccess.WRITE)
    if output == null: return false
    var good := true
    var written := 0
    var stamp := Time.get_ticks_usec()
    while written < result_size:
        if patch.get_position()+5>patch.get_length():
            good = false
            break
        var kind := patch.get_8()
        var count := patch.get_32()
        if count==0 or count>result_size-written:
            good = false
            break
        var input := patch
        if kind==0:
            if patch.get_position()+4>patch.get_length():
                good = false
                break
            var offset := patch.get_32()
            if offset+count>base_size:
                good = false
                break
            source.seek(offset)
            input=source
        elif kind!=1 or patch.get_position()+count>patch.get_length():
            good = false
            break
        while count>0:
            var expected := mini(CHUNK,count)
            var data := input.get_buffer(expected)
            if data.size()!=expected:
                good=false
                break
            output.store_buffer(data)
            if output.get_error()!=OK:
                good=false
                break
            written+=expected
            count-=expected
            if Time.get_ticks_usec()-stamp>6000:
                await tree.process_frame
                stamp=Time.get_ticks_usec()
        if not good: break
    output.flush()
    good=good and written==result_size and patch.get_position()==patch.get_length() and output.get_error()==OK
    output.close()
    source.close()
    patch.close()
    if not good: DirAccess.remove_absolute(output_path)
    return good
