<!-- workflow wf_1f2a9d3f-60c, adversarially verified: 38 claims ok, 10 corrected -->

# D3DMetal (GPTK 4) on the free WineHQ 11.15 engine

## Verdict
- **[inf]** Maxyme's comment says libd3dshared looks up the `macdrv_functions` table (`re/src/fork-maxyme-gptk4/overlay-shim/overlay_shim.m:921-924`, `README-GPTK4.md:53-55`). **[obs]** Leon's export, which already makes DXMT work, has the same 9 slots in the same order and puts the view at the same +0x18 win_data offset as Maxyme's bridge. **[inf]** One table can probably serve both backends.
- **[obs]** Wine searches the runner's own `lib/wine` before anything in `WINEDLLPATH`. **[inf]** So the hard part is where the DLLs go: D3DMetal needs its own cloned runner tree, picked per game through `CX_GRAPHICS_BACKEND`.
- **[unk]** Open gates: whether GPTK4 ships Wine-side DLLs, unixlib ABI compatibility, any other `macdrv_*` lookups, and Rosetta thread-state setup (§7).

## 1. What libd3dshared needs from winemac
- **[inf]** It calls `dlsym(RTLD_DEFAULT,"macdrv_functions")` and asserts the result is non-NULL at `shared.mm:605`. This comes from Maxyme's comment and README, not from the binary (`overlay_shim.m:921-924`, `README-GPTK4.md:53-55`).
- **[obs]** Maxyme supplies 9 non-NULL pointers in a 32-slot array terminated by NULL (`overlay_shim.m:1079-1089`). Its win_data has `client_cocoa_view` at +0x18 (`:931-933`). How many slots libd3dshared reads is **[unk]**.
- **[obs]** Stock Wine 11.15 has no `macdrv_functions` and no `CX_APPLEGPTK` (grep of `src/engine/scratch/wine/dlls` is empty). Its struct keeps `client_view` at +0x10 (`scratch/wine/dlls/winemac.drv/macdrv.h:180-184`), so Leon translates it (`src/engine/winemac-patch/dxmt_export.c:17-24`).
- **[obs]** Upstream commit 5f25620 exports `CX_APPLEGPTK_LIBD3DSHARED_PATH` only for CrossOver's Rosetta thread-state setup (`re/src/notproton/dylib/feats/compat_run.sh:40-43`, `:1362`). WineHQ never reads it. **[inf]** It is harmless on the free engine, but WineHQ also never does that thread-state setup (gate in §7).
- **[obs]** winemac's unixlib is loaded through `dllmain.c:395` → `virtual.c:6182` → `dlopen(…, RTLD_NOW)` at `scratch/wine/dlls/ntdll/unix/virtual.c:866`. **[inf]** Without `RTLD_LOCAL`, macOS treats the library as global, so `RTLD_DEFAULT` finds Leon's export.

## 2. Can one `macdrv_functions` serve both?

| Slot | Leon (`dxmt_export.c:64-88`) | Maxyme (`overlay_shim.m:936-1089`) |
|---|---|---|
| 0 init | `void(BOOL)` no-op (`:60-62`) | `int(int)`, returns 0 |
| 1 get_win_data | calloc'd copy of Wine's real data; holds Wine's lock and creates the client surface on demand (`:26-51`) | calloc'd copy with only the view filled in |
| 2 release | releases the lock, then frees (`:53-58`) | free |
| 3 | real `macdrv_get_cocoa_window` | void stub |
| 4–8 | Wine's metal device and view calls | ObjC re-implementations (slot 5 is a no-op) |

- **[obs]** The slot order and the +0x18 offset match. **[inf]** Leon's slots are a functional superset of Maxyme's, except for slot 0's return type.
- **[obs]** Maxyme looks the view up with `macdrv_get_client_cocoa_view` / `macdrv_get_cocoa_view` (`overlay_shim.m:950-951`). Neither function exists in Wine 11.15. **[inf]** On our engine it would hand D3DMetal a NULL view.
- **[obs]** Wine's `get_win_data` takes `win_data_mutex` (`window.c:199`) and holds it until `release_win_data` (`:212-215`). **[inf]** Leon's version keeps Wine's locking; Maxyme's does not lock.
- **Do not port Maxyme's shim.**
  - **[inf]** It is loaded through `DYLD_INSERT_LIBRARIES` (`src/engine/dylib/feats/compat_run.sh:1307-1311`), so its export would shadow winemac's.
  - **[obs]** Our `src/engine/overlay-shim/overlay_shim.m` has no `macdrv` symbol.
- **Small risk [inf]:** if libd3dshared checks slot 0's return value, Leon's void function leaves it undefined. The fix is to make it return 0.

## 3. Where the D3DMetal files live
**Constraint [obs]:**
- `dll_paths[0]` is the runner's own `lib/wine`, found from the realpath of ntdll.so. `WINEDLLPATH` entries are searched only after it (`loader.c:304`, `:309`, `:386-396`). The comment at `compat_run.sh:61` doesn't cover this case.
- DXMT has already overwritten `x86_64-windows/{dxgi,d3d11,d3d10core}.dll` (`FreeEngine.swift:55-63`, `:165-173`).
- A builtin-marked DLL with an `=n` override is refused (`loader.c:1263-1266`).

So D3DMetal needs its own tree:
- **User import, never modified:** `~/Library/Application Support/notproton/gptk/lib/` ← `ditto` of the DMG's `redist/lib/`. Locate it the same way as `setup-gptk4.sh:231-233` and `:285-288`. Nothing from GPTK goes into the app bundle or any download.
- **Variant runner:** `runners/d3dmetal-<build>/CrossOver`.
  - Make it with `cp -c -p -R` of `runners/crossover-<build>/CrossOver`. This is an APFS clone like `RunnerInstaller.swift:245`; `-p` keeps the `wine.inf` mtime that `compat_run.sh:170` checks.
  - Clone-copy the import's `external/` into `lib/external/`, and its `wine/x86_64-{windows,unix}/*` on top of the variant. Never let it overwrite `winemac.so` (`FreeEngine.swift:70`), `ntdll.dll` or `lsteamclient.*`.
  - Add the link `lib/wine/x86_64-unix/D3DMetal.framework → ../../external/D3DMetal.framework` (`setup-gptk4.sh:336-337`).
- The name must not start with `crossover-`, so it stays out of `compat_run.sh:173` and `RunnerStore.swift:47-48`.
- **[inf]** `i386-windows` keeps DXMT's files, so 32-bit D3D11 games still run when D3DMetal is selected.

## 4. Env vars and DLL overrides per backend

| | d3dmetal | dxmt |
|---|---|---|
| `D3DM_MTL4` | default `1` (Maxyme `compat_run.sh:47`) | — |
| `D3DM_SUPPORT_DXR` | default `1` (`:49`) | — |
| `D3DM_ENABLE_METALFX` | from the "DLSS" toggle (`webpatch.c:218`). No default, unlike Maxyme's `1` at `:48` | cleared by the UI (`webpatch.c:213`) |
| `ROSETTA_ADVERTISE_AVX` | per-game toggle (`webpatch.c:220`); Maxyme defaults it to `1` (`:50`) | same |
| `d3d12,dxgi,d3d11,d3d10` | no override; the builtins come from the variant tree | DXMT's; d3d12 stays WineHQ's |
| `nvapi64,nvngx` | `=n,b` when METALFX=1, otherwise `=d` | `=d` (`FreeEngine.swift:53-54`) |

- **[obs]** Maxyme uses `nvapi64,nvngx=n,b` (`compat_run.sh:468`).
- **[inf]** For builtin-marked files, `n,b` and `b` both become builtin-then-native (`loader.c:1263-1266`). If Apple's DLLs are not builtin-marked, the builtin search skips them (`virtual.c:3818`) and only `n` loads them (`loader.c:1280-1282`). So keep `n,b`.

## 5. Per-game selection in compat_run.sh
- **[obs]** The Graphics dropdown reads `CX_GRAPHICS_BACKEND` (`webpatch.c:186`), offers Automatic/D3DMetal/DXMT/DXVK/WineD3D (`:201-205`), and writes the choice into launch options (`:211-216`, `:182`).
- **[obs]** `compat_run.sh:1383` forwards the variable, but nothing reads it. "Automatic" should stay DXMT.

Insert after `compat_run.sh:43`, inside the range that `envcheck.sh:45` evals:
```sh
case "$np_build" in winehq-*)
  np_backend=dxmt
  d3dm="$np_support/runners/d3dmetal-$np_build/CrossOver"
  if [ "${CX_GRAPHICS_BACKEND:-}" = d3dmetal ] && [ -d "$d3dm/lib/external/D3DMetal.framework" ]; then
    CX_ROOT=$d3dm; export CX_ROOT; np_backend=d3dmetal
  fi ;;
esac
```
- The free build id is `winehq-11.15` (`FreeEngine.swift:41`). `WINELOADER`, `WINESERVER` and `WINEDLLPATH` follow automatically (`:45-62`).
- `np_build` is unchanged, so the prefix check (`:186-204`) and the template id (`:504`) are shared by both trees. `:499` already logs `CX_ROOT`.

At `:1096`:
```sh
nv=d; [ "${np_backend:-}" = d3dmetal ] && { export D3DM_MTL4="${D3DM_MTL4:-1}" D3DM_SUPPORT_DXR="${D3DM_SUPPORT_DXR:-1}"; [ "${D3DM_ENABLE_METALFX:-}" = 1 ] && nv=n,b; }
[ -n "${np_backend:-}" ] && ovr="nvapi64,nvngx=$nv;"
export WINEDLLOVERRIDES="${ovr:-}${WINEDLLOVERRIDES:+$WINEDLLOVERRIDES;}steamclient=n;steamclient64=n;lsteamclient=b"
```
User overrides come after the backend defaults, and the Steam trio still wins (`:1095`).

At `:967`, restore the loop that fa62e6d removed: `for name in winemetal.dll nvapi64.dll nvngx.dll`. **[obs]** The `[ -f "$src" ]` check at `:969` makes it a no-op on the DXMT tree.

## 6. Implementation plan
1. `SupportPaths.swift`: add `gptk` and `d3dmetalRoot(forBuild:)` → `runners/d3dmetal-<build>/CrossOver` (next to `clonedRoot`, `:55-57`).
2. New `Model/AppleGPTK.swift`: `importFrom(dmgOrFolder:)` (ditto, no re-sign) and `makeVariant(build:)` (§3).
3. `RunnerSetup.swift`: after `patch` (`:84`), when `build.isFree` (`:71`) and an import exists, rebuild the variant. It then already has the patched ntdll and lsteamclient, so `verify_runner` (`compat_run.sh:922-945`, log-only) stays quiet. Engine updates replace the bundle (`FreeEngine.swift:198-201`), so rebuild then too.
4. `compat_run.sh`: the three edits in §5. Don't edit `payload/run`; `Makefile:513` copies it from this file.
5. `envcheck.sh`: after `:45`, assert the variant is chosen only when the framework exists, and that `nvapi64,nvngx=d` is set for DXMT.
6. `StatusView.swift`: add an "Import D3DMetal…" row. Automatic D3D12 detection is skipped for now.
7. `dxmt_export.c`: leave it alone unless the slot-0 risk shows up.

## 7. Open gates (inspect the user's copy only; never execute or modify it)
- **[unk]** Does `redist/lib/wine/x86_64-{windows,unix}` contain d3d12/dxgi/nvapi files? Are they builtin-marked, and does the set include `winemac.so` or `ntdll`? Maxyme copies only `external/` for every runtime it accepts, including plain wine-crossover (`setup-gptk4.sh:119-126`, `:172-173`, `:326-332`). Why is **[unk]**. Without Wine-side DLLs, the free engine has nothing that reaches D3DMetal.
- **[unk]** Unixlib ABI: compare `nm -u` / `otool -L` of Apple's `.so` files against WineHQ 11.15. Maxyme targets Wine 8.0.1 / CX 23.7.1 (`setup-gptk4.sh:97`).
- **[unk]** Other `macdrv_*` lookups: `strings libd3dshared.dylib | grep macdrv_`.
- **[unk]** Does D3DMetal need CrossOver's Rosetta thread-state setup (`compat_run.sh:40`), which WineHQ never does?
- **Runtime check:** with `WINEDEBUG=+loaddll`, d3d12 should load from `runners/d3dmetal-*`, and `shared.mm:605` should not appear in `notproton-wine.log` (`compat_run.sh:1305`).

## Unverifiable (open)
- That libd3dshared calls dlsym(RTLD_DEFAULT,"macdrv_functions") and asserts at shared.mm:605. This is known only from Maxyme's comment and README; the binary was not inspected.
- How many macdrv_functions slots libd3dshared reads, whether it checks slot 0's return value, and whether it looks up other macdrv_* symbols
- Whether the GPTK4 redist/lib/wine contains d3d12/dxgi/nvapi64/nvngx PE DLLs or unixlibs, and whether they are builtin-marked
- Whether Apple's unix libraries are ABI-compatible with WineHQ 11.15 ntdll.so/win32u.so (Maxyme targets Wine 8.0.1 / CX 23.7.1, setup-gptk4.sh:97)
- Whether D3DMetal needs the Rosetta thread-state initialization that CrossOver does with CX_APPLEGPTK_LIBD3DSHARED_PATH (compat_run.sh:40), which WineHQ never performs
- macOS dlopen/RTLD_DEFAULT global-visibility semantics (platform behavior, not in repo)
- Whether cp -c alone already preserves the wine.inf mtime (the -p flag makes this moot)

## Run result 2026-10-09 (Forza Horizon 5, D3DMetal variant on WineHQ 11.15)
- [obs] Game starts via d3dmetal-winehq-11.15 runner, then faults: null read at 0x7FF80863B1E3 on every launch (thread differs).
- [obs] vmmap on the hung wine process: that address is inside /usr/lib/system/libsystem_pthread.dylib (+0x31E3), a macOS library, not a Windows DLL.
- [inf] Matches open gate "D3DMetal needs CrossOver's Rosetta thread-state setup (CX_APPLEGPTK_LIBD3DSHARED_PATH)", which stock WineHQ never does. Fix path: a Wine ntdll.so carrying that init (CrossOver Wine source, LGPL), or Gcenx GPTK/CrossOver-source builds; needs a new pinned engine + detour + bridge ABI check.
- [obs] WineHQ release build has trace messages compiled out: WINEDEBUG=+loaddll prints nothing.
- [obs] After force-killing a game, Steam stays in WaitingPrevProcess and fails AppError_16; restart Steam before relaunching.
- [obs] AppleGamingWiki rates FH5 "Unplayable" on CrossOver 26/Preview (2026-04-07): game-specific problems likely remain even with a correct Wine.

## Gcenx GPTK 3.0-3 direct test, 2026-10-09 (scratch prefix, Forza exe, no Steam)
- [obs] Gcenx Wine reports "wine-7.7 (Game Porting Toolkit 1.1)"; its ntdll loads libd3dshared and calls D3DMetalWineThread, which our runner lacks.
- [obs] With that Wine, the pthread page fault is gone. Forza instead hits "Unhandled illegal instruction at 0x1457330CC" (RVA 0x7330CC, .text), with or without ROSETTA_ADVERTISE_AVX=1.
- [obs] Bytes at that RVA are 33 ad 5b 6f 78 1d 1f b7 ... (not a normal instruction sequence).
- [inf] Forza's executable likely carries anti-tamper protection that traps under Wine/Rosetta. AppleGamingWiki lists FH5 as unplayable even on CrossOver. Not fixable by swapping Wine builds; bypassing it would be circumventing DRM, which is out of scope.

## 2026-10-10 attempt: port Apple's non-native-code-region hook to Wine 11.15
- [obs] Apple's Wine (github.com/Gcenx/game-porting-toolkit, wine 7.7 fork, LGPL): ntdll/unix/loader.c init_non_native_support() dlopens @rpath/libd3dshared.dylib and resolves register_non_native_code_region + supports_non_native_code_regions; ntdll/loader.c:2300 calls pe_module_loaded(start,end) for every non-builtin PE module.
- [obs] Ported Unix-side only (winemac-patch/0002-*.patch): loader.c init + notify_pe_module_loaded, virtual.c map_image_into_view hook (skips "Wine builtin DLL" signature). Built ntdll.so in scratch/wine-build-dual, identical 299 exported symbols to Gcenx's.
- [obs] macOS gotchas: after install_name_tool/add_rpath the file must be re-signed (codesign -f -s -), AND replaced as a NEW file (rm then cp), or dyld reports "code signature does not cover entire file" from a cached vnode signature.
- [obs] With the patch loaded in the d3dmetal runner, God of War still faults at 0x00007FF80863B1E3 (libsystem_pthread+0x31E3). lldb attach: a thread stopped in ntdll.so __wine_dbg_header with info==NULL (address 0x5c): a thread running Wine code without a Wine thread record.
- [inf] Missing piece is probably how Apple threads get a Windows TEB / thread state (Apple's GFXT adapter ThreadCallback/D3DMetalWineThread, which is not in Apple's published Wine tree). Next: lldb launch-attach to capture the faulting thread's full backtrace before the Wine debugger dialog.

## 2026-10-10: CodeWeavers Wine source (PhoenicisOrg/winecx mirror of media.codeweavers.com/pub/crossover/source, tag winecx-25.1.0, 2025-09-13)
- [obs] dlls/ntdll/unix/loader.c:1176-1260 "CW HACK 22434": loads libd3dshared from CX_APPLEGPTK_LIBD3DSHARED_PATH, only on macOS 14+, registers every native PE module. Our port matches this part.
- [obs] dlls/ntdll/unix/unix_private.h:588-620 "CX Hack 23015": GPT_ABI_WRAPPER / GPT_IMPORT. Each entry below gets two entry points: sysv_<name> and an ms_abi msthunk_<name>. The wrapper inspects the return address and calls the msthunk when the caller is inside libd3dshared's __TEXT, otherwise sysv. Wrapped: NtCreateThreadEx, NtClose, NtCreateSemaphore, NtReleaseSemaphore, NtCreateEvent, NtSetEvent, NtResetEvent, NtClearEvent, NtPulseEvent (dlls/ntdll/unix/thread.c:1312-1454, server.c:1898-1949, sync.c:309-673).
- [obs] dlls/winemac.drv/d3dmetal.c: CodeWeavers' own macdrv_functions table for D3DMetal (404 lines), with Wine-side wrappers for window/registry/display calls.
- [obs] Thread creation differs from Wine 11.15: CW 25.1 uses an explicit pipe + virtual_alloc_teb + pthread_create with its own kernel stack. Our crash is a thread with no Wine thread record, which fits a thread path that skips the CW setup.
- [obs] Building the CW tree on this Mac fails in the host tools (tools/widl winnt.h: __aarch64__ branch selected, typedef conflicts), even with clang -arch x86_64 -std=gnu11 (tested: the flags give x86_64). Not solved; the cause is still open.
- [next] Option A: finish the CW build (fix the host-tool header conflict, perhaps by building tools with a native x86_64 toolchain or a Rosetta shell), then use its ntdll.so + winemac.so as the D3DMetal engine and rebuild the detour for the new hashes.
- [next] Option B: port the GPT_ABI_WRAPPER shim and the CW thread creation path into our 11.15 ntdll (smaller diff, unbuilt).

## 2026-10-10 Option A progress: CodeWeavers Wine 25.1 source now BUILDS on macOS 27
- Source: PhoenicisOrg/winecx (mirror of media.codeweavers.com/pub/crossover/source), tag winecx-25.1.0, scratch/winecx.
- Root cause of the earlier build failure: configure's check "whether we need to define __aarch64__" returns yes on this Apple Silicon host even with CC="clang -arch x86_64", and adds -D__aarch64__ to every compile, selecting winnt.h's ARM64 branch. Fix: pass ac_cv_cpp_def___aarch64__=no to ./configure.
- Working configure: PATH="/opt/homebrew/opt/bison/bin:/opt/homebrew/opt/flex/bin:$PATH" ./configure --enable-win64 --enable-archs=x86_64,i386 --without-x --without-freetype CC="clang -arch x86_64 -std=gnu11" OBJC="clang -arch x86_64" ac_cv_cpp_def___aarch64__=no; then make -k -j (4 test programs fail to link with mingw: harmless).
- Result: make -k install DESTDIR=scratch/winecx-install prefix=/wine produced bin/wine, bin/wineserver, lib/wine/{x86_64-windows 987, i386-windows 1047}, 30 unix libs incl. ntdll.so + winemac.so (all x86_64). Unix libs land in lib/wine/aarch64-unix and must be renamed to x86_64-unix.
- Not done: add D3DMetal (lib/external + redist dlls/sos from the user's GPTK dmg) and run with CX_APPLEGPTK_LIBD3DSHARED_PATH set. Auto mode blocked the combined mount+copy step.
- Then still needed for the Steam path: rebuild lsteamclient/steam.exe against this tree (WINE_SRC), resolve+build ntdll detour for the new ntdll.dll hashes, pin the new build in SupportedRunner/NtdllPatcher, rebuild the app.

## 2026-10-10 CodeWeavers Wine 25.1 as a D3DMetal engine — results
- [obs] Runtime fixes for the scratch install (scratch/winecx-install/wine):
  - CW hard-codes the loader name "wineloader" (loader.c:500, CW HACK 22144) -> add bin/wineloader (hard link to bin/wine); WINEDLLPATH must be set.
  - D3DMetal: copy GPTK redist lib/external + x86_64-windows dlls + x86_64-unix sos, and symlink lib/wine/x86_64-unix/D3DMetal.framework -> ../../external/D3DMetal.framework (else "Failed to dlopen D3DMetal", shared.mm:1629). Set CX_APPLEGPTK_LIBD3DSHARED_PATH.
- [obs] **God of War run directly on this Wine + D3DMetal: no libsystem_pthread crash, no assertion.** The game exits without Steam (expected: no Steam bridge in a direct run). Prefix boots (785 system32 files).
- [obs] Steam bridge compatibility: lsteamclient.so needs ntdll_get_dos_file_name / ntdll_get_unix_file_name (Wine 11 exports). Added to the CW tree (winemac-patch/0003-*.patch) on top of its own unix_to_nt_file_name / nt_to_unix_file_name; rebuilt ntdll.so exports both. lsteamclient.dll's 5 ntdll.dll imports + __wine_unix_call_dispatcher all present.
- [obs] Detours: resolve.py (needs capstone; .venv) resolves both arches. i386 detour32-cxwine-25.1.bin builds and applies cleanly. x86_64: resolver picks hook 0x45567 "test r12,r12" (3 bytes, followed by je) -> apply.py asserts (needs >=5 bytes).
- [inf] Proposed x86_64 site: 0x45579 "mov r8d,[r13+0x34]; test r8d,r8d" (7 bytes, no relative branches, reached on both paths, wm in rbx, load_path rsp+0xc0, resume 0x45580; shim replays stolen bytes last so flags survive for the following je). Building that payload was blocked by auto mode; needs the user to run it or allow it.
- Remaining after the detour: runner layout (CrossOver-shaped bundle, loader at lib/wine/x86_64-unix/wine + bin/wineloader), RunnerBuild/NtdllPatcher pins, app rebuild, then the God of War test through Steam.
