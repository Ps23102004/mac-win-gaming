<!-- workflow wf_1f2a9d3f-60c, adversarially verified: 47 claims ok, 8 corrected -->

# engine.md: what a Wine build must provide to be a NotProton runner

Scope: `src/engine` @ `fa62e6d` (free-engine). [obs] means seen in source. [inf] means inferred. [unk] means not verifiable from source.

## 1. Identification (hash-pinned)

| Gate | Pin | Where |
|---|---|---|
| Engine identity | sha256 of `lib/wine/x86_64-unix/wine` selects the build. `Contents/Info.plist` must also have a readable `CFBundleShortVersionString` | CrossOverSource.swift:127-145, :163-165; SupportedRunner.swift:219-221 [obs] |
| Clone check | Loader hash, plus the clean `ntdll.dll` hash for each pinned arch | RunnerInstaller.swift:268-282; CrossOverSource.swift:167-186 [obs] |
| Patch output | `patchedNtdll` for each arch, or "Nothing was written" | NtdllPatcher.swift:610-652; RunnerPatcher.swift:50-64 [obs] |
| Detour payload | `.bin` sha256 | NtdllPatcher.swift:573-599 [obs] |
| Free engine | Archive sha, DXMT archive sha, 9 DXMT file hashes, `winemac.so` hash | FreeEngine.swift:40-68, :88-92, :165-169 [obs] |

- `unpack` writes `CFBundleVersion = release.build` (FreeEngine.swift:179-186) [obs].
- The runner directory `runners/crossover-<id>` and the `byBuild` key both use `RunnerBuild.id`, which is `bundleVersion[-flavor]` (SupportedRunner.swift:36; SupportPaths.swift:47-49; NtdllPatcher.swift:290-292) [obs]. The free engine has no flavor, so its id equals its `bundleVersion`.

## 2. Layout (`CX_ROOT = runners/crossover-<id>/CrossOver`, compat_run.sh:38)

- The bundle is CrossOver-shaped: `<X>.app/Contents/SharedSupport/CrossOver` (SupportPaths.swift:51-53). `unpack` moves `wineTree` there and writes `Info.plist` (FreeEngine.swift:152-186) [obs].
- `lib/wine/x86_64-unix/wine` is the loader. `aarch64-unix/wine.app/Contents/MacOS/wine` is used only for non-Rosetta flavors (compat_run.sh:45-54) [obs].
- The server is `bin/wineserver`, falling back to `bin/wineserver-x86`, or `-arm64` for FEX (compat_run.sh:47-52) [obs].
- `share/wine/wine.inf` is part of the template identity (compat_run.sh:709-719) [obs].
- ntdll anchors [obs]:
  - x86_64 needs `.pdata` and the `build_module`/`alloc_module` strings, with one `alloc_module` call inside `build_module` (resolve.py:256-281).
  - i386 needs the `build_module` string and a `test byte [reg+0x37],1` MODREF gate (resolve.py:352-369).
- Optional: `lib64/apple_gptk/external/libd3dshared.dylib` sets `CX_APPLEGPTK_LIBD3DSHARED_PATH`. The source comment says this is for Rosetta thread-state (compat_run.sh:40-43) [obs].
- Loaders that are not hardened are left alone. Hardened ones get the dyld entitlement, and those with the restricted entitlement are skipped (RunnerPatcher.swift:144-170, :245-256) [obs].

## 3. ntdll detour

- `WINEDLLOVERRIDES` gets `steamclient=n;steamclient64=n;lsteamclient=b` appended (compat_run.sh:1096) [obs].
- How the detour works [obs]:
  - It hooks `build_module` (detour.c:164-182) and loads `lsteamclient.dll` (:44-57).
  - It jumps every matching sc64 export into lsteamclient and stubs the entry point (:109-141).
  - It sets `LDR_DONT_RESOLVE_REFS` on the module (:181).
- Rationale: games load steamclient by absolute path [unk].
- Each build needs [obs]:
  - A hook RVA with its stolen bytes.
  - A cave, or an appended `.npdet` section (NtdllPatcher.swift:255-287, :411-453).
  - Exports: x64 needs `LdrGetDllHandle`, `LdrLoadDll` and `NtProtectVirtualMemory` (detour.c:8-17). i386 also needs `NtOpenFile`, `NtReadFile` and `NtClose` (detour32.c:13-26; resolve.py:110-111).
- `WINE_MODREF` offsets are hard-coded: x64 uses 0x30/0x60/0x68 (detour.c:37-38, :148) and i386 uses 0x18/0x24/0x30/0x34 (detour32.c:56-59) [obs].
  - Moving the x64 offsets or the i386 base/name offsets breaks the detour silently [inf].
  - Moving the i386 flags offset makes resolve.py exit (resolve.py:359-368) [obs].
- resolve.py handles both 11.15 and 11.0 flag bits (resolve.py:371), and since the free-engine commit it also handles rbp-relative spills [obs].

## 4. `winemac.so` `macdrv_functions`

- DXMT's `winemetal.so` finds `macdrv_functions` with `dlsym`. Upstream Wine hides it, so DXMT gets no swapchain (winemac-patch/README.md:3-6) [obs].
- `dxmt_export.c` [obs]:
  - Exports a 9-slot table (:64-88).
  - Hands DXMT a copy of `win_data` with `client_cocoa_view` at +0x18 (:17-24).
  - Creates a client surface on demand (:32-38).
- It includes private `macdrv.h` (:15) and is built from the wine-11.15 source (README.md:8-19) [obs]. It is therefore engine-specific [inf].
- The bundled `winemac.so` is installed only when the DXMT archive is unpacked (FreeEngine.swift:96-105, :162-175). `install()` always fetches that archive (:129-135) [obs].
- maxyme's D3DMetal bridge is in `overlay-shim.dylib`, not in `winemac.so` [obs]:
  - Its slot order matches, but slot 3 is a no-op.
  - It also uses `client_cocoa_view` at +0x18 (overlay_shim.m:931-934, :1079-1089).
- One `winemac.so` serving both DXMT and D3DMetal is plausible [unk]. Symbol precedence when both export the table is unchecked.

## 5. Bridge ABI coupling

- One bridge is copied into every engine (RunnerPatcher.swift:11-26, :121-142) [obs].
- `lsteamclient.so` links `@rpath/ntdll.so` and imports exactly 11 symbols from it [obs, `nm -m` on scratch/wine-build-dual/dlls/lsteamclient/lsteamclient.so]:
  - `NtClose`, `NtCreateKey`, `NtQueryInformationToken`, `NtSetValueKey`
  - `__wine_dbg_{header,output,strdup}`
  - `ntdll_get_{dos,unix}_file_name`, `ntdll_umbstowcs`, `ntdll_wcstoumbs`
- The x86_64 PE half imports these from ntdll: `LdrGetDllHandle`, `NtQueryVirtualMemory`, `RtlFindExportedRoutineByName`, `RtlImageNtHeader` and `_vsnprintf`. It also references `__wine_unix_call_dispatcher` [obs, objdump].
- setup-wine-tree.sh:10-12 warns about ntdll server-protocol vintage. NotProton patches each engine's own ntdll, though (NtdllPatcher.swift:602-604, :669) [obs], and `lsteamclient.so` reaches the server only through ntdll.so [inf].
- The real coupling is the ntdll.so export set and calling convention (README-GPTK4.md:40-41), the unix-call ABI, and the unix arch (setup-wine-tree.sh:14-17) [inf].
- CX 26.3 is Wine 11.0 vintage (resolve.py:47 tests bit 1, compared with :371) [inf]. That the shared bridge actually runs there is [unk].

## 6. DXMT pins

- Pinned files: `d3d10core`, `d3d11`, `dxgi` and `winemetal` for x64 and i386, plus `x86_64-unix/winemetal.so`. `nvapi64` and `nvngx` are excluded (FreeEngine.swift:47-66) [obs].
- There is no d3d12 and no aarch64-unix pin, and the source describes DXMT as D3D10/11 only (FreeEngine.swift:20-23) [obs].
- `winemetal.dll` is copied into prefixes on launch (compat_run.sh:959-977, called at :1093) [obs].

## 7. Port defects

- **11.15 has no `tools:`** (SupportedRunner.swift:202-216; default `[]` at :31). `tools(for:)` emits only `build.tools` (:94-101), so `CompatToolList.sync` and the run-script loop create nothing for it (RunnerSetup.swift:85-93) [obs]. The engine therefore cannot be picked in Steam [inf].
- **The tests reference a symbol that only exists in the fork.** FreeEngineTests.swift:36 calls `CrossOverLicense.freeBuild`, which is defined only in the fork (fork CrossOverLicense.swift:38, :137). Here the free-build gate is at RunnerSetup.swift:38 and :71 [obs].
  - The test target fails to compile [inf].
  - FreeEngineTests.swift:63 also expects `check()` to report the free engine as licensed. The call site is noted only; license internals were not analyzed.

## 8. Adding an engine

1. **FreeEngine.swift:40-68**: add a new release. A possible `wineTree` is `Wine Crossover.app/Contents/Resources/wine` (setup-gptk4.sh:120) [inf]. `current` is used at SystemStatus.swift:365, :373 and StatusView.swift:542-550.
2. **SupportedRunner.swift:110-217**: add a `RunnerBuild` with hashes, `isFree`, and **`tools:`**. Add the tool to `toolPreference` (:73-76).
3. **NtdllPatcher.swift:54-288**: add `byBuild[id]` from `resolve.py --sh`, then build the payloads. Check the MODREF offsets by hand (detour.c:37-38, :148; detour32.c:56-59).
4. **Package.swift:41-43**: add the `.bin` and `winemac-<id>.so` resources.
5. **winemac-patch**: rebuild it and check the fields used at dxmt_export.c:28-48.
6. **DXMT**: re-check `winemetal.so` against the new engine [inf].
7. **Developer-tool pins**: resolve.py:13-109, apply.py:12-26 and build-ntdll.sh:16-44 all lack 11.15 [obs].
8. **Tests**: FreeEngineTests.swift:21 expects exactly one free build.
9. **Bridge**: check the 11 ntdll.so and 5 PE ntdll imports against the new engine. If any are missing, rebuild with `WINE_TAG`/`WINE_COMMIT` (setup-wine-tree.sh:24, :27) and register-components.diff (:73). RunnerPatcher.swift:121-142 has no per-engine bridge.
10. **compat_run.sh**: `WINEMSYNC` is forwarded and persisted (:886-901), and the UI has an MSync toggle (webpatch.c:221) [obs]. For D3DMetal, it is [unk] whether `CX_*` variables (compat_run.sh:40-43; `CX_GRAPHICS_BACKEND` at webpatch.c:212) work outside CrossOver. maxyme uses `lib/external` plus a symlink in x86_64-unix (setup-gptk4.sh:325-337).

## 9. wine-crossover FOSS as a free engine

- **Possibly, on a Wine 11.x base** [inf]:
  - It would ship its own ntdll.so and wineserver.
  - The bridge's ABI needs must hold (§5).
  - msync would come from the engine; NotProton only forwards the variable [unk].
- **Not maxyme's base** (CX 23.7.1, Wine 8.0.1; README-GPTK4.md:19) [obs]:
  - It lacks the needed ntdll.so exports and uses the SysV ABI rather than ms_abi (README-GPTK4.md:39-41).
  - Its `ntdll_compat` shim returns STATUS_NOT_IMPLEMENTED for path conversion (setup-gptk4.sh:439-447) and 0 for the string conversions (:449-455). Debug output still goes to stderr (:434-437).
  - It copies lsteamclient in as `steamclient64.dll` (setup-gptk4.sh:363-370), sidestepping the detour [inf].
- Which Gcenx release is CX 26 or later and carries msync [unk].

## 10. Strategy

1. Keep WineHQ 11.15 + DXMT, after fixing `tools:` and the test.
2. Add wine-crossover FOSS (Wine 11.x, Rosetta, hash-pinned):
   - Patch its `macdrv_functions` the same way.
   - Use DXMT for D3D10/11.
   - Get D3DMetal from the user's own GPTK, as maxyme does (setup-gptk4.sh:196-337). Whether it can be redistributed is [unk].
   - Default `WINEMSYNC=1` only for this engine.
3. Defer FEX: DXMT pins only x86_64-unix (FreeEngine.swift:56), and the free build has no aarch64 pins (SupportedRunner.swift:207-214).

## Unverifiable (open)
- The detour is needed because games load steamclient by absolute path, which DLL overrides cannot redirect. No source states this rationale.
- The same 11.15-built bridge runs at runtime on CX 26.3 and CX 27. Source only shows that one bridge is copied into every build (RunnerPatcher.swift:121-142) and that 26.3 is Wine 11.0 vintage (resolve.py:47 tests bit 1, compared with :371).
- One patched `winemac.so` serves both DXMT and D3DMetal at runtime. The layouts match, but maxyme exports a second `macdrv_functions` from overlay-shim.dylib, and which one `dlsym(RTLD_DEFAULT)` resolves first was not checked.
- D3DMetal cannot be bundled under Apple's license. No license text is in these repos.
- Which Gcenx wine-crossover release is CX 26 or later, and whether it carries msync.
- Whether a non-CrossOver Wine honours `CX_APPLEGPTK_LIBD3DSHARED_PATH` (compat_run.sh:40-43) or the `CX_GRAPHICS_BACKEND` selector (webpatch.c:186,212).
- Whether `WINEMSYNC` has any effect on WineHQ 11.15. compat_run.sh only forwards it.
