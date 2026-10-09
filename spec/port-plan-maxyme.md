<!-- workflow wf_1f2a9d3f-60c, adversarially verified: 56 claims ok, 6 corrected -->

## Maxyme GPTK4 fork (c09e0c4..c91e6e4): what to port to `free-engine`

Path prefixes (root `/Users/parthsingh/Developer/mac-win-gaming`):
- **E** = `src/engine`
- **M** = `re/src/fork-maxyme-gptk4@c91e6e4`, read via `git show`. The checkout is at 5b8d186, which only deletes a test script.
- **W** = `src/engine/scratch/wine` (Wine 11.15, W:VERSION)

c09e0c4 is an ancestor of v1.1.2 `caeb7ff` [obs]. So some fork fixes target code that upstream later changed. For example, the runner path differs: M:dylib/feats/compat_run.sh:34 vs E:dylib/feats/compat_run.sh:38 [obs]. None of the 10 files in the fork diff is license code (`git diff --stat`) [obs].

`setup-gptk4.sh` builds its own runner (M:scripts/setup-gptk4.sh:92-191,325-339) and registers the compatibility tool by hand (:540-569), bypassing the app [obs]. Don't adopt that install path.

### Per change

**1. 32-bit `tier0_s.dll` / `vstdlib_s.dll`**
- **What it fixes:** Valve's 32-bit `steamclient.dll` imports both. `llvm-objdump -p` on the bridge `steamclient.dll` lists them. That file is PE32 with sha `e9e961c9…`, the same file pinned at E:app/Sources/NotProtonApp/Resources/valve-packages.manifest:16 [obs].
- **Already fixed?** No. `bridge_files` lists only the 64-bit pair (E:compat_run.sh:1012), and the prune step at :1080-1086 deletes anything not on that list [obs].
- **Applies to WineHQ 11.15?** Yes. The dependency is Valve's, not Wine's. We pin the same `bins_win64` package (M manifest:6 = E manifest:6), and the cached zip's `tier0_s.dll`/`vstdlib_s.dll` match the hashes at M:…/valve-packages.manifest:20-21 [obs, re-verified].
- **Port: S.** A grep finds these places to change:
  - valve-packages.manifest: add 2 lines after :19.
  - payload.manifest: add 2 lines after :14. The fork missed this file.
  - compat_run.sh:1012
  - dylib/tests/bridgecheck.sh:25
  - bridge/verify.sh:191
  - `payload/run` is byte-identical to compat_run.sh [obs], so regenerate it.

**2. `iscriptevaluator.exe` bypass** (M:compat_run.sh:516-520)
- **What it fixes:** Per the fork, the evaluator crashes when paths contain spaces (M:README-GPTK4.md:34-37). The fork's base ran helpers on the raw loader (M:compat_run.sh:515) [obs].
- **Already fixed?** Upstream changed this path [obs]:
  - v1.1.2 sends every helper except `runinprefix` through the shim (E:compat_run.sh:1126-1137), with a test at E:dylib/tests/routecheck.sh:58-60.
  - It sets `SteamAppId` only for `waitforexitandrun`, to avoid AppError_16 (E:compat_run.sh:108-117).
- **Applies to WineHQ 11.15?** [unk]
- **Port: don't**, unless the crash reproduces on our engine. Skipping the evaluator drops the redist scripts (M:README-GPTK4.md:35). That is likely why the fork added `cabextract` (M:compat_run.sh:475-497) [inf].
- Also don't port the `steam_appid.txt` write (M:compat_run.sh:128-130). It writes into the game's folder, which works against the intent of E:108-117 [inf].

**3. `prefix_game_running` rewrite** (M:compat_run.sh:728-735)
- **What it fixes:** On the fork's Wine 8, `ps` showed Unix paths, so the watchdog killed the prefix early (M:README-GPTK4.md:43-46) [obs].
- **Already fixed?** Ours keeps `lsof` scoping plus a drive-letter grep (E:compat_run.sh:1329-1338) [obs].
- **Applies to WineHQ 11.15?** Probably not. `rebuild_argv` shifts argv in place and calls `set_process_name` (W:dlls/ntdll/unix/env.c:485-533) [obs], so `ps` likely shows drive paths [inf]. Not run-tested [unk].
- **Port: S, verify first** with `ps -ww -o args=`. If needed, widen :1337 to also accept `\.exe`, but keep the `lsof` scoping at :1333. The fork's `ps -eo` (M:729) matches Wine processes from any prefix [obs].

**4. `get_mem_from_steamclient_dll` returns NULL** (M:lsteamclient/steamclient_main.c:105-112)
- **What it fixes:** The fork overwrites the bridge `steamclient.dll` with lsteamclient (M:setup-gptk4.sh:388-390; 64-bit at :367-369). The `.data` carve then hit lsteamclient's own globals (M:README-GPTK4.md:48-51). The fork fixes this in source and also binary-patches the prebuilt i386 DLL at 0xbc40 (M:setup-gptk4.sh:377-385) [obs].
- **Already fixed?** Not needed. We keep Valve's DLL native (`steamclient=n;…;lsteamclient=b`, E:compat_run.sh:1096) and use the syswow64 trigger (:946-957) [obs]. So the lookup at E:lsteamclient/steamclient_main.c:162 finds Valve's DLL [inf].
- **Port:** none. Optional S: a guard at :162 for our own module.

**5. `ntdll_compat.so` adapter** (M:setup-gptk4.sh:403-498)
- **What it fixes:** Wine 8 lacks Proton-only ntdll exports (M:setup-gptk4.sh:403; M:README-GPTK4.md:39-41) [obs].
- **Already fixed?** Not needed. Our lsteamclient is built against 11.15 (E:bridge/setup-wine-tree.sh:24-29) [obs]. The installed `bridge/x86_64-unix/lsteamclient.so` imports 11 ntdll symbols, and `nm` shows all 11 exported by E:scratch/wine-build-dual/dlls/ntdll/ntdll.so [obs].
- **Port: don't.** The adapter's stubs return `0xc0000002` or 0 (M:setup-gptk4.sh:439-455) [obs]. That would break the calls at E:lsteamclient/unixlib.cpp:672,991,1068,1146,1233-1234 [inf].

**6. overlay-shim `macdrv_functions` for D3DMetal** (M:overlay-shim/overlay_shim.m:931-1091)
- **What it fixes:** `libd3dshared.dylib` asserts when `macdrv_functions` is missing (M:overlay_shim.m:921-924) [obs].
- **Already fixed?** Not needed, because we don't use D3DMetal (E:README.md:26). Our `winemac.so` exports `macdrv_functions` for DXMT (E:winemac-patch/dxmt_export.c:1-4,77-88). It is installed by E:app/Sources/NotProtonApp/Model/FreeEngine.swift:94-105,174 [obs]. `client_cocoa_view` sits at 0x18 in both (dxmt_export.c:17-24; M:overlay_shim.m:931-933) [obs]. Whether our export would work for libd3dshared: [unk].
- **Port: don't.**

**7. Removing the overlay GL hook + `OpenGLSurfaceMode=behind`** (M:overlay_shim.m:810-813; M:compat_run.sh:355)
- **What it fixes:** Valve's `CGLFlushDrawable` replacement crashes on Wine CGL contexts, giving a black screen. The fork reports this for 32-bit games (M:README-GPTK4.md:57-59) [obs].
- **Already fixed?** No. The hook is at E:overlay-shim/overlay_shim.m:809-839 and is called at :874 [obs].
- **Applies to WineHQ 11.15?** Likely. DXMT replaces only D3D10/11/DXGI (E:FreeEngine.swift:20-23,55-64), so D3D9 goes through wined3d to OpenGL [inf]. The registry key is read at W:dlls/winemac.drv/macdrv_main.c:360-369 [obs]. Whether it crashes on 11.15: [unk].
- **Port: S, conditional.**
  - Test one D3D9 game first. It is likely 32-bit, so it needs item 1.
  - If it crashes, put the :874 call behind an env flag.
  - If you need the surface mode, add a line to the `reg import` file at E:compat_run.sh:460 (imported at :472) and update dylib/tests/settingscheck.sh:42. Don't use a per-launch `reg add` [inf].

**8. `NSRunningApplication` activation** (M:compat_run.sh:737-748)
- **Already fixed?** Largely. We launch with `open -n -W -a` (E:compat_run.sh:1407) [obs].
- **Port: M, only if a focus bug shows up.** If so, put it in a compiled helper in E:helpers/. The fork runs `swift -` on every launch (M:741) [obs], which needs a Swift toolchain and adds startup time [inf].

**9. SIGTERM exit** (M:compat_run.sh:800)
- **Already fixed?** No. Our `terminate` has no `exit` (E:compat_run.sh:1369-1373). The script resumes after the trap, and `kill_wine_prefix` runs again at :1434 [obs].
  - If the signal arrives inside `wait_prefix_idle` (:1340-1348), it adds about 10 seconds [inf].
  - If it arrives in the main loop, the killed `open` returns a status above 128, which skips `wait_prefix_idle` (:1420-1424) [inf].
- **Port: S.** Add `exit 143` at :1373.

**10. GPTK env defaults** (M:compat_run.sh:46-52)
- `D3DM_*`: D3DMetal only [inf].
- `WINEMSYNC` / `WINEESYNC`: W doesn't handle them. Grepping W:dlls/ntdll and W:server hits only the `msync()` syscall (W:dlls/ntdll/unix/virtual.c:6682) and the word "resynced" (cdrom.c:417). E:README.md:30 agrees [obs]. That makes the fork's 32-bit msync guard (M:324-330) pointless.
- `ROSETTA_ADVERTISE_AVX=1`: our Wine is x86_64 under Rosetta (E:README.md:23), and we already forward `ROSETTA_*` (E:compat_run.sh:1383) [obs]. Actual effect: [unk]. **Port: S**, one `export` near E:39.

**11. `setup-gptk4.sh`**
- It patches Steam's `Info.plist`, re-signs Steam ad hoc (M:511-536) and registers the tool by hand (M:540-569) [obs].
- Our app already handles engine install (E:FreeEngine.swift:119-203) [obs].
- **Port:** nothing now. The only reusable part is the GPTK discovery (M:228-323). The script copies only `D3DMetal.framework` and `libd3dshared.dylib` (M:325-337) [obs]. Whether games route to D3DMetal depends on which Wine runtime it found (M:118-126) [inf].

**12. `launch-game.sh`**
- Opens `steam://rungameid/<id>` and tails the log (M:scripts/launch-game.sh:94-107) [obs].
- **Port: S**, as a dev helper. Leave out the HUD carry-over file. We forward `MTL_*` that come from Steam launch options (E:1383) [obs]. The shell `export` (M:launch-game.sh:86) doesn't reach Steam through `open` [inf].

The fork's Wine path detection (M:compat_run.sh:37-78,675-683) isn't needed. FreeEngine already lays WineHQ out like a CrossOver bundle (E:FreeEngine.swift:1-2,177-178) [obs].

### Port plan, highest value first
1. **32-bit `tier0_s` / `vstdlib_s` staging (S).** Without it, 32-bit Steamworks games can't load Steam [inf]. The fork itself calls its 32-bit support "not proven to run" (M:README-GPTK4.md:30).
2. **`ROSETTA_ADVERTISE_AVX=1` default (S)**, near E:compat_run.sh:39.
3. **`exit 143` on SIGTERM (S)**, at E:compat_run.sh:1373.
4. **D3D9 test, then flag-gate the GL hook (S)**, at E:overlay_shim.m:874. Add the surface mode at E:compat_run.sh:460 only if needed.
5. **Check the watchdog's `ps` output (S).** Widen :1337 only if needed.
6. **`launch-game.sh` dev helper (S).**
7. **Window activation helper (M)**, only if focus fails.
8. **Optional user-supplied D3DMetal (L).** Defer it, because GPTK can't be redistributed [inf].

**Don't port:** the iscriptevaluator bypass, `steam_appid.txt`, `ntdll_compat.so`, the get_mem patch, the macdrv bridge, the `D3DM_*`/msync/esync defaults, the Wine path detection, the setup-gptk4 install path, and the display name (M:dylib/feats/compat.c:17).

## Unverifiable (open)
- Whether iscriptevaluator.exe crashes on WineHQ 11.15 + the v1.1.2 shim route (needs a runtime test)
- Whether `ps -o args=` shows C:\ drive paths for game processes under our WineHQ 11.15 launcher (source suggests yes via W:dlls/ntdll/unix/env.c:485-533, not run-tested)
- Whether Valve's overlay CGLFlushDrawable replacement crashes on WineHQ 11.15 GL/D3D9 contexts (fork reports it only for its Wine 8, 32-bit games)
- Whether E's winemac.so macdrv_functions export would satisfy D3DMetal's libd3dshared.dylib
- Actual effect of ROSETTA_ADVERTISE_AVX=1 on our x86_64 WineHQ under Rosetta
- Whether 32-bit Steamworks games actually run once tier0_s.dll/vstdlib_s.dll are staged (fork itself says 'not proven to run', M:README-GPTK4.md:30)
- Claim that `swift -` costs 'seconds each time' per launch (not measured)
- Whether setup-gptk4.sh alone routes games to D3DMetal (depends on which Wine runtime it found, M:setup-gptk4.sh:118-126)
