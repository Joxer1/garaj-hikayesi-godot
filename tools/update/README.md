# Windows incremental releases

0.5.18 is the first updater supporting patches. Earlier updaters ignore the optional `deltas` manifest field and need a normal EXE download once.

For each Windows release, build and archive the final EXE first. Run `python tools/update/make_windows_delta.py OLD.exe NEW.exe OLD_VERSION OUTPUT_DIR` using exact prior public EXEs for versions you support. Upload each emitted `.gupd` alongside the EXE and ZIP and append the printed objects to the release manifest's `deltas` array. Keep the full EXE as a fallback for users without a matching baseline or when the computed patch is not useful. The patch is reusable regardless of where the older EXE was extracted, but any change to its bytes rules it out.

Test with `godot --headless --path . -s tests/native_delta_smoke.gd -- OLD.exe NEW.exe PATCH test_metadata.json OUTPUT.exe`. The metadata fixture contains the manifest object in `release` and one generator result in `patch`. Verify release asset digests and manifest propagation before telling players the update is live. Do not put these binaries or patches in the source tree.
