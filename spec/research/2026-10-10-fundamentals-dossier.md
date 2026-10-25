## crossover-fundamentals
Summary: How CrossOver works, and what it does for D3DMetal. CrossOver is CodeWeavers' Wine plus about 180 marked CW/CX hacks plus closed pieces. The closed pieces are the native ARM64 GUI, the Python bottle tools, the `bin/wine` wrapper and `cxcompatdb.so`, which is the per-game database added in CX 25. Each bottle stores its settings as environment variables in `cxbottle.conf`. Wine itself, wineserver, every unix library and D3DMetal run as x86_64 under Rosetta.

D3DMetal integration rests on five LGPL pieces in winecx:
1. **CW HACK 22434.** ntdll.so loads libd3dshared from `CX_APPLEGPTK_LIBD3DSHARED_PATH` (macOS 14 or later only) and registers every non-builtin PE module as a non-native code region.
2. **CX Hack 23015.** Nine ntdll.so syscalls (NtCreateThreadEx, NtClose and the event and semaphore calls) get two ABIs. The ms_abi thunk is used when the caller's return address falls inside that libd3dshared image's `__TEXT`.
3. **CW HACK 22435.** ntdll.dll exports `__wine_unix_call` for Apple's PE DLLs.
4. **winemac.drv/d3dmetal.c.** A 24-slot, 192-byte `macdrv_functions` table that rebuilds the Wine 7.7 window-data layout (120 bytes) for D3DMetal.
5. **Hooks for cxcompatdb.so (CW Hack 24067).** Exported `prepend_dll_path`, `add_load_order_override`, `KeServiceDescriptorTable` and `simulate_writecopy`. `cxcompatdb.so` is closed; it switches the graphics backend per process.

`CX_GRAPHICS_BACKEND` is never read by Wine source. Apple's own 2023 drop was CrossOver 22.1.1 plus Apple's glue:
- the non-native-region hook, with a hard-coded `@rpath`
- a `macdrv_functions` table pointing straight at Wine 7.7's functions
- an atiadlxx stub
- media and gaming-input backports

CodeWeavers later rebuilt that glue in its own tree.

Three findings matter most for the user:
- **The white dots are not something our free engine lacks.** Stock CrossOver 26 Preview with D3DMetal, DLSS and MSync shows "snowfall rendered as white dots on characters" (Truwa, 2025-09-08). GPTK wine-7.7 shows white dot noise too (AppleGamingWiki). CrossOver does not fix them. Apple's licence forbids modifying D3DMetal, so DXMT is the only open place where a code-level fix is possible.
- **Our D3DMetal install differs from Apple's layout.** Apple ships the six `x86_64-unix/*.so` files as symlinks to `external/libd3dshared.dylib`, which makes them one image. In our runner there are three separate files (inodes): the .so hard-link group, `nvapi64.so`, and the `libd3dshared.dylib` that ntdll loads. So CW's ABI wrapper and the region list probably bind to an image the game never uses. This may be why `D3DM_WINE_UNIX_CALL=1` was needed.
- **Cheap levers we are not using.** CrossOver exposes all of these:
  - MSync: built into our winecx, but GoW runs with `WINEMSYNC=0`.
  - MetalFX DLSS: `nvngx` is not renamed or copied, and the engine path skips the nvapi/nvngx overrides.
  - `D3DM_MAX_FPS` frame cap.
  - `WINENCPU` CPU cap (CW HACK 24711).

What our engine lacks versus a stock CrossOver bottle, by impact on games:
1. The per-game compatibility database (`cxcompatdb.so`). A free stand-in can use CW's exported hooks.
2. The newer CX 26.3 / Wine 11.0 base. It adds XGETBV emulation (23427), a heap-zero switch (23394), reworked D3DMetal/DXMT client surfaces, and Tahoe and game fixes.
3. Libraries left out of our build: FreeType, GnuTLS/schannel, Vulkan/MoltenVK (so no DXVK or vkd3d), GStreamer/FFmpeg and SDL2.
4. Working DLSS through MetalFX.
5. Apple's one-image libd3dshared layout.
6. Per-bottle backend switching inside one runner.

ARM64/FEX: CrossOver's ARM64 preview has no D3DMetal, and D3DMetal ships x86_64 only. Apple says macOS 28 keeps Rosetta only for "certain older, unmaintained games". A self-signed FEX build reportedly cannot get the cross-architecture entitlement (community claim). Long term, DXMT is the only Metal path.
Findings:
  - [F1] (obs, community, 2025-09-08) Stock CrossOver 26 Preview with D3DMetal (GPTK 3b4), DLSS and MSync renders God of War snowfall as white dots on characters, and the tester reports no fix. The same tester found D3DMetal with DLSS faster than DXMT for GoW (above 45 fps on a base M4 at 1080p with DLSS Balanced) and DLSS better than FSR.
      evidence: YouTube 'God Of War, Mac Mini M4, CrossOver, DLSS: Performance test', description: 'Visual Issue: It seems snowfall is rendered as white dots on characters, and unfortunately there is no fix.'
      source: https://www.youtube.com/watch?v=QlFfx2u0ioc
      status: VERIFIED
  - [F2] (obs, community, 2026-10-10) AppleGamingWiki rates GoW 'Playable' on GPTK wine-7.7 through Heroic, with 'Some white dot noise on characters in low light scenes'. CrossOver 21.1 in 2022, before D3DMetal and before Rosetta could advertise AVX, was rated 'works perfectly at 1080p'. An M3 Pro on CX 24.0.4 got 60-80 fps.
      evidence: AppleGamingWiki God_of_War, macOS Compatibility table, Wine row and refs 1-2 (CX 21.1 on M1, 2022-02-08; CX 24.0.4 on M3 Pro, 2024-09-06)
      source: https://www.applegamingwiki.com/wiki/God_of_War
      status: VERIFIED
  - [F3] (obs, source-code, 2025-09-13) CW HACK 22434: ntdll.so reads CX_APPLEGPTK_LIBD3DSHARED_PATH. Only on Darwin 23 or later (macOS 14+) it dlopens that file RTLD_LOCAL and resolves register_non_native_code_region and supports_non_native_code_regions. It records that image's __TEXT range in libd3dshared_load_addr and libd3dshared_code_end. The PE loader then reports every non-builtin PE module through the unix call pe_module_loaded.
      evidence: dlls/ntdll/unix/loader.c:1176-1245 (getenv at :1201, sonoma_or_later :1185-1197, getsegmentdata :1219-1223); dlls/ntdll/loader.c:2286-2292
      source: ~/Developer/mac-win-gaming/scratch/winecx (tag winecx-25.1.0)
      status: VERIFIED
  - [F4] (obs, source-code, 2025-09-13) CX Hack 23015, GPT_ABI_WRAPPER: NtCreateThreadEx, NtClose, NtCreateSemaphore, NtReleaseSemaphore, NtCreateEvent, NtSetEvent, NtResetEvent, NtClearEvent and NtPulseEvent each get a sysv_ and an ms_abi msthunk_ body. The exported symbol checks the caller's return address against the libd3dshared __TEXT range from F3 and uses msthunk_ only inside that range. Our built ntdll.so contains all 9 msthunk_ and sysv_ pairs.
      evidence: dlls/ntdll/unix/unix_private.h:584-620; thread.c:1442-1454; server.c:1941-1949; sync.c:341-673; `nm` of runner lib/wine/x86_64-unix/ntdll.so lists _msthunk_Nt* and _sysv_Nt*
      source: ~/Developer/mac-win-gaming/scratch/winecx/dlls/ntdll/unix/unix_private.h
      status: unverified
  - [F5] (obs, source-code, 2025-09-13) CW HACK 22435 exports __wine_unix_call from ntdll.dll, commented 'Needed by D3DMetal PE DLLs'. winemac.drv/d3dmetal.c (Brendan Shanks, 2023) exports a 24-slot, 192-byte macdrv_functions table. It rebuilds the Wine 7.7-era 120-byte win_data snapshot, since Wine 10 moved to rects and dropped surface fields. Its registry, monitor and window slots call NtUser* functions and KeUserDispatchCallback.
      evidence: dlls/ntdll/loader.c:3916-3923, ntdll.spec:1767-1768; dlls/winemac.drv/d3dmetal.c:39-65 (C_ASSERT 192), :69-91 (C_ASSERT 120), :100-133, :376-401
      source: ~/Developer/mac-win-gaming/scratch/winecx/dlls/winemac.drv/d3dmetal.c
      status: unverified
  - [F6] (obs, source-code, 2023-06-06) Apple's GPTK Wine is CrossOver 22.1.1 plus Apple patches. GPTK 1.0 beta 1 changed 192 files against crossover-wine-22.1.1. The glue Apple wrote: a non-native-code-region hook that dlopens '@rpath/libd3dshared.dylib' with no environment gate, gs_patching_needed for libcef, a macdrv_functions table whose slots point directly at Wine 7.7 functions, an atiadlxx (AMD ADL) stub, windows.gaming.input and gamebar, Media Foundation/GStreamer backports, crypt32 and wintrust changes, and preloader_mac. CodeWeavers says it did not work with Apple on the toolkit.
      evidence: gh compare Gcenx/game-porting-toolkit 8a25c4e18a...ab4973d083 (files=192); apple-wine dlls/ntdll/unix/loader.c:1547-1584, :2507; dlls/ntdll/loader.c:2300, :3487; dlls/winemac.drv/macdrv_main.c:511-568; CW blog 2023-06-06: 'We did not work with Apple on this tool'
      source: https://github.com/Gcenx/game-porting-toolkit ; https://web.archive.org/web/2026id_/https://www.codeweavers.com/blog/mjohnson/2023/6/6/wine-comes-to-macos-apple-s-game-porting-toolkit-powered-by-crossover-source-code
      status: unverified
  - [F7] (obs, source-code, 2025-09-13) CodeWeavers rebuilt Apple's glue in its own tree. The library path is gated by an environment variable plus an OS check, where Apple hard-coded @rpath. CodeWeavers added the dual-ABI wrapper, the __wine_unix_call export and the d3dmetal.c compatibility shim. winecx 25.1 has no atiadlxx DLL even though D3DMetal reports an AMD GPU. CodeWeavers instead patches AMD-identity consumers: CW HACK 23042 (CS2's D3D9 driver version, with the comment 'D3DMetal reports the GPU is AMD') and CW HACK 23560 (Diablo IV GPU LUID taken from D3DMetal's dxgi).
      evidence: winecx dlls/ (no atiadlxx); dlls/wined3d/adapter_gl.c:3795-3799; dlls/setupapi/devinst.c:4499-4571
      source: ~/Developer/mac-win-gaming/scratch/winecx
      status: unverified
  - [F8] (obs, source-code, 2025-09-13) Hooks for the closed per-game database (CW Hack 24067): ntdll.so dlopens <ntdll_dir>/cxcompatdb.so at the end of start_main_thread, before the main exe's imports resolve. ntdll.so exports prepend_dll_path(), add_load_order_override(), KeServiceDescriptorTable and simulate_writecopy so that library can change DLL search paths, load order and syscall tables per process. cxcompatdb.so is not in the LGPL tree and not in our runner.
      evidence: dlls/ntdll/unix/loader.c:148, :377-397, :1266-1275, :2192-2205; dlls/ntdll/unix/loadorder.c:253-265; `ls` of runner lib/wine/x86_64-unix shows no cxcompatdb.so
      source: ~/Developer/mac-win-gaming/scratch/winecx/dlls/ntdll/unix/loader.c
      status: VERIFIED
  - [F9] (obs, community, 2026-09-23) No Wine source reads CX_GRAPHICS_BACKEND (grep of winecx 25.1 is empty). Users who checked CX 26.2.0 report:
- The bottle's [EnvironmentVariables] in cxbottle.conf holds CX_GRAPHICS_BACKEND=d3dmetal|dxmt|dxvk|wined3d (absent means Auto), WINEMSYNC=1, D3DM_ENABLE_METALFX=1 and DXMT_ENABLE_NVEXT=1.
- cxcompatdb.so applies the backend per process ('set_graphics_backend using d3dmetal').
- CrossOver's bin/wine wrapper exports ROSETTA_ADVERTISE_AVX=1 by default.
- Defaults are graphics Auto, MSync off and DLSS off.
      evidence: stoicswe/Endfield_FineWine issue #14 body (keys table and bullets); scripts/create-bottle.sh:18-24, :56-57; Procyon Crossover.swift:178-215 uses the same keys
      source: https://github.com/stoicswe/Endfield_FineWine/issues/14
      status: unverified
  - [F10] (obs, primary-doc, 2025-03-11) The CX 25 blog says: 'Auto' picks wined3d, DXMT, DXVK or D3DMetal from CodeWeavers' database. CrossOver 'can autoenable AVX for games that currently require ROSETTA_ADVERTISE_AVX=1'. DXMT 'offers especially good performance benefits for lower spec Macs'. Per-game overrides replaced CrossTies. The advanced-settings document calls the database proprietary.
      evidence: CW blog 'Experience next level gaming on Mac with CrossOver 25', sections 'More updates' and 'Less hassle'; support doc 'Advanced Settings in CrossOver Mac 26': 'its proprietary database on a per-game basis'
      source: https://web.archive.org/web/20260106083107id_/https://www.codeweavers.com/blog/mjohnson/2025/3/11/experience-next-level-gaming-on-mac-with-crossover-25 ; https://support.codeweavers.com/en_US/advanced-settings-in-crossover-mac-26
      status: unverified
  - [F11] (obs, local-log, 2026-10-10) Our D3DMetal install does not match Apple's. In Apple's redist, all six lib/wine/x86_64-unix/*.so files (d3d10, d3d11, d3d12, dxgi, nvapi64, nvngx-on-metalfx) are symlinks to ../../external/libd3dshared.dylib, so they load as one image, and that file is what CrossOver's CX_APPLEGPTK_LIBD3DSHARED_PATH names. In our runner they are three separate files: d3d10/11/12/dxgi/nvngx-on-metalfx are hard links to inode 112563869, nvapi64.so is inode 112563852, and lib/external/libd3dshared.dylib (the CX_APPLEGPTK_LIBD3DSHARED_PATH target) is inode 112565911.
      evidence: `ls -la` of mounted gptk-eval/redist/lib/wine/x86_64-unix (6 symlinks); `ls -lai` of runner lib/external/libd3dshared.dylib, lib/wine/x86_64-unix/{d3d11,nvapi64,nvngx-on-metalfx}.so
      source: ~/Library/Application Support/notproton/runners/crossover-cxwine-25.1/CrossOver/lib/wine/x86_64-unix ; /private/tmp/claude-501/-Users-parthsingh/54265fde-afed-4e3e-9a2e-3324e9627dd4/scratchpad/gptk-eval/redist/lib
      status: VERIFIED
  - [F12] (inf, inference, 2026-10-10) Probable consequence of F11: the separate files load as separate images. If so, the address range that the ABI wrapper (F4) and the non-native-region list (F3) use belongs to a libd3dshared copy the game's D3D calls never run through. The D3DMetal code that does run (the d3d11.so copy) would then reach NtCreateThreadEx and the sync calls through the sysv path, and its region list would be empty. That would explain why the bring-up needed D3DM_WINE_UNIX_CALL=1 and the hard links. Not confirmed with vmmap during gameplay.
      evidence: Inference from F3, F4, F11 and spec/cxwine-d3dmetal-bringup.md item 6 ('Separate copies => only dxgi's copy initialised ... Also D3DM_WINE_UNIX_CALL=1')
      source: ~/Developer/mac-win-gaming/spec/cxwine-d3dmetal-bringup.md
      status: REFUTED: [inf] Partly sound, but not supported by evidence as worded. The bring-up note, item 6 (spec/cxwine-d3dmetal-bringup.md:13-15), says only that separate copies left only dxgi's copy initialised and that hard-linking fixed it. That shows dyld merges files that share an inode into one image, so d3d10, d3d11, d3d12, dxgi and nvngx form one image, not five. Nothing in that note links D3DM_WINE_UNIX_CALL=1 to the ABI wrapper or the region list. The ms_abi/sysv selection (CX Hack 23015, unix_private.h:584-614) does use only the __TEXT of the separately dlopened shim, inode 112565911, so calls whose return address is in d3d11.so's __TEXT take sysv. But (a) the game ran for an hour with no ABI-mismatch crash, which argues against Nt* calls with the wrong ABI actually happening. (b) register_non_native_code_region probably registers with the OS or Rosetta, since supports_non_native_code_regions is an OS-capability check. If so, the region list is process-wide and would not be 'empty'. That is unknown without disassembly, which is off-limits. (c) Nothing was confirmed with vmmap; no game process was running on 2026-10-10. | corrected: [inf, unverified] There are three D3DMetal shim images in our runner: the hard-link group (d3d10, d3d11, d3d12, dxgi, nvngx-on-metalfx), nvapi64.so on its own, and the libd3dshared.dylib that ntdll dlopens. CW's ABI wrapper therefore keys on an image that is not the one the game's d3d11/dxgi load. Whether that changes behaviour, including the need for D3DM_WINE_UNIX_CALL=1, is unknown. nvapi64.so being a separate image means it has its own statics, which is the same failure class as bring-up item 6, and it would bite once DLSS/nvapi is enabled. Test: make all six .so symlinks to ../../external/libd3dshared.dylib (Apple's layout), drop D3DM_WINE_UNIX_CALL=1, and confirm a single libd3dshared image with `vmmap <pid> | grep -i d3dshared` during gameplay.
  - [F13] (obs, source-code, 2026-10-10) MSync (mach-semaphore synchronisation by Marc-Aurel Zent; CrossOver 23.7 'now ship[s] with MSync which offers additional performance advantages') is compiled into our winecx 25.1 runner, and WINEMSYNC=1 enables it. WineHQ 11.15, the DXMT engine, has no msync, so WINEMSYNC did nothing in DXMT runs. GoW's last run logged 'sync: WINEMSYNC=0 from carried-over'.
      evidence: winecx server/msync.c:1-4, :432, :578; dlls/ntdll/unix/msync.c:427; esync.c:61 (esync off when msync on); WineHQ 11.15 server/ has inproc_sync.c and no msync.c; notproton-run.log:462; CW blog 2023-11-27 'CrossOver 23.7 is a performance badass'
      source: ~/Developer/mac-win-gaming/scratch/winecx/server/msync.c ; ~/Library/Application Support/Steam/steamapps/compatdata/1593500/notproton-run.log ; https://web.archive.org/web/20260213075446id_/https://www.codeweavers.com/blog/mjohnson/2023/11/27/crossover-237-is-a-performance-badass
      status: unverified
  - [F14] (obs, local-log, 2026-10-10) MetalFX 'DLSS' is not set up on our engine path:
- The runner and the prefix system32 contain nvngx-on-metalfx.dll/.so but no nvngx.dll. Apple's Read Me says to rename them to nvngx and copy nvngx.dll and nvapi64.dll into system32.
- compat_run.sh sets the nvapi64,nvngx override and the D3DM_* defaults only when np_backend=d3dmetal, but NOTPROTON_ENGINE sets np_backend=engine.
GoW ships nvngx_dlss.dll. So sparkle-ab.sh's 'metalfx:on' toggle cannot take effect.
      evidence: compat_run.sh:91-104 (np_backend=engine), :1167-1172; `ls` of pfx/drive_c/windows/system32 (nvngx-on-metalfx.dll, no nvngx.dll); gptk4-readme.txt 'Prepare your environment'; GodOfWar/ contains nvngx_dlss.dll; tools/sparkle-ab.sh toggle metalfx
      source: ~/Developer/mac-win-gaming/src/engine/dylib/feats/compat_run.sh
      status: unverified
  - [F15] (obs, local-log, 2026-10-10) Our cxwine-25.1 build leaves out several libraries that CrossOver ships:
- FreeType: configured --without-freetype.
- GnuTLS: 'no schannel support' and bcrypt encryption unsupported.
- Vulkan/MoltenVK: the game log says 'Wine was built without Vulkan support', so DXVK, wined3d-Vulkan and vkd3d are unavailable.
- GStreamer and FFmpeg: no Media Foundation video.
- SDL2: CW HACK 19629, PS4/PS5 Bluetooth rumble, lives in bus_sdl.c.
- Kerberos and NTLM.
CrossOver ships MoltenVK, vkd3d and GStreamer support.
      evidence: scratch/winecx/config.log:7 (invocation); winecx-configure2.log summary lines; notproton-wine.log:8,12,18,22,29; winecx dlls/winebus.sys/bus_sdl.c:1156; CX changelog 25.0.0 / 23.5.0
      source: ~/Developer/mac-win-gaming/scratch/winecx-configure2.log ; ~/Library/Application Support/notproton/launchers/1593500/notproton-wine.log
      status: unverified
  - [F16] (obs, source-code, 2026-07-21) CrossOver 26.3 sources (Wine 11.0) are public. crossover-sources-26.3.0.tar.gz is 149,054,023 bytes, last-modified 2026-07-21; 26.0.0 and 26.1.0 are also there. A git import exists as tag winecx-26.3.0 in dappermint/winecx. Against our 25.1 ntdll it adds:
- CW HACK 23427: XGETBV emulation that reports xcr0=0xe7 (AVX and AVX-512) under Rosetta on macOS 15+.
- CW Hack 23394/23427: WINE_HEAP_ZERO_MEMORY=1, a switch that zero-fills heap allocations.
- A reworked MXCSR fix.
- d3dmetal.c changes: a client surface for each D3DMetal/DXMT swapchain, with the comment 'D3DMetal/DXMT both call it'.
      evidence: curl -I media.codeweavers.com/pub/crossover/source/crossover-sources-26.3.0.tar.gz; dappermint/winecx@winecx-26.3.0 VERSION 'Wine version 11.0'; 26.3 signal_x86_64.c:2001-2033, :3014-3016; ntdll/loader.c:5102-5107; winemac.drv/d3dmetal.c:104-136
      source: https://github.com/dappermint/winecx/tree/winecx-26.3.0
      status: unverified
  - [F17] (obs, source-code, 2025-09-13) Rosetta-specific CPU fixes in CW Wine that WineHQ 11.15, the DXMT engine, lacks:
- CW Hack 24256/24265: MXCSR in signal contexts is wrong under Rosetta, and 'On the M3, Rosetta will restore mxcsr to the initial, incorrect value'. A thunk restores it after a SIGSYS syscall.
- CW HACK 22131: fakes success for debug registers.
- CW HACK 20186: treats CET instructions as NOP.
- CW HACK 18947: forces Rosetta to retranslate code written from another process.
- CW Hack 24945: handles write faults on W|X pages.
- CW HACK 20760: wow64 lretq race.
- CX HACK 21217: wineserver fakes debug registers.
The machine is an M3 Pro.
      evidence: winecx dlls/ntdll/unix/signal_x86_64.c:85-88, :457-459, :936-941, :1047-1050, :1783-1800, :2108-2110, :2360-2410, :2689-2698; virtual.c:4089-4097, :6284-6300; wow64cpu/cpu.c:248; server/mach.c:176,277; WineHQ 11.15 signal_x86_64.c has no proc_translated or xgetbv code
      source: ~/Developer/mac-win-gaming/scratch/winecx/dlls/ntdll/unix/signal_x86_64.c
      status: unverified
  - [F18] (obs, source-code, 2026-10-10) CW/CX hack classes in winecx 25.1 (177 markers, 65 bug numbers):
- Game-relevant runtime: the Rosetta CPU fixes in F17; D3DMetal glue (22434, 22435, 23015, 23560, 23042); wined3d uses Vulkan for d3d10/11 on macOS (18311); render-area trim on tiled Apple GPUs (20098); a swapchain fix (23854); OpenGL fixes (23422, 24666); controllers (19629).
- Per-exe hard-coded game hacks: 24560 (PoE2 sets MVK_CONFIG_ADVERTISE_EXTENSIONS=0), 19134, 24309, 19355/19356 (GTA), 22901, 23741.
- Launcher fixes: binary patches to libcef (18582, 19114, 16900, 21548, 22584, 23854, 25737), 19252 (Ubisoft), 23881 (Battle.net), 23655/24199 (Rockstar, Epic).
- Environment knobs: WINENCPU (24711), __CX_UNIX_ variable promotion (24717), WINE_SIMULATE_WRITECOPY (22996), the cxcompatdb hooks (24067).
- macOS integration: 22310, 22144, 23950, 24141, 24152, 24270, 24472.
- 32-bit bottles: 20810, 21111.
- Office and productivity: 10006, 10834, 11688, 14391, 14911, 15766, 22631, 22800, 16933.
      evidence: grep 'CW HACK|CX HACK|CX Hack|CW Hack' over winecx (list saved to scratchpad/cxhacks.txt); e.g. process.c:888-925, system.c:1419-1430, wined3d/directx.c:3534-3536, adapter_vk.c:2571, context_vk.c:2877
      source: /private/tmp/claude-501/-Users-parthsingh/54265fde-afed-4e3e-9a2e-3324e9627dd4/scratchpad/cxhacks.txt
      status: unverified
  - [F19] (obs, source-code, 2026-10-10) CW HACK 24711 adds a WINENCPU environment variable that caps the processor count Wine reports, and keeps cache sharing consistent with it. This M3 Pro has 12 cores (6 performance, 6 efficiency). GoW ships libSceJobManager.dll, a port of the PS4 job manager.
      evidence: winecx dlls/ntdll/unix/system.c:1221-1225, :1290-1297, :1419-1430; `sysctl hw.ncpu hw.perflevel0/1.physicalcpu` = 12/6/6; GodOfWar/ listing
      source: ~/Developer/mac-win-gaming/scratch/winecx/dlls/ntdll/unix/system.c
      status: unverified
  - [F20] (obs, primary-doc, 2026-07-27) Apple's GPTK 4.0b2 Read Me documents these knobs:
- D3DM_MAX_FPS: a frame cap, unset by default.
- D3DM_ENABLE_METALFX: DLSS served by MetalFX, macOS 26+.
- D3DM_SUPPORT_DXR: defaults to 1 on M3 and later.
- D3DM_MTL4: Metal 4 backend for the DX12 layer, default on for macOS 27.
- ROSETTA_ADVERTISE_AVX: defaults to 0.
The shader cache lives at $(getconf DARWIN_USER_CACHE_DIR)/d3dm/<game>/shaders.cache. CrossOver keeps the GPTK files under SharedSupport/CrossOver/lib64/apple_gptk/{external,wine}.
      evidence: gptk4-readme.txt sections 'Environment Variables', 'Prepare your environment', 'Troubleshooting', and the CrossOver replacement instructions
      source: /private/tmp/claude-501/-Users-parthsingh/54265fde-afed-4e3e-9a2e-3324e9627dd4/scratchpad/gptk4-readme.txt
      status: unverified
  - [F21] (obs, primary-doc, 2026-10-10) The GPTK licence does not forbid redistribution outright. §2A(iii) allows distributing the Apple Software 'solely for non-commercial purposes', and §2C allows the Framework or Redistributables to be distributed separately. §2D forbids modifying, decompiling or disassembling it. §2A(i) limits use to 'developing, testing, or evaluating video games'. Optimisations therefore have to stay outside D3DMetal: Wine, environment knobs, game settings, DXMT.
      evidence: gptk-eval/License.rtf §2A, §2C, §2D (text extracted with textutil)
      source: /private/tmp/claude-501/-Users-parthsingh/54265fde-afed-4e3e-9a2e-3324e9627dd4/scratchpad/gptk-eval/License.rtf
      status: unverified
  - [F22] (obs, primary-doc, 2026-07-31) CodeWeavers on ARM64, FEX and macOS 28:
- The July 2026 Mac ARM64 Preview ships a custom FEX for macOS. It is a universal build: ARM64 Wine needs macOS 26.5+, otherwise Intel Wine runs under Rosetta.
- 'No D3DMetal in this build'. DXMT is recommended, and the build includes ARM64 DXMT.
- Rosetta 2 'will be largely discontinued with macOS 28', and CrossOver 27 drops Intel Macs, macOS before Sonoma and 32-bit bottles.
Apple says that from macOS 28 Rosetta remains only 'for certain older, unmaintained games that rely on Intel-based frameworks'.
      evidence: CW blog 2026-07-31 'The right to bear ARM64 on Mac' ('Where we're going', 'What to test'); CW blog 2026-06-11 'What's in and what's out for CrossOver 27'; Owen Rudge PortJump blog 2026-06-19; Apple support 102527 'About Intel-based apps'
      source: https://web.archive.org/web/2026id_/https://www.codeweavers.com/blog/mjohnson/2026/7/31/crossover-preview-the-right-to-bear-arm64-on-mac ; https://support.apple.com/en-us/102527
      status: unverified
  - [F23] (obs, community, 2026-10-09) Community claims about the FEX route: D3DMetal ships x86_64 only. A free ARM64 Wine with FEX works, but it needs the com.apple.developer.cross-architecture-support entitlement for the low 4 GB of address space. CrossOver's ARM64 build has it; a self-signed binary with the same string is refused at exec. Our runner's D3DMetal and libd3dshared are x86_64 Mach-O.
      evidence: dappermint/winecx-gptk README, section 'what happens when rosetta goes'; `file` on runner lib/external/libd3dshared.dylib and D3DMetal.framework/Versions/A/D3DMetal
      source: https://github.com/dappermint/winecx-gptk
      status: unverified
  - [F24] (obs, community, 2026-10-09) Free CrossOver-derived engines exist:
- dappermint/winecx-gptk: CrossOver 26.3's diff (221 files against Wine 11.0) rebased onto Wine 11.19. It reports D3D12 through D3DMetal at FL 12_2, DXVK, msync and media on an M5, for the frankea/Whisky fork.
- Sikarugir engines: WineCX 23.7.1 and 24.0.7, and Sikarugir 10.0/11.0.
- Gcenx game-porting-toolkit cask 3.0-3, still a Wine 7.7 base.
      evidence: dappermint/winecx-gptk README; gh api Sikarugir-App/Engines release v1.0 assets; Gcenx/homebrew-wine Casks/game-porting-toolkit.rb version 3.0-3
      source: https://github.com/dappermint/winecx-gptk ; https://github.com/Sikarugir-App/Engines/releases/tag/v1.0
      status: unverified
  - [F25] (obs, primary-doc, 2026-07-21) CodeWeavers' public statements on D3DMetal and performance:
- CX 23.5 (2023-09-27): D3DMetal toggle added.
- CX 23.7: CS2 runs 'with great performance with D3DMetal'.
- CX 25: D3DMetal 2.1; DXMT gives 'especially good performance benefits for lower spec Macs'.
- CX 26.0 (2026-02-10): D3DMetal 3.0 and DXMT v0.72; fixes God of War Ragnarök, not GoW 2018.
- CX 26 settings document: DLSS through MetalFX — 'Many games run better with DLSS enabled, but some games do not'; MSync — 'Some applications run with better performance'.
None of these give numbers.
      evidence: CrossOver changelog (26.0.0, 25.0.0, 23.7.0, 23.5.0 entries); CW blogs of 2023-11-27, 2025-03-11, 2026-02-10; support doc 'Advanced Settings in CrossOver Mac 26'
      source: https://www.codeweavers.com/crossover/changelog
      status: unverified
  - [F26] (inf, source-code, 2026-10-10) Our launch injects macOS Steam overlay dylibs plus overlay_shim into the game process. The shim swizzles setRenderPipelineState:/endEncoding on AGX render encoders and hooks the MTL4 queue, so every game draw passes through it. Stock CrossOver has no such shim, yet still shows the dots (F1), so the shim cannot be their cause. It only adds per-draw CPU overhead.
      evidence: notproton-wine.log:41,47,64; overlay_shim.m:446-467 (hook_render_encoder), :474-506 (hook_set_pipeline_state), :603-614
      source: ~/Developer/mac-win-gaming/src/engine/overlay-shim/overlay_shim.m
      status: unverified
  - [F27] (obs, local-log, 2026-10-10) Wine's OpenGL wined3d also runs during the GoW session: two threads log GL_INVALID_FRAMEBUFFER_OPERATION from glClear in context_gl.c. Which component creates that wined3d device is unknown. The main renderer is D3DMetal: the AMD Compatibility Mode adapter is selected and the MTL4 queue is in use.
      evidence: notproton-wine.log:41,51,55,66-69
      source: ~/Library/Application Support/notproton/launchers/1593500/notproton-wine.log
      status: unverified
  - [F28] (obs, source-code, 2026-10-10) The Retina 'High Resolution Mode' is Wine's own Mac-driver RetinaMode registry value, not a CrossOver hack. CrossOver's toggle also reports 192 DPI. Our script already writes RetinaMode (NOTPROTON_RETINA, currently 0 for GoW) and AllowSetGamma=N.
      evidence: winecx dlls/winemac.drv/macdrv_main.c:62, :401-404; compat_run.sh:506-531; notproton-run.log 'video: RetinaMode=0'; support doc CX 26 'High Resolution Mode'
      source: ~/Developer/mac-win-gaming/scratch/winecx/dlls/winemac.drv/macdrv_main.c
      status: unverified
  - [F29] (inf, issue-tracker, 2026-07-31) The Whisky fork reports a Wine 11 build that loads GPTK 4.0b2 cleanly and then dies. Every process running D3DMetal code fails, with 'calling personality routine in system library not supported yet'. The reporter says CrossOver-derived builds carry the support needed. In winecx 25.1 that unwinder guard is identical to WineHQ's, so the reporter's root cause is unverified; only the observation that D3DMetal needs a CrossOver-derived Wine stands.
      evidence: frankea/Whisky issue #163; winecx dlls/ntdll/signal_x86_64.c:101-127 vs WineHQ 11.15 dlls/ntdll/signal_x86_64.c:120
      source: https://github.com/frankea/Whisky/issues/163
      status: unverified
Actions:
  - [A1] Stop tuning Wine and D3DMetal knobs to remove GoW's white dots, and record them as a known D3DMetal/DXMT issue on Apple GPUs. Stock CrossOver shows the same dots. Report it to Apple Feedback Assistant (the route the Read Me gives) with a gpucapture trace. Do code-level fix attempts only in DXMT, which is open source; for example, carry a local patch that turns off airconv fast-math.
      effect: No more test-and-tweak cycles on the engine. Effort goes where a fix is possible: DXMT source, or Apple. | cost: under 1 hour to record; DXMT patch work separate | risk: low | evidence: F1, F2, F21
  - [A2] Rebuild the runner's GPTK layout exactly as Apple ships it:
1. `ditto` redist/lib into lib/ (or lib64/apple_gptk/) so the six lib/wine/x86_64-unix/*.so files are symlinks to ../../external/libd3dshared.dylib, and CX_APPLEGPTK_LIBD3DSHARED_PATH names that same file.
2. Remove D3DM_WINE_UNIX_CALL=1 from profiles/1593500.env.
3. Retest the launch and compare CPU%.
4. Confirm with `vmmap <pid> | grep -i d3dshared` that only one image is loaded.
      effect: One D3DMetal image, so CW's ABI wrapper and non-native-region registration bind to the code that actually runs, as in CrossOver. May lower CPU and reduce reliance on a disassembly-found knob. | cost: 15 minutes plus one launch | risk: low; keep the old files and revert if the NULL call from bring-up item 6 returns | evidence: F3, F4, F11, F12
  - [A3] Enable MSync for GoW on the cxwine engine: set WINEMSYNC=1 in profiles/1593500.env, or write 1 to compatdata/1593500/notproton-msync.
      effect: Fewer wineserver round-trips for waits. Should lower CPU% and make frame pacing steadier. CrossOver offers this setting, and the CrossOver run that gave >45 fps had it on. | cost: 1 minute plus one launch | risk: low (CX 25.1.0 fixed Steam downloads with msync) | evidence: F13, F1
  - [A4] Set up MetalFX 'DLSS' on the engine path:
1. Rename nvngx-on-metalfx.so to nvngx.so and nvngx-on-metalfx.dll to nvngx.dll, as Apple's Read Me says.
2. Copy nvngx.dll and nvapi64.dll into the prefix system32.
3. Make compat_run.sh apply nvapi64,nvngx=n,b and D3DM_ENABLE_METALFX=1 when np_backend=engine and libd3dshared is present.
4. Pick DLSS Quality or Balanced in game.
      effect: The fastest GoW setup reported on Apple silicon (D3DMetal with DLSS, >45 fps on a base M4 at 1080p). Lower GPU and CPU load per frame, so less heat. Sharper output than the game's own upscaler (DLSS beat FSR). | cost: 30 to 60 minutes | risk: low; renaming files does not modify Apple's binaries | evidence: F14, F20, F1, F25
  - [A5] Thermal and CPU A/B on GoW, measured with MTL_HUD_ENABLED=1 and `top`:
(a) D3DM_MAX_FPS=60, then 45;
(b) WINENCPU=8, then 6, so the PS4 job manager starts fewer worker threads;
(c) ROSETTA_ADVERTISE_AVX=0. GoW ran in 2022, before Rosetta could advertise AVX, so it does not need AVX. This also removes AVX translation, a factor common to every dots report, as a variable.
      effect: Lower CPU% (now 230-290%) and lower temperature at similar fps. The AVX test settles a cheap, untested common factor behind the dots. | cost: about 6 launches | risk: low | evidence: F19, F20, F2, F9, F10
  - [A6] Write an open-source cxcompatdb.so of about 60 lines of C and install it next to ntdll.so. In a constructor it reads a per-exe environment variable or file and calls the exported prepend_dll_path() and add_load_order_override(). Keep Apple's DLLs in a separate directory, like CrossOver's lib64/apple_gptk/wine, instead of overwriting builtins.
      effect: CrossOver-style per-game and per-exe backend switching (D3DMetal, DXMT or wined3d) inside one runner, without cloned runner trees. The Steam client and helper processes can stay on builtins. | cost: half a day | risk: low-medium (a load-order mistake can make games fall back to wined3d) | evidence: F8, F9, F10
  - [A7] Move the engine source from CX 25.1 (Wine 10.0) to CX 26.3 (Wine 11.0), from crossover-sources-26.3.0.tar.gz (149 MB) or the dappermint/winecx winecx-26.3.0 tag. Re-run the existing steps: ac_cv_cpp_def___aarch64__=no configure, the ntdll_get_*_file_name patch, detour resolve and build, and the bridge ABI check.
      effect: Gains CW's latest Rosetta, D3DMetal and DXMT glue: XGETBV emulation (needed by AVX-checking games), the WINE_HEAP_ZERO_MEMORY switch (worth one test against the dots), reworked swapchain client surfaces, and Tahoe and game fixes. Matches what CrossOver users run today. | cost: 1 day | risk: medium (new hashes, new detour site, possible lsteamclient ABI drift) | evidence: F16, F17, F25
  - [A8] Reconfigure the cxwine build with the x86_64 libraries CrossOver ships: FreeType, GnuTLS, MoltenVK/Vulkan, GStreamer or FFmpeg, and SDL2. Pin and bundle them with @loader_path rewrites, the way winecx-gptk does.
      effect: Text and font rendering, TLS/schannel for launchers and online features, video playback and SDL controller support (including PS rumble). Adds DXVK on MoltenVK as a third, non-Metal-direct backend that can tell whether the dots come from the Metal translators. | cost: half a day to 1 day | risk: medium (x86_64 dependency closure under Rosetta) | evidence: F15, F24, F18
  - [A9] Plan for macOS 28. Keep DXMT, which has an ARM64 build, as a first-class path next to D3DMetal, because D3DMetal is x86_64-only and CrossOver's ARM64 build has none. Track whether Apple's 'older games' Rosetta exception covers Wine before investing further in x86_64-only work.
      effect: The free engine survives the Rosetta cut-off instead of depending on an x86_64-only closed component. | cost: planning only | risk: low | evidence: F22, F23
Unknowns:
  - Whether the separate libd3dshared images (F11) are loaded as distinct images at runtime, and whether that actually changes D3DMetal's behaviour or CPU use. Not checked with vmmap during gameplay.
  - What CodeWeavers' closed cxcompatdb database sets for God of War 2018 (Steam 1593500): backend, AVX, environment, DLL overrides. The database is proprietary and no GoW 2018 compatibility page is archived.
  - Whether CrossOver 26 sets ROSETTA_ADVERTISE_AVX=1 for every bottle or only per game. The CX 25 blog suggests per game from the database; a community check of CX 26.2 found the bin/wine wrapper defaults it to 1.
  - What D3DM_WINE_UNIX_CALL does exactly. Apple's Read Me does not document it; it is known only from earlier disassembly.
  - Root cause of the GoW white dots. They reproduce on stock CrossOver with D3DMetal and on GPTK wine-7.7. Not tested: DXVK on MoltenVK, ROSETTA_ADVERTISE_AVX=0, and WINE_HEAP_ZERO_MEMORY on CX 26.3.
  - Which component in the GoW process uses Wine's OpenGL wined3d, which produced the GL_INVALID_FRAMEBUFFER_OPERATION errors.
  - WineConf talks on CrossOver, Rosetta and D3DMetal could not be retrieved: wiki.winehq.org and gitlab.winehq.org sit behind the Anubis bot wall, and codeweavers.com behind Cloudflare. CodeWeavers blog posts were read through archive.org instead.
  - Whether Apple's macOS 28 Rosetta exception for 'certain older, unmaintained games' covers Wine-based runners.
  - Whether a self-signed ARM64 Wine with FEX can get around the 4 GB pagezero limit without Apple's cross-architecture entitlement. This is a community claim and was not tested.
Skeptic says missing:
  - Cheapest structural fix that was not proposed: copy Apple's documented layout exactly, with all six lib/wine/x86_64-unix/*.so as symlinks to ../../external/libd3dshared.dylib (gptk-eval/redist ls), replacing the hard links. That puts d3d11, dxgi, nvapi64, nvngx and the CX_APPLEGPTK_LIBD3DSHARED_PATH dlopen target into one image. This should be done before any DLSS/nvapi test, because nvapi64.so is currently a separate image with its own statics.
  - DLSS through MetalFX needs more than the nvngx rename. Per the GPTK4 Read Me, lines 35-38 and 48: D3DM_ENABLE_METALFX=1 (default 0, macOS 26 or later), renaming both nvngx-on-metalfx.so and .dll to nvngx.*, and copying nvngx.dll and nvapi64.dll into the prefix's system32. The engine path in compat_run.sh:1167-1172 never sets nvapi64,nvngx=n,b (np_backend=engine, not d3dmetal).
  - D3DM_MTL4 applies only to D3DMetal's DirectX 12 translation layer and defaults to 1 on macOS 27 (GPTK4 Read Me line 50). D3DM_MTL4=1 in profiles/1593500.env is therefore a no-op for GoW, which is DX11. It is not a lever.
  - D3DM_MAX_FPS (Read Me line 52) and MSync are the direct levers for the user's CPU and heat complaint (230-290% CPU). The run log shows 'sync: WINEMSYNC=0 from carried-over' on every launch, which is a persisted value and not a choice. Neither has been A/B-measured for frame-time consistency.
  - Evidence that dots predate Rosetta AVX advertising: r/macgaming 196psmy (2024-01-14, title only; Reddit blocks fetches) reports 'awful white particles' under Whisky, which ran D3DMetal 1.x on macOS 14. ROSETTA_ADVERTISE_AVX needs macOS 15 (Read Me line 46). That weakens AVX as the cause. A one-launch ROSETTA_ADVERTISE_AVX=0 A/B is still untested and cheap.
  - Possible game-intrinsic cause was not considered. A PS5 owner reports 'sparkling white dots ... for particular object' in both GoW 2018 and Ragnarok (https://www.youtube.com/watch?v=4chA6DFnY0E, 2022-11-09, community, single report). Combined with dots on DXVK (CX 24), D3DMetal (GPTK 1.x through 4b2) and DXMT, a native-Windows or Linux/Proton reference capture of the same low-light scene should come before more translation-layer work.
  - The definitive diagnostic route Apple documents: gpucapture on macOS 27 with MTL_CAPTURE_ENABLED=1 D3DM_DXIL_PROCESS_DEBUG_INFORMATION=1 (Read Me, 'Debugging your game with Metal debugger'). It requires System Integrity Protection to be disabled for Wine processes, a security setting the user must change themselves and turn back on afterwards.
  - Free prebuilt reference to A/B against our runner: Apple's Read Me names Gcenx's homebrew-wine and game-porting-toolkit casks (free, Apple's own layout). Running the same D3DMetal 4b2 there would separate our layout and packaging bugs from D3DMetal behaviour.
  - No log confirms that CW HACK 22434 actually ran: the 'Loaded libd3dshared.dylib, does support non-native code regions' TRACE needs WINEDEBUG on the ntdll unix module channel. Whether region registration happens in our runs is unverified.
  - Unanswered user questions remain: there is no comparison of how CrossOver tunes D3DMetal per game (its cxcompatdb entry for GoW, and the CodeWeavers compatibility page codeweavers.com/compatibility/crossover/god-of-war, could not be read) and no direct FPS benchmark of our runner against stock CrossOver on the same M3 Pro and scene.

## apple-gptk-docs
Summary: Angle: what Apple's own documentation and tools say. (1) Apple documents only five D3DMetal and Rosetta env vars: D3DM_SUPPORT_DXR, ROSETTA_ADVERTISE_AVX, D3DM_ENABLE_METALFX, D3DM_MTL4 and D3DM_MAX_FPS. Two more are for debugging: MTL_CAPTURE_ENABLED and D3DM_DXIL_PROCESS_DEBUG_INFORMATION. Apple documents no precision, NaN, fast-math or barrier knob, and D3DM_MTL4 and DXR apply only to the DX12 layer, so they do nothing for DX11 God of War. (2) Apple's documentation gives two concrete, untried leads on the sparkles. Metal Shader Converter 4.0 turns on a NaN/Inf optimisation by default; its opt-out is the flag IRCompatibilityFlagDisableNanInfOptimization, 1<<9. Apple's MetalValidation man page says that Inf/NaN written into vertex interpolants "incurs undefined GPU behavior", and MTL_SHADER_VALIDATION=1, with NAN_INF on by default, detects exactly that. This mechanism would hit both DXMT and D3DMetal on Apple GPUs. (3) Apple says plainly that performance in the evaluation environment is a translated baseline and that translation overhead and GPU idle gaps are expected. Apple's levers are the Metal HUD, MetalFX via DLSS, D3DM_MAX_FPS, full-screen direct-to-display and Game Mode. (4) The always-on Metal metrics on this Mac (metalperftrace, macOS 27) cover 11 God of War sessions. Sessions with GPTK counters are D3DMetal and the rest are inferred to be DXMT. CPU cost per frame is about the same on both, roughly 57–78 ms of CPU per frame and 1.5–3.2 cores. At the same 3008x1692 layer, GPU time per frame is also the same, 41.4 vs 41.5 ms, so that size is GPU-bound. D3DMetal paced frames worse: frame interval standard deviation 18.6 vs 5.5 ms, client present lateness 31 vs 20 ms, and 22.9 vs 28.9 fps. So "DXMT felt faster" is supported as smoothness and pacing, not as a CPU difference. (5) Licence EA18380 (dated 2023-08-17, the same since GPTK 1.1) grants use only "for the sole purpose of developing, testing, or evaluating video games". It does permit non-commercial distribution of the Framework and Redistributables (§2A(iii), §2C), which corrects the brief's claim that it forbids redistribution. It forbids modification and disassembly (§2D), and the earlier spec work that used disassembly of D3DMetal conflicts with §2D. Playing a game for fun is outside the literal purpose clause, although Apple's Read Me itself points end users to Gcenx's free casks and to CrossOver. Apple's own Wine was a Homebrew formula built from LGPL CrossOver 22.1.1 source, with launch scripts that defaulted to the HUD and ESYNC on. The GPTK 4 package ships no build scripts, even though its Read Me says it does.
Findings:
  - [F1] (obs, primary-doc, 2026-10-10) Apple's GPTK 4.0 beta 2 Read Me documents exactly 5 runtime env vars: D3DM_SUPPORT_DXR, ROSETTA_ADVERTISE_AVX, D3DM_ENABLE_METALFX, D3DM_MTL4 and D3DM_MAX_FPS. It documents 2 more for debugging: MTL_CAPTURE_ENABLED=1 and D3DM_DXIL_PROCESS_DEBUG_INFORMATION=1. It documents no knob for shader precision, NaN, fast-math, barriers or vendor ID. D3DM_EXE_OVERRIDE, D3DM_IGNORE_D3D11_RENDER_BARRIERS, D3DM_FORCE_RTZ_TEXWRITE and D3DM_WINE_UNIX_CALL are undocumented by Apple.
      evidence: gptk4-readme.txt:42-52 (Environment Variables section) and :64 (Metal debugger section). The profile 1593500.env:5,8 sets D3DM_MTL4=1 and D3DM_WINE_UNIX_CALL=1.
      source: /private/tmp/claude-501/-Users-parthsingh/54265fde-afed-4e3e-9a2e-3324e9627dd4/scratchpad/gptk4-readme.txt
      status: VERIFIED
  - [F2] (inf, primary-doc, 2026-10-10) Apple scopes D3DM_MTL4 and D3DM_SUPPORT_DXR to "D3DMetal's DirectX 12 translation layer". God of War is DX11, so the D3DM_MTL4=1 in its profile and the defaults compat_run.sh:1169 exports are probably no-ops for it. Even so, the game log shows a Metal 4 ('_mtlnext') command queue being hooked inside GoW.exe, and what creates that queue is unknown.
      evidence: gptk4-readme.txt:44 ("enables DirectX Raytracing ... in D3DMetal's DirectX 12 translation layer") and :50 ("Metal 4 backend for D3DMetal's DirectX 12 translation layer is enabled by default"). notproton-wine.log:41: 'overlay_shim ensure_mtl4_queue_hooks: AGXG15XFamilyCommandQueue_mtlnext hooks=1'.
      source: /private/tmp/claude-501/-Users-parthsingh/54265fde-afed-4e3e-9a2e-3324e9627dd4/scratchpad/gptk4-readme.txt; ~/Library/Application Support/notproton/launchers/1593500/notproton-wine.log
      status: unverified
  - [F3] (obs, primary-doc, 2026-10-10) DLSS-to-MetalFX path as Apple documents it. It needs macOS 26 or later and D3DM_ENABLE_METALFX=1, and is labelled 'experimental'. Rename nvngx-on-metalfx.{so,dll} to nvngx.*, then copy nvngx.dll and nvapi64.dll into the prefix's system32. With the variable at 0, DLSS functions are not available. The GoW profile does not set it. Apple does not document whether the game will offer DLSS while the adapter reports itself as 'AMD Compatibility Mode'.
      evidence: gptk4-readme.txt:35-38 ('To enable experimental MetalFX integration ...') and :48 (D3DM_ENABLE_METALFX). Profile 1593500.env has no D3DM_ENABLE_METALFX. notproton-wine.log:66-68 shows the adapter as 'AMD Compatibility Mode'.
      source: /private/tmp/claude-501/-Users-parthsingh/54265fde-afed-4e3e-9a2e-3324e9627dd4/scratchpad/gptk4-readme.txt
      status: unverified
  - [F4] (obs, primary-doc, 2026-10-10) Comparing the Read Me text, GPTK 4.0b2 adds only D3DM_MTL4, D3DM_MAX_FPS ('caps the application's frame rate to the specified frames per second') and gpucapture to GPTK 3.0. D3DM_MAX_FPS is the frame cap Apple ships with D3DMetal itself.
      evidence: A normalized diff of the 3.0 and 4.0b2 Read Me text differs only at lines 26-29 (D3DM_MTL4, D3DM_MAX_FPS) and 35-36 (gpucapture). Sources: Sikarugir mirror of Apple's 3.0 Read Me.pdf and gptk4-readme.txt:50-52.
      source: https://github.com/Sikarugir-App/Sikarugir/raw/HEAD/D3DMetal/3.0/Read%20Me.pdf ; scratchpad/gptk4-readme.txt
      status: unverified
  - [F5] (obs, primary-doc, 2026-10-10) ROSETTA_ADVERTISE_AVX only changes what Rosetta reports through cpuid. It 'does not modify the availability of the instruction set'. Our launch script turns it on by default.
      evidence: gptk4-readme.txt:46; compat_run.sh:46 `export ROSETTA_ADVERTISE_AVX="${ROSETTA_ADVERTISE_AVX:-1}"`
      source: /private/tmp/claude-501/-Users-parthsingh/54265fde-afed-4e3e-9a2e-3324e9627dd4/scratchpad/gptk4-readme.txt; ~/Developer/mac-win-gaming/src/engine/dylib/feats/compat_run.sh
      status: unverified
  - [F6] (obs, primary-doc, 2026-10-10) Apple's stated performance expectation: the evaluation environment gives a 'baseline estimate for performance' that includes all GPTK overhead plus API and instruction-set translation. Performance and power efficiency 'may be affected'. When GPU-timeline gaps appear, Apple attributes them to 'overhead of instruction translation or differences caused by API translation', which 'will go away when you bring your game to Mac natively'. Apple sets no fps target for translated games.
      evidence: WWDC23 session 10123 'Bring your game to Mac, Part 1' transcript (page lines 46-48). developer.apple.com/games/game-porting-toolkit: 'Run your Windows binary on the evaluation environment ... to get a baseline estimate for performance, and verify that your shaders convert correctly.'
      source: https://developer.apple.com/videos/play/wwdc2023/10123/ ; https://developer.apple.com/games/game-porting-toolkit/
      status: VERIFIED
  - [F7] (obs, primary-doc, 2026-10-10) Apple's feature list for the current evaluation environment: 'sparse buffers and textures, performance insights, HDR, upscaling, denoising, and frame generation', plus 'full Metal 4 support'. Apple names Metal HUD, Metal GPU capture and Metal System Trace as the tools to use during evaluation. Earlier sessions add that AVX and ray tracing are supported (2024) and that tessellation and geometry shaders are translated (2023). The Read Me lists no limitations on feature level, MSAA or HDR.
      evidence: GPTK web page text lines 26-29. WWDC24 10089 transcript line 57. WWDC23 10123 line 46 ('All modern graphics features ... tessellation and geometry shaders, are translated').
      source: https://developer.apple.com/games/game-porting-toolkit/ ; https://developer.apple.com/videos/play/wwdc2024/10089/
      status: unverified
  - [F8] (obs, source-code, 2026-10-10) How Apple built its own evaluation environment (GPTK 1.x). It was the Homebrew formula apple/apple/game-porting-toolkit: CrossOver 22.1.1 sources from media.codeweavers.com plus an embedded patch. That patch touches 219 files, including quartz, winegstreamer, windows.gaming.input, atiadlxx (an AMD ADL stub) and ntdll. The build is x86_64 only, uses Apple's own game-porting-toolkit-compiler clang, and the formula header is LGPL 2.1. The last update was 1.1 on 2023-11-01. Apple's launch scripts (gameportingtoolkit, -no-hud, -no-esync) ran with the extended Metal HUD on and ESYNC on by default.
      evidence: game-porting-toolkit.rb:1-15 (LGPL header), :31-32 (url crossover-sources-22.1.1.tar.gz), :35 (depends_on arch: :x86_64), :63-146 (configure and build). The embedded patch was summarized with grep '^diff' (219 entries). Commits: 2bc4428 2023-11-01 'Game Porting Toolkit 1.1'. Apple 1.x Read Me, section 'Launch your game' A-C.
      source: https://github.com/apple/homebrew-apple/blob/main/Formula/game-porting-toolkit.rb ; https://github.com/Sikarugir-App/Sikarugir/raw/HEAD/D3DMetal/1.1/Read%20Me.pdf
      status: unverified
  - [F9] (obs, primary-doc, 2026-10-10) Since 3.0, Apple no longer supplies a Wine build path. The 4.0b2 Read Me points to Gcenx's free homebrew casks, or to CrossOver's 14-day trial, as 'pre-built evaluation environment[s]'. It still says 'Instructions and scripts for building ... Wine are included here', but the 4.0b2 DMG contains only redist/lib (external/D3DMetal.framework 4.0b2 and libd3dshared.dylib; wine/x86_64-{unix,windows}/{d3d10,d3d11,d3d12,dxgi,nvapi64,nvngx-on-metalfx}), an empty PackageContent folder, and License, Read Me and Acknowledgements. Apple's last public Wine source drop is GPTK 1.1 (2023-12-14).
      evidence: gptk4-readme.txt:12 and :18-21. Listing of the mounted gptk-eval volume. D3DMetal.framework Info.plist: CFBundleShortVersionString 4.0b2, DTPlatformVersion 26.4. scratch/apple-wine git log: 2e232b5 2023-12-14 'Game Porting Toolkit 1.1'.
      source: /private/tmp/claude-501/-Users-parthsingh/54265fde-afed-4e3e-9a2e-3324e9627dd4/scratchpad/gptk-eval ; ~/Developer/mac-win-gaming/scratch/apple-wine
      status: unverified
  - [F10] (obs, primary-doc, 2026-10-10) Licence text (EA18380, dated 8/17/2023, the same document number in 1.1, 2.0, 2.1, 3.0 and 4.0b2). §2A grants 'a limited, non-exclusive, non-transferable, personal copyright license to (i) install, internally use, and test the Apple Software for the sole purpose of developing, testing, or evaluating video games for use on Apple-branded products; ... (iii) distribute the Apple Software solely for non-commercial purposes'. §2C says 'the Framework in its entirety or any part of the Redistributables may be distributed separately' but stays subject to the non-commercial limit; it also bars use on non-Apple devices and any renting, leasing, hosting or selling. §2D: no 'decompile, reverse engineer, disassemble ... modify, or create derivative works'. §3: evaluation copies 'may only be used for such purposes and may not be resold or transferred'. §13: open-source components carry their own terms.
      evidence: License.rtf converted with textutil, lines 17-21 (definitions: Redistributables = /redist; Framework = D3DMetal.framework), 32 (§2A), 36 (§2C), 38 (§2D), 40 (§3), 75 (§13), 77-78 (EA18380 8/17/2023). The license-{1.1,2.0,2.1,3.0}.pdf mirrors all carry EA18380.
      source: /private/tmp/claude-501/-Users-parthsingh/54265fde-afed-4e3e-9a2e-3324e9627dd4/scratchpad/gptk-eval/License.rtf
      status: VERIFIED
  - [F11] (inf, inference, 2026-10-10) What the licence means for our use (not legal advice). A user-imported, unmodified copy, running on the user's own Apple-silicon Mac for no money, fits the 'install, internally use' grant and §2C's device rule. Recreational play of a purchased game is not literally 'developing, testing, or evaluating video games', so personal gaming falls outside the purpose clause; Apple nevertheless steers end users to community bundles (Gcenx) and CrossOver. Non-commercial redistribution of redist/ is expressly allowed (§2A(iii), §2C), contrary to the brief's statement that it 'forbids ... redistributing'. Modification is forbidden (§2D). Renaming nvngx-on-metalfx is Apple's own instruction. Hard-linking the .so files changes file layout, not content, and probably does not count as modification. Keeping D3DMetal as a user import (no bundling) remains the lowest-risk option for a GPL project.
      evidence: License.rtf §2A(i),(iii), §2C, §2D (lines 32-38). gptk4-readme.txt:18-21 (Apple lists the free and commercial products) and :36-37 (Apple's rename instruction). spec/cxwine-d3dmetal-bringup.md:13-15 (hard links).
      source: /private/tmp/claude-501/-Users-parthsingh/54265fde-afed-4e3e-9a2e-3324e9627dd4/scratchpad/gptk-eval/License.rtf
      status: REFUTED: Partly wrong. (a) In §2A(i), 'for the sole purpose of developing, testing, or evaluating video games' qualifies 'install, internally use, and test' as a whole. A copy used for play therefore does not 'fit the install, internally use grant' while falling outside the purpose clause; it either fits both or neither. The claim contradicts itself. (b) The Read Me (gptk4-readme.txt:3,13-21) is addressed to 'game developers' ('helps game developers try out their existing Windows games'). It lists Gcenx and CrossOver as 'pre-built evaluation environment' options for that audience, so it does not show Apple steering end users to them. The parts that hold: non-commercial redistribution is allowed (§2A(iii), §2C), modification is forbidden (§2D), the nvngx rename is Apple's own instruction (readme:36-37), hard links count as inf/plausible, and a user-imported copy is the lowest risk. The spec disassembly conflicts with §2D (spec/cxwine-d3dmetal-bringup.md:23 'from disassembly'). | corrected: Not legal advice. Every use right in §2A(i), installing included, is limited to developing, testing or evaluating video games. Recreational play of a bought game falls outside the literal grant unless it is framed as evaluating whether the game runs on a Mac. Apple's Read Me points game developers, not players, to the Gcenx casks and CrossOver. Non-commercial redistribution of the Framework and /redist is expressly allowed (§2A(iii), §2C); this is how MacPorts' `d3dmetal` port and the Gcenx casks distribute it for free. Modification and disassembly are barred (§2D). For a GPL project the lowest-risk option is still a user-imported, unmodified copy.
  - [F12] (obs, local-log, 2026-10-10) Compliance flag: earlier project notes record D3DMetal 4.0b2 internals obtained 'from disassembly' (app-profile offsets, default flag set). That conflicts with licence §2D ('may not ... disassemble'). Those facts should be treated as tainted and should not be extended.
      evidence: spec/cxwine-d3dmetal-bringup.md:23-28 ('D3DMetal 4.0b2 facts (from disassembly ...)'). License.rtf line 38 (§2D).
      source: /Users/parthsingh/Developer/mac-win-gaming/spec/cxwine-d3dmetal-bringup.md
      status: unverified
  - [F13] (obs, primary-doc, 2026-10-10) Metal Shader Converter (MSC) 4.0 turned NaN/Inf optimization ON by default. Before 4.0, MSC output did not assume operands were non-NaN and non-Inf. Shaders 'that rely on the strict propagation of NaN or Inf values' must set IRCompatibilityFlagDisableNanInfOptimization (1<<9) or pass --disableNanInfOptimization. The complete MSC 4.0.1 compatibility-flag set is: BoundsCheck 1<<0, VertexPositionInfToNan 1<<1, TextureMinLODClamp 1<<2, SamplerLODBias 1<<3, PositionInvariance 1<<4, SampleNanToZero 1<<5, TexWriteRoundingRTZ 1<<6, Suppress2DComputeDerivativeErrors 1<<7, ForceTextureArray 1<<8, DisableNanInfOptimization 1<<9. All are off by default, and all 'carry a performance cost'.
      evidence: docs/metal-shader-converter/getting-started.md:17 (changelog v4: 'NaN/Inf optimization enabled by default'). binding-model.md:160-164 ('NaN/Inf optimization'). performance.md:7-15. metal_irconverter.h:190-203 (enum) and :697-707 (IRCompilerSetCompatibilityFlags doc comment). ir_version.h:22-24 (4.0.1).
      source: https://github.com/apple/game-porting-toolkit/tree/main/docs/metal-shader-converter ; scratchpad/msc4b2/x/MetalShaderConverter.pkg/Payload/usr/local/include/metal_irconverter/metal_irconverter.h
      status: VERIFIED
  - [F14] (inf, primary-doc, 2026-10-10) Apple's porting guidance says shaders run in the evaluation environment produce the 'Same Metal IR the native port will use', and that 'wrong results under Metal's precision model will exist in the native port too'. D3DMetal's acknowledgements list DirectXShaderCompiler. Taken together, these suggest D3DMetal sends DX11 shaders through a DXIL-plus-converter path, so MSC-style compatibility flags and the 4.0 NaN/Inf default probably apply to God of War. Apple documents no env var to toggle them, and this was not verified in the binary (doing so would breach §2D).
      evidence: game-porting-skills/skills/porting-discover/reference/gptk-and-traces.md:19, :21, :32. gptk-eval/Acknowledgements.rtf, sections 'DirectXShaderCompiler (LLVM Release License)', 'DXVK (zlib)', 'DirectX Headers', 'DirectXMath', 'common-src-AmdDxExt', 'xxHash'.
      source: https://github.com/apple/game-porting-toolkit/blob/main/game-porting-skills/skills/porting-discover/reference/gptk-and-traces.md ; scratchpad/gptk-eval/Acknowledgements.rtf
      status: unverified
  - [F15] (obs, primary-doc, 2026-10-10) Apple documents a mechanism that fits sparkles appearing under both backends: writing Inf or NaN into vertex-stage interpolants (any except position) 'incurs undefined GPU behavior' on Metal. Shader validation detects it: MTL_SHADER_VALIDATION_NAN_INF defaults to 1 once MTL_SHADER_VALIDATION is on, and reports go to stderr with MTL_SHADER_VALIDATION_REPORT_TO_STDERR=1. Pipelines can be scoped with the _ENABLE_PIPELINES, _DISABLE_PIPELINES and _DUMP_PIPELINES variables. Neither spec/ nor src/ has ever used shader validation.
      evidence: `man MetalValidation` (macOS 27), lines 239-243: 'Checks whether the vertex stage of a render pipeline state object writes "inf" or "NaN" into any interpolants. Writing "inf" or "NaN" into interpolants, other than the one with the "position" attribute, incurs undefined GPU behavior.' Also lines 13-31 and 80-95. using-metal-validation/SKILL.md:39-40. A grep of spec/, src/engine/dylib/feats/compat_run.sh and tools/ for SHADER_VALIDATION returns nothing.
      source: /usr/share/man/man1/MetalValidation.1
      status: VERIFIED
  - [F16] (obs, primary-doc, 2026-10-10) Apple's MSL compile docs say the default math mode on Apple silicon is MTLMathModeRelaxed, described as 'aggressive, potentially lossy assumptions ... while honoring Inf/NaN'. MTLMathModeFast is the default only on Intel and AMD. The MSC 4.0 guide instead says 'By default, Metal optimizes ... under the assumption that ... neither NaN nor Inf'. The two Apple documents disagree on which default applies to converted IR.
      evidence: developer.apple.com documentation JSON for metal/mtlmathmode/relaxed ('This is the default for Apple silicon devices'), metal/mtlmathmode/fast ('default for Intel and AMD devices') and metal/mtlcompileoptions/mathmode. binding-model.md:162.
      source: https://developer.apple.com/documentation/metal/mtlmathmode/relaxed ; https://github.com/apple/game-porting-toolkit/blob/main/docs/metal-shader-converter/binding-model.md
      status: unverified
  - [F17] (obs, primary-doc, 2026-10-10) Documented MSC limits relevant to DX11 content: SM pre-6.0 support is 'Limited'; SM6.2 'denorm mode' is unsupported; 'Some math operations like sine and cosine may offer different precision'. Static sampler border colours are only TransparentBlack, OpaqueBlack and OpaqueWhite, which is the same three-colour limit behind the (32,32,32,32) border-colour fallback seen under DXMT.
      evidence: docs/metal-shader-converter/reference.md:13, :19, :39. metal_irconverter.h:183-187 (IRStaticBorderColor). spec/gow-dxmt-render-bugs.md:18-21.
      source: https://github.com/apple/game-porting-toolkit/blob/main/docs/metal-shader-converter/reference.md
      status: unverified
  - [F18] (obs, source-code, 2026-10-10) apple/game-porting-toolkit on GitHub has one commit ('Initial commit' 4f42344, 2026-06-07). Issues are disabled, the README says pull requests are not accepted, and the licence is Apache-2.0. It contains Metal Shader Converter guides, agent skills (Metal 4, MetalFX upscaler and frame interpolation, presenting drawables and frame pacing, gpucapture, gpudebug, Metal validation, a porting workflow), metal-cpp and samples. It contains no D3DMetal or Wine code. Feedback goes through Feedback Assistant > Developer Tools > Game Porting Toolkit.
      evidence: `gh repo view apple/game-porting-toolkit` (hasIssuesEnabled=false, apache-2.0, pushedAt 2026-06-08). `gh api .../commits` returns only 4f42344, 2026-06-07. README.md:21-23. The tree listing has 305 entries.
      source: https://github.com/apple/game-porting-toolkit
      status: unverified
  - [F19] (inf, primary-doc, 2026-10-10) GPU debugging on this Mac needs no paid tools. gpucapture, gpudebug, metalperftrace and the MetalPerformanceHUD and MetalValidation man pages all ship in macOS 27 (/usr/bin). gpudebug can fetch the colour attachment after any draw ('go commands/cb0/re0/drawN' then 'fetch color0'), which allows bisecting which draw writes the white dots. Apple's Read Me says SIP must be disabled 'to debug CrossOver's Wine processes'. Our self-built Wine loader is completely unsigned (SIP is enabled), which suggests capture should work without disabling SIP; this has not been tested.
      evidence: `which gpucapture gpudebug metalperftrace` returns /usr/bin. man gpudebug lines 260-265 and 330-338. man gpucapture: MTL_CAPTURE_ENABLED=1 and MTLCAPTURE_WAIT_FOR_SIGNAL=1. gptk4-readme.txt:60. `codesign -dv .../crossover-cxwine-25.1/CrossOver/bin/wine` reports 'code object is not signed at all'. `csrutil status` reports enabled.
      source: /usr/share/man/man1/gpudebug.1 ; /usr/share/man/man1/gpucapture.1
      status: unverified
  - [F20] (inf, local-log, 2026-10-10) Measured, not felt: macOS 27's always-on Metal metrics (collected with metalperftrace, last 3 days) cover 11 'wine' God of War sessions. The 3 with 'Game Porting Toolkit' counters are D3DMetal; the 8 without are inferred to be DXMT. At the same 3008x1692 layer, DXMT (pid 41958) ran 28.9 fps with GPU 41.5 ms/frame, frame-on-glass interval 34.6±5.5 ms, present lateness 20.3 ms and 1.71 cores. D3DMetal (pid 82747) ran 22.9 fps with GPU 41.4 ms/frame, interval 43.6±18.6 ms, present lateness 31.1 ms and 1.47 cores. CPU per rendered frame was 57-78 ms on DXMT and 57-64 ms on D3DMetal. Command buffers per frame were about 5 on DXMT and 7.3-7.8 on D3DMetal. Overall, D3DMetal does not use more CPU per frame, the GPU cost is equal, and D3DMetal paces frames worse. Scenes and settings differed between sessions, so this needs a controlled A/B.
      evidence: `metalperftrace collect --last 3d` produced gow3d_20261008_221052_to_20261010_114508.atrc. `metalperftrace overview --json` was summarised by scratchpad/mpt/sum.py, covering presented and skipped fps, On-GPU Walltime, Frame-On-Glass Interval, Client Present Lateness, Resource Usage CPU time and GPTk counters.
      source: /private/tmp/claude-501/-Users-parthsingh/54265fde-afed-4e3e-9a2e-3324e9627dd4/scratchpad/mpt/traces/gow3d_20261008_221052_to_20261010_114508.atrc.json
      status: unverified
  - [F21] (obs, local-log, 2026-10-10) In the one-hour D3DMetal session (pid 57211, 13:09-14:04 UTC, 2056x1329), only 10,352 frames were 'presented' (3.2 fps) against 148,673 'skipped' (45.6 fps), averaging 78 draws per frame, and the process used 2.76 cores. That fits the game being mostly off-glass or in menus (for example a locked screen), so 'it ran an hour' is not evidence of performance. What 'Skipped' means in metalperftrace is not defined in its man page.
      evidence: Same overview JSON as F20, pid 57211: Presented Frame Stats FPS 3.18, Skipped Frame Stats FPS 45.64, GPTk Fragment Draw Count Average 78.1, CPU User 8446 s + Sys 550 s over 3262 s.
      source: /private/tmp/claude-501/-Users-parthsingh/54265fde-afed-4e3e-9a2e-3324e9627dd4/scratchpad/mpt/traces/gow3d_20261008_221052_to_20261010_114508.atrc.json
      status: unverified
  - [F22] (obs, primary-doc, 2026-10-10) Apple's frame-pacing guidance: Adaptive-Sync (40-120 Hz) works only in full screen. 'Present frames at the highest rate the app can sustain evenly' and 'stay above ... (typically 40Hz)'. ProMotion supports targets such as 30, 40 and 60 fps (33, 25 and 16 ms budgets). Direct-to-display, which offers low cost and high-quality scaling, needs full screen, an opaque CAMetalLayer and RGB content. The Metal HUD 'layersize' element shows whether presentation is Direct or Composited.
      evidence: presenting-metal-drawables/references/frame-pacing.md:37-64. Apple doc 'Managing your game window for Metal in macOS' (JSON abstract and first section). 'Improving your game's graphics performance and settings' (30/40/60 fps budgets). man MetalPerformanceHUD lines 398-399. hdr-colorspace.md:65.
      source: https://developer.apple.com/documentation/metal/managing-your-game-window-for-metal-in-macos ; https://github.com/apple/game-porting-toolkit/blob/main/game-porting-skills/skills/presenting-metal-drawables/references/frame-pacing.md
      status: unverified
  - [F23] (obs, source-code, 2026-10-10) CodeWeavers Wine 25.1's macOS driver already marks the Metal view opaque (isOpaque returns YES) and the layer framebufferOnly. Its layer contentsScale depends on retina mode, and the layer uses nearest-neighbour magnification. Out of retina mode the game renders at 1x and is upscaled with nearest filtering, which is a visual-quality lever independent of D3DMetal.
      evidence: scratch/winecx/dlls/winemac.drv/cocoa_window.m:995-1008 (makeBackingLayer: framebufferOnly=YES, magnificationFilter=kCAFilterNearest, contentsScale = retina_on ? 2.0 : 1.0; isOpaque YES).
      source: /Users/parthsingh/Developer/mac-win-gaming/scratch/winecx/dlls/winemac.drv/cocoa_window.m
      status: unverified
  - [F24] (obs, primary-doc, 2026-10-10) Game Mode: Apple's doc says that without LSSupportsGameMode in Info.plist, 'Game Mode might not turn on'. On macOS it engages in full screen and reduces background activity, giving 'more consistent frame rates'. The NotProton launcher's Info.plist sets LSApplicationCategoryType=public.app-category.games but not LSSupportsGameMode. The Metal layer lives in a process named 'wine', and which bundle macOS checks for Game Mode is unknown.
      evidence: developer.apple.com documentation JSON for bundleresources/information-property-list/lssupportsgamemode. WWDC25 209 transcript lines 45-46. `plutil -p` of launchers/1593500/God of War.app/Contents/Info.plist. metalperftrace Process='wine'.
      source: https://developer.apple.com/documentation/bundleresources/information-property-list/lssupportsgamemode ; ~/Library/Application Support/notproton/launchers/1593500/God of War.app/Contents/Info.plist
      status: unverified
  - [F25] (obs, source-code, 2026-10-10) The CodeWeavers Wine 25.1 source has msync (and esync), but every God of War run used WINEMSYNC=0 ('carried-over'). Apple's own 1.x launch scripts enabled ESYNC by default. CodeWeavers says 'Some applications run with better performance with MSync enabled'.
      evidence: scratch/winecx/dlls/ntdll/unix/msync.c:427 and server/msync.c:432 (getenv WINEMSYNC). notproton-run.log:303, :371, :462 'sync: WINEMSYNC=0 from carried-over'. Apple GPTK 1.x Read Me 'C. Launching with Wine ESYNC disabled'. support.codeweavers.com 'Advanced Settings in CrossOver Mac 26' (modified 2026-02-10).
      source: ~/Developer/mac-win-gaming/scratch/winecx/dlls/ntdll/unix/msync.c ; ~/Library/Application Support/Steam/steamapps/compatdata/1593500/notproton-run.log
      status: unverified
  - [F26] (obs, community, 2026-10-10) Community report with an Apple DTS reply (Apple Developer Forums thread 820469, posted Mar 2026, reply Apr 2026): D3DMetal returns 0 for DXGI_FEATURE_PRESENT_ALLOW_TEARING, so it has no tearing or VRR-off present path. DepthBoundsTest is 'not supported on all Apple Silicon hardware'. GetDesc1().ColorSpace reports SDR on external HDR displays. DTS recommended GPU frame capture for rendering bugs.
      evidence: https://developer.apple.com/forums/thread/820469 (FB22330617), summarized via WebFetch on 2026-10-10.
      source: https://developer.apple.com/forums/thread/820469
      status: unverified
  - [F27] (obs, primary-doc, 2026-10-10) Apple's runtime telemetry options. The Metal HUD gets extended GPTK details under the evaluation environment: translation info, D3D API version, encoder, command-buffer and dispatch counts, geometry and tessellation use, copies and clears. Its env vars include MTL_HUD_ENABLED, MTL_HUD_ELEMENTS (rosetta, layersize, fps, frameinterval, frameintervalhistogram, presentdelay, gputime, shaders, thermal), MTL_HUD_INSIGHTS_ENABLED and MTL_HUD_ENCODER_TIMING_ENABLED. WWDC26 adds that the system always records Metal metrics for days, retrievable with metalperftrace collect --last, and the per-frame GPTk counters appear in the trace.
      evidence: WWDC23 10123 transcript line 48. man MetalPerformanceHUD lines 90-312 and 393-440. WWDC26 388 transcript lines 34-55 ('the system is always recording and saving Metal performance ... metalperftrace'). The overview JSON includes 'Game Porting Toolkit/GPTk Fragment Draw Count'.
      source: https://developer.apple.com/videos/play/wwdc2026/388/ ; /usr/share/man/man1/MetalPerformanceHUD.1
      status: unverified
  - [F28] (obs, local-log, 2026-10-10) NotProton's overlay_shim is injected into GoW.exe and hooks the Metal device, queue, command buffer, Metal 4 queue and render encoder. It also substitutes a pipeline: 'BGRA8Unorm bound to RGB10A2Unorm attachment, substituted'. It is an extra layer on both backends, and its cost to the CPU and to direct presentation is unmeasured.
      evidence: notproton-wine.log:17-21, :41-64 (ensure_*_hooks, record_overlay_pipeline, hook_set_pipeline_state ... substituted).
      source: ~/Library/Application Support/notproton/launchers/1593500/notproton-wine.log
      status: unverified
  - [F29] (obs, primary-doc, 2026-10-10) The D3DMetal shader cache for this game is 30 MB at $(getconf DARWIN_USER_CACHE_DIR)/d3dm/GoW.exe. Apple's documented reset step deletes <GAME>/shaders.cache, and Apple suggests the HUD 'shaders' element for spotting stutter caused by compilation.
      evidence: gptk4-readme.txt:91-96. `du -sh` of the d3dm/* directories. WWDC25 209 transcript line 104 (Shader Compiler metric for stutters).
      source: /private/tmp/claude-501/-Users-parthsingh/54265fde-afed-4e3e-9a2e-3324e9627dd4/scratchpad/gptk4-readme.txt
      status: unverified
Actions:
  - [A1] Run God of War once, on the D3DMetal runner and then on the DXMT runner, with MTL_SHADER_VALIDATION=1 MTL_SHADER_VALIDATION_REPORT_TO_STDERR=1. NAN_INF is on by default. Play 1-2 minutes at a spot where sparkles appear, then grep stderr or the notproton-wine.log for NaN/inf interpolant reports and record the pipeline names. If it is too slow, first use MTL_SHADER_VALIDATION_DUMP_PIPELINES, then scope with _ENABLE_PIPELINES.
      effect: Confirms or rules out Apple's documented 'Inf/NaN in interpolants = undefined GPU behavior' mechanism, which would explain sparkles appearing under both backends. A hit names the exact vertex shader. | cost: 2 short launches plus reading a log. The compat_run.sh env filter already forwards MTL_* (compat_run.sh:1465). | risk: Large fps drop or hang while instrumented. The default fail mode 'zerofill' changes behaviour, so it can hide the bug while validating. | evidence: F15, F13, F14
  - [A2] Capture one sparkly frame with gpucapture. Launch with MTL_CAPTURE_ENABLED=1, run `gpucapture list`, then `gpucapture start --pid <wine pid> --count 1`. Bisect in gpudebug: `gpudebug -q -t x.gputrace -c 'go commands/cbN/reM/drawK' -c 'fetch color0'` across draws until the white dots first appear, then inspect that draw's shader and inputs. Try first with SIP on, since our loader is unsigned.
      effect: Identifies the pass and draw that writes the dots and whether the bad value comes from a vertex input, a texture or math. This is the prerequisite for any real fix, such as a per-shader DXMT patch. | cost: About 1 hour. Free tools built into macOS 27. | risk: The capture may fail on a Rosetta x86_64 process. If it needs SIP off, that is a security-settings change the user must make. | evidence: F19, F26
  - [A3] Replace 'felt faster' with a controlled A/B using the always-on metrics. Use the same save, the same in-game settings, full screen and 3 minutes on each engine, noting start and end times. Then run `metalperftrace collect --start <t0> --end <t1> <dir>` and `metalperftrace overview --json`. Compare presented fps, Frame-On-Glass interval average and standard deviation, Client Present Lateness, GPU ms per frame and CPU per frame (sum.py in the scratchpad).
      effect: Shows objectively whether D3DMetal's worse pacing (interval SD 18.6 vs 5.5 ms) holds, and whether either engine is CPU-bound or GPU-bound at the chosen resolution. | cost: 2 play sessions of 3 minutes plus about 1 minute of analysis. No new software. | risk: Low. Scene variance remains unless the same spot is used. | evidence: F20, F21, F27
  - [A4] Cap frame rate at a level the hardware sustains evenly: D3DM_MAX_FPS=40 on the built-in ProMotion display in full screen (or 30 on a 60 Hz external). Use the HUD frameintervalhistogram to confirm even pacing.
      effect: Lower and steadier frame intervals, less heat and fan noise, and no VRR drop below 40 Hz, following Apple's frame-pacing guidance. | cost: One env var in the profile. | risk: Lower peak fps. Under DXMT the variable has no effect. | evidence: F4, F22, F20
  - [A5] Turn on WINEMSYNC=1 for the CodeWeavers 25.1 engine only, then A/B it with A3.
      effect: May reduce wineserver sync overhead, CPU% and present lateness. Apple's own scripts ran with ESYNC on, and CodeWeavers ships MSync as an option. | cost: One env or file change (compat_run.sh:958-964 already supports it). | risk: Some apps regress, and CodeWeavers fixed Steam download problems with msync in CrossOver 25.1. Revert if launch or Steam breaks. | evidence: F25
  - [A6] Try Apple's DLSS-to-MetalFX path under D3DMetal. Rename nvngx-on-metalfx.{so,dll} to nvngx.* in our own variant runner, copy nvngx.dll and nvapi64.dll into the prefix's system32, set D3DM_ENABLE_METALFX=1 (compat_run.sh:1170 then switches nvapi64,nvngx to n,b), and select DLSS in game if it is offered.
      effect: Lower internal resolution plus MetalFX temporal upscaling. Both engines were GPU-bound at about 41 ms per frame at 3008x1692, so this is the largest fps lever. It may also soften isolated dot artifacts. | cost: File renames and copies are allowed (Apple's own instruction) plus one env var. | risk: The game may not offer DLSS while the adapter reports AMD. MetalFX can ghost or blur. Apple calls the path experimental. | evidence: F3, F20, F7
  - [A7] Run in true macOS full screen with MTL_HUD_ENABLED=1 MTL_HUD_ELEMENTS=device,rosetta,layersize,layerscale,fps,frameinterval,frameintervalhistogram,presentdelay,gputime,shaders,thermal. Check that the HUD shows 'Direct' rather than 'Composited' and that layerscale is 2x (retina). Fix the window or retina mode if not.
      effect: Direct-to-display lowers presentation cost and latency and uses hardware scaling. Retina mode avoids 1x rendering upscaled with the nearest filter, which improves visual quality. | cost: Env vars plus a settings check. | risk: Retina mode raises the pixel count, so fps falls unless paired with A6. | evidence: F22, F23, F27
  - [A8] Add LSSupportsGameMode=true to the generated launcher Info.plist. Check whether the Game Mode banner appears in full screen; if not, the bundle that matters is the wine process.
      effect: Less background activity and more consistent frame rates, if macOS attributes the game to this bundle. | cost: One plist key in the launcher generator. | risk: None. It may simply have no effect. | evidence: F24
  - [A9] Profile hygiene: remove D3DM_MTL4 and D3DM_SUPPORT_DXR from DX11 profiles, or document them as DX12-only. Mark the undocumented D3DM_* knobs as non-Apple. Stop disassembling D3DMetal, and drop or quarantine the facts in spec/cxwine-d3dmetal-bringup.md:23-28 that came from disassembly.
      effect: Fewer placebo toggles and compliance with licence §2D. | cost: Edit spec and profile files. | risk: None. | evidence: F1, F2, F12, F10
  - [A10] Keep D3DMetal as a user import that is never bundled. Record in the specs that §2A(iii)/§2C would allow non-commercial redistribution, that §2D forbids modification, and that the purpose clause covers game evaluation. Let the user accept Apple's licence through their own download.
      effect: Lowest legal exposure for a GPL project, with an accurate statement of what the licence permits. | cost: Documentation only. | risk: Legal interpretation is not certain. | evidence: F10, F11
  - [A11] For one A3 run, launch without overlay_shim (no DYLD_INSERT_LIBRARIES) on both engines to measure its CPU, present-lateness and Direct/Composited cost.
      effect: Shows whether NotProton's own Metal hooks add pacing overhead or force composition. | cost: One flag or script edit and one run. | risk: Loses the overlay for that run. | evidence: F28, F20
Unknowns:
  - Whether D3DMetal 4.0b2 applies Metal Shader Converter's NaN/Inf-optimization default (or any IRCompatibilityFlag) to DX11 shaders, and whether any env var exposes DisableNanInfOptimization. Apple documents neither, and checking the binary would breach §2D.
  - Whether God of War's sparkles actually come from Inf/NaN in vertex interpolants. A1 or A2 can settle this, but nothing has measured it yet.
  - What metalperftrace means by 'Skipped' frames: off-glass, occluded, or dropped. Its man page does not define it.
  - Which in-game settings and scenes each metalperftrace session used, which confounds the DXMT vs D3DMetal comparison in F20.
  - Whether God of War offers DLSS under D3DMetal with D3DM_ENABLE_METALFX=1 while the adapter reports 'AMD Compatibility Mode'.
  - What creates the Metal 4 ('_mtlnext') command queue seen in GoW.exe (notproton-wine.log:41), given that Apple scopes D3DM_MTL4 to DX12.
  - Whether gpucapture and MTL_CAPTURE_ENABLED work on our unsigned Rosetta Wine with SIP enabled. Apple's SIP note covers only CrossOver's signed Wine.
  - Whether macOS Game Mode engages for the 'wine' process, and which bundle's Info.plist it checks. gamepolicyd printed no log lines.
  - Whether a GPTK 4.0 final (non-beta) build has been released as of 2026-10-10. The press found in this search describes only the June 2026 beta, and Apple's download page needs a sign-in.
  - The legal reading of the §2A(i) purpose clause ('developing, testing, or evaluating video games') for recreational play. This report is not legal advice.
  - Which of the two conflicting Apple documents is correct about the default float mode for converted IR on Apple silicon: MTLMathModeRelaxed honours Inf/NaN, while the MSC guide says Metal assumes there is no NaN or Inf (F16).
Skeptic says missing:
  - Apple's 'Porting your Metal code to Apple silicon' (developer.apple.com/documentation/apple-silicon/porting-your-metal-code-to-apple-silicon, JSON fetched 2026-10-10) lists the Apple-GPU differences Apple says cause visual artifacts 'you don't typically see on other GPUs'. They are: wrong load/store actions on tile memory; positions that are not invariant across depth-prepass passes; one texture bound for both read and write; out-of-bounds memory access; and missing shader or dispatch synchronisation. Any of these hits both translation layers. The angle skipped this doc.
  - Cheap Apple-documented A/B tests from man MetalValidation (macOS 27) that apply to D3DMetal and DXMT alike. MTL_DEBUG_LAYER=1 turns on API validation. MTL_DEBUG_LAYER_VALIDATE_LOAD_ACTIONS=1 turns every DontCare load into a fuchsia clear, and MTL_DEBUG_LAYER_VALIDATE_STORE_ACTIONS=1 writes a red/white checkerboard on DontCare stores. If the white dots change colour, they come from uninitialised tile memory. If not, NaN/Inf math becomes more likely.
  - D3DM_ENABLE_METALFX for God of War (FPS and quality). GoW PC is DX11 and supports DLSS. Apple's Read Me does not limit DLSS-to-MetalFX to DX12, and compat_run.sh:1170 already wires nvngx. Both layers report an AMD adapter (0x1002), though, so the game probably hides DLSS. Whether it works under DX11 is untested (unk). The one public success, mybyways.com 2025-12-14, is Hogwarts Legacy, a DX12 game.
  - The angle did not connect D3DM_MAX_FPS to its own pacing data. GPU time is ~41 ms/frame at 3008x1692, a ceiling of about 24 fps, and D3DMetal's frame-interval SD is 18.6 ms. Capping below the GPU ceiling, or lowering resolution and capping at 30, is Apple's documented pacing lever. It has not been tested.
  - Apple's docs disagree on the default float math. MTLMathMode.relaxed is 'the default for Apple silicon devices' and honours Inf/NaN (developer.apple.com/documentation/metal/mtlmathmode/relaxed). MSC binding-model.md:162 says Metal by default assumes operands are not NaN or Inf. Neither governs DXMT, which emits AIR with its own fast-math flags, so F13 is at best a D3DMetal-only hypothesis.
  - Free, licence-compatible D3DMetal distribution exists: the MacPorts `d3dmetal` port (v3.0, ports.macports.org/port/d3dmetal, seen 2026-10-10) and the Gcenx casks. This bears on 'what free options exist', and it confirms that §2A(iii) non-commercial redistribution happens in practice.
  - Since §2D bars modifying D3DMetal, the only legal way to fix D3DMetal itself is Apple's Feedback Assistant with full, unfiltered D3DM logs (Read Me 'Logging' section). The Read Me also gives the shader-cache path to clear after changing knobs: $(getconf DARWIN_USER_CACHE_DIR)/d3dm/<GAME>/shaders.cache.
  - Summary items 4 and 5 were not given as key claims with evidence. The metalperftrace comparison of DXMT and D3DMetal pacing rests on sessions labelled by inference (GPTK counters present or absent). The claim that Apple's Wine launch scripts defaulted to HUD and ESYNC is unverified: the Homebrew formula (scratchpad/web/game-porting-toolkit.rb:31) confirms only the crossover-sources-22.1.1 source and contains no HUD or ESYNC defaults.
  - Not covered: whether ROSETTA_ADVERTISE_AVX=1 (on by default, compat_run.sh:46) affects GoW's CPU cost. Apple says only that it changes cpuid advertising, so whether the game's AVX paths run faster or slower under Rosetta than its SSE paths is unk. That matters for the 230-290% CPU and heat.

## gow-community
Summary: God of War (2018) on Apple silicon, community evidence, 2026-10-10. This builds on spec/gow-dxmt-render-bugs.md and adds new primary pulls: the full CodeWeavers forum thread (now read through the Wayback Machine), all 10 MacGamingDB reports with chip, layer and FPS, highball-db #46/#79/#254, the AppleGamingWiki revision history, the Steam Known Issues thread and patch notes, an AMD-driver Steam thread, the Ragnarök sources, and strings from the game's own exe.

(a) White dots/sparkles:
- They are reported on every Mac backend: D3DMetal (GPTK 1 through 3 and CrossOver 23.5 to 26 Beta 2), DXMT (CrossOver 26.0 and Highball/Sikarugir) and DXVK (CrossOver 24.0).
- Chips: M1, M1 Pro, M1 Max, M2 Pro, M2 Max, M3, M3 Pro and M4/M4 Pro, from 2023-09-27 to 2026-09-14. One report (2025-05-08) is an M3 Pro with 36 GB, the same machine as the owner's.
- Symptom: worse in low light, on Kratos and Atreus, 'snow-like', and it depends on lighting and depth.
- Nobody has a fix. Ed David's 2023 guess that a GPTK beta fixed it was contradicted by later posts. Turning FSR off helps only a little. DLSS (on D3DMetal) does not remove the dots.
- Two M5 + D3DMetal (GPTK 4) reports rate it 5/5 with no artifact listed. That is weak evidence (one of the runs lasted 1 minute).

Windows/Linux:
- No report found of white dots on real AMD or NVIDIA hardware. Steam Deck, Proton and RADV are rated Platinum.
- Windows AMD problems are different: performance and shader-cache stutter (2022), and on RX 9070 XT with Adrenalin 25.10.2 or later, shadows that flicker in a black-and-white checkerboard. Rolling back to 25.9.1 or using DXVK fixes that.
- The game's own changelog has no sparkle fix. It does have fixes for HDR too dark (1.0.1), TAA blur (1.0.5), FSR blocky (1.0.6) and flickering lighting (1.0.11).
- The vendor-path idea is weakened:
  - "AMD Compatibility Mode" is just the adapter description the game prints with the format string 'Selected D3D Adapter is %s'.
  - The exe statically links AMD AGS and NvAPI. winecx 25.1 ships no atiadlxx, amd_ags or atidxx DLLs.
  - The dots also appear under DXVK/MoltenVK, which reports vendor 0x106B, and under DXMT, whose default is also 0x106B. So they occur whatever vendor is reported.
- The common factor is Metal, for example fast-math. MoltenVK's documented default turns fast math on, and MVK_CONFIG_FAST_MATH_ENABLED=0 turns it off. That makes a cheap A/B test with no rebuild.

(b) FPS:
- M3 Pro: 60 fps at High, 1920x1200 (D3DMetal, CrossOver 25.0.1), and 60–80 fps (about 70–75) at Original, 1800x1169 (CrossOver 24.0.4).
- M4 Pro on DXMT: 30–55 fps at 100% render scale.
- M4 base with D3DMetal and DLSS Balanced: over 45 fps at 1080p Original.
- M2 Max: 60 fps at High, 1080p.
- M1 base: 30–45 fps.
- The owner currently renders natively at 3008x1692 (half of the 6K external display), about 2.2 times the pixels of the M3 Pro 1920x1200 report.

(c) Recommended settings:
- D3DMetal with DLSS, which becomes MetalFX (D3DM_ENABLE_METALFX=1, macOS 26 or later), rather than FSR.
- FSR off, 1080p at Original or Low, a 30 cap or the in-game limiter, and MSync/ESync on.
- SteamDeck=1 is suggested for more fps. Its effect on GoW 2018 is unknown: the exe has no 'SteamDeck' string.
- The free MIT tool GoW.NoTAA can turn off TAA and camera jitter for A/B tests.

(d) Ragnarök (DX12, so D3DMetal only):
- It needs AVX/F16C: macOS 15.4 or later, or the F16C patch.
- About 45 fps at 1080p Medium with DLSS Balanced on an M4 base. 40 fps at High, 1600x900 on an M2 Max. 20–30 fps on an M1 Pro. 17 fps on an M4 Air.
- 16 GB machines stutter.
- CodeWeavers rates it 'Limited Functionality' (last tested on CrossOver 26.3.0).
- No white-dot reports on Mac.
- On Linux, white triangles with RADV were a Mesa tessellation-control (TCS) barrier bug, fixed in Mesa 24.1.3 or later. Intel Arc showed pink artifacts with XeSS. Patch 4 fixed FSR frame-generation flicker.

Free alternatives found:
- Highball (GPL-3, released 2026-10-06), built from the CrossOver 26.3 tree. It is a direct peer of NotProton.
- CrossOver 26.0 to 26.3 source tarballs are downloadable (26.3 dated 2026-07-21).
Findings:
  - [F1] (obs, community, 2023-09-27) CodeWeavers forum thread 'God of War graphical artifacts on characters' (now readable through the Wayback Machine): white dots and graphical artifacts on characters, plus stutters. CrossOver 23.5 on Sonoma, D3DMetal, ESync on and off made no difference, MacBook Pro M1 Max.
      evidence: Post #1 Albertus van Rensburg, 'Posted 2023-09-27 11:01': 'Using D3DMetal and Esync enabled and disabled and it is still there.'
      source: https://web.archive.org/web/20250805122342/https://www.codeweavers.com/support/forums/general/?t=27;forumcurPos=100;msg=289498 (local copy scratchpad/gow2/cwforum1.html)
      status: VERIFIED
  - [F2] (obs, community, 2025-04-03) Same thread: a reply claimed a GPTK beta 4 fixed it in CrossOver 23.6. Later posts contradict this: still present on an M3 Pro (2024-09-02); 'known issue' (2024-09-27); CrossOver 25 shows the same artifacts with both D3DMetal and DXMT, and DXVK doesn't launch (jteneb, 2025-03-18); CrossOver 25.0 shows 'snow like artifacts around characters' on an M1 Pro (2025-04-03).
      evidence: Posts #2 (Ed David, 2023-10-19), #3 (noizo, 2024-09-02), #4 (Mathias Kowoll, 2024-09-27), #5 (jteneb, 2025-03-18), #6 (J3rM, 2025-04-03)
      source: https://web.archive.org/web/20250805122342/https://www.codeweavers.com/support/forums/general/?t=27;forumcurPos=100;msg=289498
      status: unverified
  - [F3] (obs, community, 2025-05-08) Same thread: an owner of the same machine as ours (M3 Pro, 36 GB) still sees the snowy artifacts and calls it 'not a five star experience'. No fix is posted anywhere in the thread.
      evidence: Post #7 Drew Chial, 2025-05-08: 'I have an M3 Pro with 36 gigs of ram and the snowy artifacts are still there.'
      source: https://web.archive.org/web/20250805122342/https://www.codeweavers.com/support/forums/general/?t=27;forumcurPos=100;msg=289498
      status: VERIFIED
  - [F4] (obs, community, 2026-10-10) MacGamingDB God of War: 10 reports, all CrossOver, median 35 fps, average 3.8/5. Six of the ten mention dots or flicker on characters, spread across DXVK, D3DMetal and DXMT. Each report below gives chip, CrossOver version, layer, settings, fps and symptom.
- (1) M2 Pro, CX 24.0, DXVK, Medium: white dots in dark scenes.
- (2) M1, CX 23.7.1, DXVK, High, 1600x900, 30 fps.
- (3) M3 Air 8 GB, CX 25.0, D3DMetal, Low, 1280x832, 30 fps cap: FSR raises it to 60–70 fps but looks worse; turning FSR off helps the dots 'but not too much'.
- (4) M1 Pro 16 GB, CX 25.0.1, D3DMetal, High, 2560x1600: 'blue and white dots'.
- (5) M4 Air 16 GB, CX 25.0.1, D3DMetal, Low, FSR Quality: 30–40 fps.
- (6) M1 8 GB, CX 26.1, layer 'NONE', Low, 1600x900, 40 fps: white dots.
- (7) M3 Pro 11-core CPU/14-core GPU, 18 GB, CX 25.0.1 preview, D3DMetal, High, 1920x1200, 60 fps: 'white spots on Kratos and Atreus during low lighting'.
- (8) M2 Max Mac Studio 32 GB, CX 26 Beta 2, D3DMetal, High, 1080p, 60 fps: 'flickering character textures'.
- (9) M1 16 GB, CX 25.1.1, D3DMetal, High, 45 fps.
- (10) M1 8 GB, CX 26.0, DXMT, High, 1680x1050, 30 fps cap: 'White pixels ... mostly under low light'.
      evidence: Rendered review cards parsed from the page HTML (local copy scratchpad/gow2/mgdb.html). Report dates were decoded from the cuid review ids and are approximate: (1) 2025-04-20, (2) 2025-04-26, (3) 2025-07-03, (4) 2025-07-29, (5) 2025-07-29, (6) 2025-11-09 (this conflicts with CrossOver 26.1, whose source is dated 2026-04-09), (7) 2025-12-07, (8) 2026-02-04, (9) and (10) undated (cuid2 ids).
      source: https://macgamingdb.app/games/god-of-war
      status: VERIFIED
  - [F5] (obs, issue-tracker, 2026-09-14) highball-db #46: God of War (Epic copy) on DXMT, M4 Pro, macOS 26.6.2, engine x64-sikarugir10.0_6-r2, Highball 0.9.9, played 37 minutes.
- 30–55 fps at 100% render scale.
- Noise artifacts on Kratos and Atreus that depend on lighting and depth.
- The reporter recommends turning AMD FSR off after seeing inconsistent lighting.
- The database records the cause as 'not measured' and the fix as 'none verified'.
      evidence: Issue body: 'Noise artifacts on Kratos and Atreus depending on lighting and depth ... FPS ranging from 30-55 FPS with 100% render scale. I recommend to disable AMD FSR after experiencing inconsistent game lighting.' db/games/god-of-war.json knownIssues.
      source: https://github.com/gauthierpiarrette/highball-db/issues/46 ; db/games/god-of-war.json
      status: unverified
  - [F6] (obs, issue-tracker, 2026-09-29) Two M5 + D3DMetal reports rate GoW 5/5 'perfect' and list no artifacts:
- #79: macOS 26.6.2, engine sikarugir10.0_6-r3, Highball 0.9.1-gptk4, 1 minute of play.
- #254: macOS 27.2, engine x64-crossover26.3-r10, 36 minutes, with the 'What was not perfect?' field left empty.
Neither gives an fps figure or says whether low-light scenes were visited.
      evidence: gh issue view 79 / 254 -R gauthierpiarrette/highball-db
      source: https://github.com/gauthierpiarrette/highball-db/issues/254
      status: unverified
  - [F7] (obs, community, 2023-10-27) AppleGamingWiki, GoW Wine/GPTK row ('Heroic with GPTK wine-7.7 ... Some white dot noise on characters in low light scenes'): this was added by user Pantherus in revision 8490, so it is GPTK 1.0-era D3DMetal.
      evidence: MediaWiki compare fromrev=7044&torev=8490. The revision list shows 2023-10-27T11:34:10Z, Pantherus, 1620 to 1808 bytes.
      source: https://www.applegamingwiki.com/w/api.php?action=compare&fromrev=7044&torev=8490
      status: unverified
  - [F8] (obs, community, 2024-09-06) AppleGamingWiki CrossOver row, FPS data points:
- M1 Air, CrossOver 21.1 (DXVK era), 1080p: 25–40 fps (2022-02-08).
- M3 Pro MBP, macOS 14.6.1, CrossOver 24.0.4, 1800x1169, Original: 60–80 fps, hovering around 70–75; 80 only when upscaling from the lowest resolution (2024-09-06). No artifacts are mentioned.
      evidence: Refdevice user=clloak date=Sep 06, 2024 ... framerate= 60-80FPS ... 'overall framerate hovers around 70-75'
      source: https://www.applegamingwiki.com/wiki/God_of_War (revision 2026-06-28)
      status: unverified
  - [F9] (obs, community, 2025-09-08) Truwa MacGameTest: GoW on a Mac mini M4 base, macOS 26 beta 9, CrossOver 26 Preview + GPTK 3 beta 4, D3DMetal, MSync.
- Settings: 1080p, Original preset, DLSS Balanced. Usually over 45 fps.
- 'snowfall is rendered as white dots on characters ... no fix'.
- DLSS beats FSR in both performance and visuals.
- DXMT v0.60 or later also runs the game, with HDR, but D3DMetal with DLSS performs better.
      evidence: YouTube description, upload 2025-09-08T14:26:56-07:00
      source: https://www.youtube.com/watch?v=QlFfx2u0ioc
      status: unverified
  - [F10] (obs, community, 2026-09-28) Other dated GoW Mac videos:
- MacSHIFT, M4 Max 32-core GPU, 36 GB, macOS 26.3, CrossOver 26, 1440p DLSS + frame generation: 'minor visual quirks' that settings improve 'to a fair extent'. Includes an M1 Pro DLSS comparison (2026-04-16).
- Ghobso, 'Mac Mini M6' 16 GB, CrossOver 26.1, 1080p Original: mostly 50–60 fps, with stutters at area transitions (2026-09-28).
- Macintosh Gaming, M3 Pro, CrossOver: Original/High/Low/VSync sections, no numbers in the description (2024-10-21).
- Andrew Tsai, M3 Pro 18-core GPU: GoW segment at 05:54 (2023-11-08).
- marzent, DXVK-async, 1440p maxed: compares against 80–100 fps on Windows on the same hardware (2022-01-22).
Caption tracks came back empty, so numbers shown only on screen could not be extracted.
      evidence: ytInitialPlayerResponse videoDetails/microformat for g7Rt0fAfihg, 7cEFynTppYg, qhXGRM8jCnE, 08z9UyjYaLQ, RIy9IzSNl14
      source: https://www.youtube.com/watch?v=g7Rt0fAfihg ; https://www.youtube.com/watch?v=7cEFynTppYg ; https://www.youtube.com/watch?v=qhXGRM8jCnE ; https://www.youtube.com/watch?v=08z9UyjYaLQ ; https://www.youtube.com/watch?v=RIy9IzSNl14
      status: unverified
  - [F11] (obs, community, 2026-07-24) A 'FREE, no CrossOver' GoW tutorial for an M4 Pro (MacNextGaming) distributes a prebuilt game app from a file host ('akirabox') and tells users to run xattr -cr on it. It is untrusted and a likely piracy repack, so it is not a usable free option.
      evidence: Description: 'Game Link - https://akirabox.to/... Terminal Command: xattr -cr'
      source: https://www.youtube.com/watch?v=618cJQWKSzA
      status: unverified
  - [F12] (obs, local-log, 2026-10-10) The adapter name is passed straight through and is not a game-selected shader path. GoW.exe contains the format strings 'Selected D3D Adapter is %s' and 'Found gInitialDevice %d in the SaveGame %s'. The game log prints 'Found adapter "AMD Compatibility Mode" (32768 MB...)', and settings.ini stores VideoDevice=AMD Compatibility Mode.
      evidence: strings GoW.exe; notproton-wine.log tail; GodOfWar/settings.ini line 'VideoDevice=AMD Compatibility Mode'
      source: ~/Library/Application Support/Steam/steamapps/common/GodOfWar/GoW.exe ; ~/Library/Application Support/notproton/launchers/1593500/notproton-wine.log ; ~/Library/Application Support/Steam/steamapps/common/GodOfWar/settings.ini
      status: unverified
  - [F13] (inf, local-log, 2026-10-10) GoW.exe statically links AMD AGS (agsInitialize; agsDriverExtensionsDX11_CreateDevice, BeginUAVOverlap, SetDepthBounds, MultiDraw*Indirect, SetDiskShaderCacheEnabled) and NvAPI (nvapi_QueryInterface, HasNvidiaVendorExtensions). So there are vendor-extension code paths. winecx 25.1 has no atiadlxx, amd_ags_x64 or atidxx64 DLL (none of its 710 dlls/ entries matches ^ati|^amd|^nv), and the prefix's system32 has only nvapi64.dll and nvngx-on-metalfx.dll. AGS driver extensions are therefore probably unavailable on our setup.
      evidence: strings -n 6 GoW.exe | grep ags/nvapi; ls scratch/winecx/dlls | grep -iE '^(ati|amd|nv)' gave no output; ls pfx/drive_c/windows/system32 | grep -iE '^ati|^amd_|^nv'
      source: ~/Developer/mac-win-gaming/scratch/winecx/dlls ; ~/Library/Application Support/Steam/steamapps/compatdata/1593500/pfx/drive_c/windows/system32
      status: unverified
  - [F14] (inf, source-code, 2026-10-10) The dots appear whatever vendor ID is reported, so the AMD-vendor path is an unlikely root cause. MoltenVK (used by DXVK) sets vendorID to Apple 0x106b on Apple GPUs, and DXMT's default is also Apple 0x106B (see prior research). Dots are nonetheless reported under DXVK (MacGamingDB CX 24.0, 2025-04-20), under CrossOver's DXMT (MacGamingDB CX 26.0) and under D3DMetal (0x1002). Caveat: whether CrossOver's DXVK or DXMT configuration spoofs the vendor is unknown.
      evidence: MVKDevice.mm:54 'static const uint32_t kAppleVendorId = 0x106b;', :3185 and :3279 '_properties.vendorID = kAppleVendorId;'; spec/gow-dxmt-render-bugs.md (dxgi_adapter.cpp:151-157); F4
      source: https://github.com/KhronosGroup/MoltenVK/blob/main/MoltenVK/MoltenVK/GPUObjects/MVKDevice.mm
      status: VERIFIED
  - [F15] (obs, primary-doc, 2026-10-10) MoltenVK compiles Metal shaders with fast math by default (mode 2), and MVK_CONFIG_FAST_MATH_ENABLED=0 turns it off entirely. This is a documented runtime knob that tests the shared fast-math hypothesis on the DXVK route without rebuilding anything.
      evidence: Docs/MoltenVK_Configuration_Parameters.md:201-215 '#### MVK_CONFIG_FAST_MATH_ENABLED ... `0`: Metal shaders will never be compiled with the fast math option ... Default: `2`'
      source: https://github.com/KhronosGroup/MoltenVK/blob/main/Docs/MoltenVK_Configuration_Parameters.md
      status: unverified
  - [F16] (obs, primary-doc, 2022-03-23) Windows side, official: the pinned 'Known Issues' thread lists only AMD issues, both performance: performance drops (closed by small-object culling in 1.0.9) and AMD shader-caching stutter ('UNDER INVESTIGATION', last updated 2022-03-23). There is no visual-artifact entry.
      evidence: comments_raw in the thread HTML: '[h1] Performance Drop with AMD GPUs ... [CLOSED]' and '[h1]AMD Shader Caching ... [UNDER INVESTIGATION]'
      source: https://steamcommunity.com/app/1593500/discussions/1/3202622816419140211/
      status: unverified
  - [F17] (obs, primary-doc, 2023-05-22) The game's patch notes (Steam news API, v1.0.1 to v1.0.13) contain no sparkle, dot or NaN fix. Graphics-related fixes are:
- 1.0.1 (2022-01-14): an HDR issue making scenes too dark.
- 1.0.5 (2022-02-04): TAA blur below 100% render scale; HDR brightness no longer tied to SDR brightness.
- 1.0.6 (2022-02-08): FSR blurry or blocky.
- 1.0.9 (2022-03-23): small-object culling for AMD.
- 1.0.11 (2022-03-25): 'flickering lighting throughout the game'.
- 1.0.12 (2022-05-31): added FSR 2.0.
- 1.0.13 (2023-05-22): credits only.
      evidence: Patch v1.0.11: 'Players should no longer experience flickering lighting throughout the game'
      source: https://store.steampowered.com/news/app/1593500 (cached scratchpad/gow/news.json)
      status: unverified
  - [F18] (obs, community, 2026-03-16) On real Windows AMD hardware the visible artifact reported is a different one: shadows become a flickering black-and-white checkerboard on RX 9070 XT (RDNA4) with Adrenalin 25.10.2 or later (25.11.1 and 26.1.1 tested). It is fixed by rolling back to 25.9.1 or by running DXVK on Windows. A 7800 XT owner reports no problems, and a reporter says the bug does not happen on Linux. An RTX 3080 Ti on driver 581.57 was fine.
      evidence: OP 2025-11-28: 'On AMD drivers ≥ 25.10.2 ... shadows become black'n'white chessboard and flickering'. Replies: BrothersE123 2025-12-02 (rolled back to 25.9.1); Cavturbo 2025-12-07 (DXVK fixes it); Ghostzao 2026-02-19 and 2026-02-22 (26.1.1 still bad; fine on Linux). 31 comments.
      source: https://steamcommunity.com/app/1593500/discussions/0/686364626834836507/
      status: VERIFIED
  - [F19] (inf, community, 2026-10-10) No public report was found of white dots or sparkles on characters for GoW (2018) on real Windows AMD, NVIDIA or Intel GPUs, or on Linux/Proton. What turned up instead:
- One Steam thread about 'white noise in dark background' at Ultra (platform not stated). Replies blame Film Grain and DLSS.
- An Intel Iris Xe missing-geometry driver bug.
- ProtonDB rates it Platinum (414 reports, strong confidence).
      evidence: Thread 3809533595070634519 (OP 2023-07-30; replies 'Turn off Film Grain and also DLSS', 2023-09-05). ProtonDB API summaries/1593500.json = {tier: platinum, total: 414}. WebSearch passes on 2026-10-10 found nothing else.
      source: https://steamcommunity.com/app/1593500/discussions/0/3809533595070634519/ ; https://www.protondb.com/api/v1/reports/summaries/1593500.json
      status: VERIFIED
  - [F20] (obs, community, 2026-02-21) PCGamingWiki: TAA is always on and cannot be turned off in-game. illusion0001's patch, or a separate TAA-removal patch, disables it. The game outputs HDR10 at 10,000 nits with no tone mapping. Upscalers available are DLSS 2.3 and FSR 2.0. The frame limiter runs from 30 to 120.
      evidence: '|antialiasing notes = [[TAA]] is always enabled. Use illusion0001's Patch or TAA removal patch to disable.'
      source: https://www.pcgamingwiki.com/wiki/God_of_War (cached scratchpad/gow/pcgw.json)
      status: unverified
  - [F21] (obs, source-code, 2025-03-04) illusion0001's GoW.NoTAA (MIT licence) is an ASI-loader patch with ini switches bDisableTAA (which also disables camera jitter), bDisableDoF, bDisableVignette and bDisableSharpness. It works by byte-pattern patching the game exe at runtime.
      evidence: source/GoW.NoTAA/dllmain.cpp:14-17, :66 'Disable TAA', :68 'Disable Camera Jitter'; last source commit 2025-03-04
      source: https://github.com/illusion0001/Windows-Game-Patches/tree/main/source/GoW.NoTAA
      status: unverified
  - [F22] (obs, primary-doc, 2026-10-10) Apple's GPTK 4.0b2 Read Me documents runtime knobs relevant to performance and heat:
- D3DM_ENABLE_METALFX: default 0, macOS 26 or later; it turns DLSS into MetalFX, and when off DLSS is unavailable.
- D3DM_MAX_FPS: frame cap.
- D3DM_MTL4: the Metal 4 backend, default ON on macOS 27, but only for the DirectX 12 layer, so it does nothing for GoW 2018 on DX11.
- ROSETTA_ADVERTISE_AVX.
Our 1593500.env sets D3DM_MTL4=1 and does not set D3DM_ENABLE_METALFX.
      evidence: gptk4-readme.txt:48 'D3DM_ENABLE_METALFX - Defaults to 0 (OFF) ... causes DLSS functions to be converted to MetalFX'; :50 'Metal 4 backend for D3DMetal's DirectX 12 translation layer'; :52 'D3DM_MAX_FPS'; profile grep
      source: /private/tmp/claude-501/-Users-parthsingh/54265fde-afed-4e3e-9a2e-3324e9627dd4/scratchpad/gptk4-readme.txt ; ~/Library/Application Support/notproton/profiles/1593500.env
      status: unverified
  - [F23] (inf, local-log, 2026-10-10) Current GoW settings on this Mac: borderless, 3008x1692 (half of the 6016x3384 external display) at RenderScale=100, DLSS off, FSR off, Original preset, Reflection and Occlusion disabled, FilmGrain 0, MotionBlur 0, HDR off, VSync on. That is about 5.09 megapixels, roughly 2.2 times the M3 Pro report that ran at 60 fps at 1920x1200 High. This probably explains much of the heat and the fps gap.
      evidence: GodOfWar/settings.ini: WindowWidth=3008, WindowHeight=1692, RenderScale=100, DLSSQuality=Off, FSRQuality=Off. system_profiler: M3 Pro, 18-core GPU, 36 GB, displays 3456x2234 and 6016x3384.
      source: ~/Library/Application Support/Steam/steamapps/common/GodOfWar/settings.ini
      status: unverified
  - [F24] (obs, primary-doc, 2026-02-10) The CrossOver 26 Advanced Settings doc says: 'DLSS - Enable DLSS powered by MetalFX ... only enabled for D3DMetal and DXMT', and that MSync helps some games. Auto mode picks the backend from a private per-game database.
      evidence: Page body; 'Last modified on 2026-02-10 16:58:24 UTC'
      source: https://codeweavers.helpjuice.com/en_US/advanced-settings-in-crossover-mac-26
      status: unverified
  - [F25] (obs, community, 2025-04-25) Community setting recommendations for GoW on Mac:
- Turn FSR off; it worsens the image and only slightly reduces the dots (MacGamingDB M3 Air), and it causes inconsistent lighting (highball #46).
- Use DLSS (MetalFX) rather than FSR on D3DMetal (Truwa).
- Cap at 30 fps for stutter-free play (several MacGamingDB reports).
- Use the launch option 'SteamDeck=1 %command%' for more fps (MacPlanet, M3 Air 24 GB, CrossOver 25.0.1, D3DMetal, ESync).
- Turn on MSync or ESync.
      evidence: F4, F5, F9; MacPlanet description 'Run with Option: SteamDeck=1 %command% To get more fps ... Graphics: D3DMetal' (upload 2025-04-25)
      source: https://www.youtube.com/watch?v=K6mR3lllvPM
      status: unverified
  - [F26] (unk, local-log, 2026-10-10) GoW.exe contains no 'SteamDeck' string, so whether SteamDeck=1 changes anything in GoW 2018 cannot be confirmed. The game might query ISteamUtils::IsSteamRunningOnSteamDeck through a vtable, which would leave no string. For Ragnarök, GE-Proton applies a SteamDeck=1 workaround.
      evidence: strings -n 5 GoW.exe | grep -i steamdeck returned nothing
      source: ~/Library/Application Support/Steam/steamapps/common/GodOfWar/GoW.exe
      status: unverified
  - [F27] (obs, community, 2024-09-03) K0bin (a DXVK contributor) writes that D3DMetal shares its D3D12 and D3D11 synchronization code and 'grossly over-syncs', while DXMT relies on Metal's built-in hazard tracking and could be faster. That is consistent with the owner's report that DXMT felt faster and that D3DMetal shows high CPU use.
      evidence: Comment by K0bin, 2024-09-03T13:48:40Z, in DXMT Discussion #15
      source: https://github.com/3Shain/dxmt/discussions/15
      status: unverified
  - [F28] (obs, community, 2026-10-10) Ragnarök on Mac (MacGamingDB, 7 reports, median 29 fps, average 3.4/5); for each report: chip, CrossOver version, layer, settings, fps and notes:
- M2 Pro, CX 25.0, DXVK, Medium: audio issues; advertising AVX1 helped.
- M4 Air 16 GB, CX 25.1, D3DMetal, Low: 17 fps, 'UNPLAYABLE'.
- M2 Max 32 GB, CX 12162025, D3DMetal, High, 1600x900: 40 fps; finished the game.
- M4 Mac mini 32 GB, CX 26.0, D3DMetal, Medium, 1440p: 'runs great' with MSync.
- M5 24 GB, CX 26.0, D3DMetal, High: the exe may not launch normally.
- M3 16 GB, CX 26.2, D3DMetal, Medium: 'console like'.
- M4 Pro 24 GB, CX 26.0, D3DMetal, High, 1080p: 'no stutter or artifacts'; opening the Settings menu crashes to desktop.
No report mentions white dots.
      evidence: Parsed review cards (local copy scratchpad/gow2/mgdb-god-of-war-ragnarok.html). cuid dates: 2025-04-20, 2025-09-08, 2026-01-16; the rest are undated.
      source: https://macgamingdb.app/games/god-of-war-ragnarok
      status: unverified
  - [F29] (obs, community, 2026-05-06) Ragnarök YouTube data:
- Truwa: M4 Mac mini, macOS 26 beta 4, CrossOver Preview + GPTK 3 beta 2, D3DMetal, MSync, 1080p Medium, DLSS Balanced: usually over 45 fps. Frame generation gives over 60 fps but does not feel smoother. FSR 3.1 is slower. Needs AVX/F16C, so macOS 15.4 or later out of the box. 16 GB causes cutscene stutters (2025-08-02).
- MacProTips: M3 Max 36 GB, CrossOver 24, D3DMetal, MSync, 1080p Medium, FSR Balanced: 4/5. Needs a game patch and GPTK 2.0. Recommends an M3 Pro and 24 GB or more (2025-01-25).
- MacSHIFT: M4 Max, CrossOver 26, 1440p, presets plus DLSS through MetalFX, including snowfield combat (2026-05-06).
- Others: M2 Pro (2025-01-18), M4 Pro (2025-01-28), M2 Pro on CrossOver 26 (2026-03-24).
      evidence: Video descriptions: vrZNRRGrgZg, 0qVkUPZvAQk, dIzZ5bDXj7g, 6ie07DdPATM, 2xJqMvghOeY, 8ucJ-IMvS9Y
      source: https://www.youtube.com/watch?v=vrZNRRGrgZg ; https://www.youtube.com/watch?v=0qVkUPZvAQk ; https://www.youtube.com/watch?v=dIzZ5bDXj7g
      status: unverified
  - [F30] (obs, community, 2026-02-17) AppleGamingWiki Ragnarök: CrossOver row 'Perfect', with the PCGamingWiki F16C patch. M1 Pro 16 GB, CrossOver 24.0.5, 1080p Medium: 20–30 fps (2025-01-16). Also an M3 Pro MBP on macOS 26.3 Tahoe with CrossOver 25.1.1 (2026-02-17), no fps given.
      evidence: Infobox wikitext (revision 2026-02-17T21:41:42Z): 'run without any problem with patch .../3214-god-of-war-ragnar%C3%B6k-f16c-patch/'
      source: https://www.applegamingwiki.com/wiki/God_of_War_Ragnar%C3%B6k
      status: unverified
  - [F31] (obs, primary-doc, 2026-08-08) CodeWeavers compatibility page for Ragnarök (Wayback capture of 2026-08-08): Mac rating 'Limited Functionality', last tested on 26.3.0, page modified June 30, 2026, ratings from 24.0.5 up to 26.3.0. The GoW (2018) compatibility page is behind a Cloudflare challenge and has no Wayback capture.
      evidence: Decompressed archived page: 'Mac Rating Limited Functionality Last Tested: 26.3.0 ... Modified June 30, 2026'. CDX query for the god-of-war prefix returned only ragnarok captures.
      source: https://web.archive.org/web/20260808014208/https://www.codeweavers.com/compatibility/crossover/god-of-war-ragnarok
      status: unverified
  - [F32] (obs, issue-tracker, 2024-11-16) Ragnarök on real AMD hardware on Linux (RX 7900 XTX, RADV, GE-Proton 9-14, vkd3d-proton 2.13): random white triangles that got worse with tessellation on Ultra. A bisect traced it to a Mesa fix, 'vtn: ensure TCS control barriers have a large enough memory scope' (commit 21f8410…, originally for Indika's snow). It is fixed in Mesa 24.1.3 or later. This is a tessellation-control barrier scope bug class that shows up as white artifacts and snow glitches.
      evidence: vkd3d-proton #2174 (opened 2024-10-26, closed 2024-11-16); comment by runar-work 2024-10-30; GitLab commit 21f8410191378165219b3dbd6374064fc18a625c (authored 2024-06-14)
      source: https://github.com/HansKristian-Work/vkd3d-proton/issues/2174 ; https://gitlab.freedesktop.org/mesa/mesa/-/commit/21f8410191378165219b3dbd6374064fc18a625c
      status: unverified
  - [F33] (obs, primary-doc, 2025-08-20) Ragnarök Windows patch notes (Steam news): Patch 4 'Fixed AMD FSR-FG flickering when in the pause menu', plus fixes for FSR frame-generation pacing and a memory leak (2024-10-01). Patch 7 fixed visual bugs such as the water in the Alfheim well (2024-11-15). Patch 9.1 updated FSR (2025-08-20). No sparkle fix is listed. On Windows, Intel Arc A770 users reported pink artifacts with XeSS (Intel community).
      evidence: ISteamNews GetNewsForApp appid=2322010, grep for flicker/AMD/visual
      source: https://store.steampowered.com/news/app/2322010 ; https://community.intel.com/t5/Graphics/Pink-artifacts-while-using-XeSS-in-God-of-War-Ragnarok/m-p/1672069
      status: unverified
  - [F34] (obs, community, 2026-10-10) ProtonDB summaries: GoW (1593500) is Platinum (score 0.84, 414 reports, strong confidence). Ragnarök (2322010) is Gold, trending Platinum (147 reports).
      evidence: api/v1/reports/summaries/{1593500,2322010}.json
      source: https://www.protondb.com/api/v1/reports/summaries/1593500.json
      status: unverified
  - [F35] (obs, primary-doc, 2026-10-06) Highball is a free, GPL-3.0 macOS app and CLI and a direct peer of NotProton. Latest release v0.10.10, 2026-10-06.
- It sets up Wine with DXMT, D3DMetal or DXVK as per-launch renderer overlays.
- Engines are pinned upstream builds: Gcenx, the Sikarugir runtime, DXMT, and a Wine 11 engine built from the CrossOver 26.3 tree. Patches are public in spike/.
- D3DMetal is gated behind explicit acceptance of Apple's GPTK licence and never redistributed.
- It uses an open CC0 compatibility database (highball-db).
      evidence: README: 'Wine 11 engine (built from the CrossOver 26.3 tree)'; 'D3DMetal is gated behind explicit acceptance of Apple's Game Porting Toolkit license and is never redistributed'; releases/latest tag v0.10.10 published 2026-10-06T09:24:10Z
      source: https://github.com/gauthierpiarrette/highball
      status: unverified
  - [F36] (obs, primary-doc, 2026-07-21) CrossOver source tarballs are publicly downloadable for 26.0.0 (2026-02-10), 26.1.0 (2026-04-09), 26.2.0 (2026-06-09) and 26.3.0 (2026-07-21, 149 MB). 26.4.0 and 27.0.0 return 404. Our runner is built from 25.1.
      evidence: curl -I media.codeweavers.com/pub/crossover/source/crossover-sources-26.3.0.tar.gz returned HTTP/2 200, last-modified Tue, 21 Jul 2026, content-length 149054023
      source: https://media.codeweavers.com/pub/crossover/source/crossover-sources-26.3.0.tar.gz
      status: unverified
  - [F37] (unk, inference, 2026-10-10) Earliest dot reports date from the D3DMetal era (2023-09-27 and 2023-10-27). Early-2022 DXVK-era coverage (Andrew Tsai's tutorial 2022-01-20, marzent 2022-01-22, the AppleGamingWiki M1 Air row 2022-02-08) mentions no dots. Patch 1.0.11, which changed lighting, came later (2022-03-25). Whether the dots began with a game patch or a translation layer cannot be told from text sources.
      evidence: F1, F7, F8, F10, F17
      source: https://www.youtube.com/watch?v=VD3v9NYllHo
      status: unverified
  - [F38] (obs, issue-tracker, 2026-10-10) GitHub issue searches for 'God of War' in Whisky, Sikarugir, Gcenx's homebrew-wine, Gcenx/DXVK-macOS, marzent/dxvk and 3Shain/dxmt found no rendering-artifact report. Whisky #875 (HDR feature request, 2024-03-19) is the only GoW hit. Gcenx/game-porting-toolkit has issues disabled. Heroic #4881 is a Linux Ragnarök launch issue (2025-08-16).
      evidence: gh search issues 'God of War' --repo ...; gh api repos/Gcenx/game-porting-toolkit has_issues=false
      source: https://github.com/Whisky-App/Whisky/issues/875 ; https://github.com/Heroic-Games-Launcher/HeroicGamesLauncher/issues/4881
      status: unverified
Actions:
  - [A1] A/B test of the shared-Metal fast-math hypothesis with no rebuild. Run GoW on the existing crossover-winehq-11.15 runner using DXVK-macOS + MoltenVK, at one low-light spot, first with MVK_CONFIG_FAST_MATH_ENABLED=0 and then with the default (2).
      effect: If the dots disappear with the flag at 0, fast math in Metal is the cause. The fix then becomes removing the fast-math flags in DXMT's airconv (prior plan 7b). If they persist, fast math is ruled out for at least one backend. | cost: About 45 min. DXVK may not launch: CrossOver 25 users say it doesn't, while a CrossOver 24 report ran it. | risk: Low. Separate runner and prefix; no game files changed. | evidence: F14, F15, F4, F2
  - [A2] Diagnostic: install the free illusion0001 GoW.NoTAA patch (MIT; ASI loader renamed to winmm.dll, WINEDLLOVERRIDES winmm=n,b) with bDisableTAA=true, and compare the same low-light scene.
      effect: Shows whether the dots are single-frame shading outliers that TAA history makes persistent or smears into 'snow', or whether they come from elsewhere. Narrows the pass to inspect in a Metal capture. | cost: About 30 min | risk: Low. Pattern patches can break after a game update; remove the DLL to revert. | evidence: F20, F21
  - [A3] Performance and heat (D3DMetal):
- Set D3DM_ENABLE_METALFX=1 in 1593500.env and pick DLSS Balanced or Quality in-game instead of native 3008x1692 at 100%. Alternatively lower the output to about 1920x1080.
- Cap fps with the in-game limiter or D3DM_MAX_FPS (for example 60), and keep FSR off.
      effect: Large GPU-load reduction. Community M3 Pro data shows 60 fps at 1920x1200 and DLSS beating FSR on D3DMetal. This should give lower temperature and steadier frame pacing. It will not remove the dots: Truwa still saw them with DLSS. | cost: About 15 min | risk: Low. Whether the game exposes DLSS while the adapter reports 'AMD Compatibility Mode' is unknown; test it. | evidence: F9, F22, F23, F25, F4, F8
  - [A4] Remove D3DM_MTL4=1 from the GoW profile, or leave it as a no-op.
      effect: None for GoW 2018: the Read Me says the knob applies only to D3DMetal's DirectX 12 layer, so this only cleans up the config. It does matter for Ragnarök, which is DX12. | cost: 2 min | risk: None | evidence: F22
  - [A5] Evaluate rebasing the free engine from winecx 25.1 to the CrossOver 26.3.0 LGPL source tarball, and look at Highball's public spike/ build scripts for its CX 26.3 engine before writing new ones.
      effect: Newer Wine (11-based) with CodeWeavers' 2026 fixes. Highball's CX 26.3 engine + D3DMetal ran GoW for 36 minutes rated 'perfect' on an M5 (dots not mentioned). Reuses existing free work instead of duplicating it. | cost: Half a day to 2 days (build plus the ntdll/macdrv pins in engine.md) | risk: Medium. Engine port defects and pin changes; the M5 result may not carry over to an M3. | evidence: F35, F36, F6
  - [A6] Report the cross-backend evidence upstream.
- DXMT: open a GitHub issue or a Discord #reports thread, attaching a Metal capture of one dot.
- D3DMetal: use Apple Feedback Assistant with the unfiltered D3DM logs, as the Read Me instructs.
      effect: The only path to a vendor fix for D3DMetal, which we may not modify. DXMT maintainers have resolved similar reports when given a capture. | cost: 1–2 h, including the capture | risk: None | evidence: F1, F3, F4, F5, F19
  - [A7] Ragnarök readiness: use D3DMetal (DX12; Metal 4 is the default on macOS 27); keep ROSETTA_ADVERTISE_AVX=1 because the game needs AVX/F16C; use DLSS through MetalFX; expect 40–45 fps at 1080p Medium/High on an M2 Max or M4 class chip; avoid the in-game Settings menu if it crashes, and edit the config file instead.
      effect: A working Ragnarök launch without a patched exe. No white-dot reports exist for Ragnarök on Mac. | cost: Install time only | risk: Medium. Settings-menu crash (M4 Pro report), CodeWeavers rates it 'Limited Functionality', and 16 GB machines stutter (we have 36 GB). | evidence: F28, F29, F30, F31, F22
Unknowns:
  - The GoW (2018) CodeWeavers compatibility page (rating, last-tested version, tips) is behind a Cloudflare challenge and has no Wayback capture. The bypass was not attempted.
  - DXMT Discord #reports (dxmt.report) and Highball Discord: not searchable.
  - Reddit content: direct fetches are blocked (403), and the pullpush API now refuses agents. Only search-engine snippets were used.
  - YouTube on-screen FPS numbers and comments: caption tracks returned 0 bytes, so only descriptions were used.
  - Whether M5 (or newer) GPUs truly lack the dots: there are only two short Highball reports with no low-light confirmation.
  - Whether GoW branches its shaders on DXGI VendorId 0x1002 vs 0x106B. Vendor-extension code (AGS, NvAPI) exists, but no evidence was found either way.
  - Whether CrossOver's DXVK/DXMT configs spoof the vendor ID for this game. This affects how strongly F14 can be read.
  - Whether DLSS is offered in-game under D3DMetal when the adapter reports 'AMD Compatibility Mode' and D3DM_ENABLE_METALFX=1.
  - Whether the early-2022 DXVK runs (game v1.0.1–1.0.5) were free of dots, which would implicate a later game patch, or simply unreported.
  - What SteamDeck=1 actually changes in GoW 2018: there is no string in the exe, and the claim of an fps gain comes from one YouTuber.
  - The ProtonDB per-report text for GoW/Ragnarök. Only the summaries were accessible.
  - The MacGamingDB report dates are decoded from cuid ids. One (CX 26.1, decoded as 2025-11-09) conflicts with CrossOver's release dates, so the dates are approximate.
Skeptic says missing:
  - DXVK upstream ships a GoW.exe app profile (src/util/config/config.cpp:306-312; commits 42c06ceb51 2022-01-14 'Enable performance options for God of War', 703cc78cc0 'Disable NVAPI hack', 119c1ececb 2022-03-24 'frame latency 1'). Its comment, 'God of War - relies on NVAPI/AMDAGS for barrier stuff, needs nvapi for DLSS', says what the vendor extensions actually control (UAV barrier/overlap), with relaxedBarriers=True and maxFrameLatency=1. This is more useful for D3DMetal/DXMT barrier and latency tuning, and for the sparkle hypothesis (UAV hazard/race), than the adapter-ID theory. Prior specs have no 'relaxedBarriers' entry.
  - The two M5 '5/5' reports are both from one user, halite-inc (highball-db #79, 1 minute, Highball 0.9.1-gptk4, Sikarugir engine; #254, 36 minutes, engine x64-crossover26.3-r10, Highball 0.0.0-dev, 'macOS 27.2', which is implausible on 2026-09-29). They are not independent, and #254 does not say it used GPTK 4.
  - The summary says Highball was 'released 2026-10-06'. That is wrong: v0.1.0 was published 2026-08-23. 0.10.10 is the latest, released 2026-10-06, and report #46 used Highball 0.9.9 on 2026-09-14. Free peers left out: gauthierpiarrette/highball-engine (LGPL, CI build from the CrossOver 26.3 tarball, plus an arm64 Wine+FEX line that has no renderer yet; its README warns that Rosetta mostly ends in macOS 28), Sikarugir (Gcenx, active 2026-10-05), frankea/winecx-gptk (CI build of a GPTK-capable winecx from CX 25 sources), and Whisky, archived 2025-05.
  - In dxmt#194 (2026-07-15), Gcenx says WineHQ packages no longer carry DXMT patches, and that the interface DXMT needs 'became broken in wine-11.12 and ... more broken with wine-11.13'. That bears on the owner's WineHQ 11.15 + DXMT 0.80 runner and on long-term maintenance. DXMT main also has an early d3d12.dll, which the maintainer says not to use yet, so 'Ragnarök = D3DMetal only' holds for now.
  - Free upscaling paths for the owner's 3008x1692 render that the angle left out. DXMT_METALFX_SPATIAL_SWAPCHAIN=1 (dxmt d3d11_swapchain.cpp:1116) gives MetalFX spatial upscaling at the swapchain. On D3DMetal, MetalFX also needs nvngx-on-metalfx renamed and nvngx.dll plus nvapi64.dll copied into system32 (GPTK4 Read Me lines 35-38). It is also unverified whether GoW offers DLSS at all while D3DMetal reports 'AMD Compatibility Mode' (0x1002).
  - GPTK4 Read Me line 52 documents D3DM_MAX_FPS, a D3DMetal-side frame cap that helps frame-pacing consistency. The angle recommends only the in-game limiter.
  - ROSETTA_ADVERTISE_AVX cannot cause the sparkles: dots were reported on 2023-09-27 under Sonoma (macOS 14), and the Read Me (line 46) says the variable only works on macOS 15 and later. GoW 2018 does not need AVX, so a perf A/B with it off is cheap. Only Ragnarök needs it. The angle did not draw this conclusion.
  - The MoltenVK fast-math A/B (MVK_CONFIG_FAST_MATH_ENABLED; current documented default 2 = fast math unless the shader opts out) only affects the DXVK+MoltenVK path. The owner has no working DXVK runner, and CX 25 users report DXVK does not launch. D3DMetal has no documented equivalent knob, and DXMT compiles through its own airconv path. 'A cheap A/B with no rebuild' is therefore overstated for the owner's current engines.
  - Nothing addresses the measured CPU cost (D3DMetal at 230-290% CPU, Mac running hot, DXMT feels faster). There is no matched DXMT-vs-D3DMetal fps or frametime comparison at the same settings on the owner's M3 Pro. Patch 1.0.9's small-object culling and AMD shader-cache notes were also not tied to Mac CPU overhead.
  - The root-cause step still undone: a Metal GPU frame capture of a sparkle frame with Xcode pixel history. For D3DMetal: MTL_CAPTURE_ENABLED=1 D3DM_DXIL_PROCESS_DEBUG_INFORMATION=1 plus gpucapture (GPTK4 Read Me lines 58-67). For DXMT: DXMT_CAPTURE_FRAME, already planned in gow-dxmt-render-bugs.md:405. Add Metal shader validation to catch out-of-bounds or uninitialised reads. Also: filing D3DM logs through Feedback Assistant, as the Read Me suggests, is the only free route to an Apple-side fix. Community reports cannot replace these steps.
  - An unverified PS5 report (YouTube 4chA6DFnY0E, 2022-11-09) describes sparkling white dots on certain objects in both GoW 2018 and Ragnarök, so a content or engine-side component, such as specular aliasing under TAA, is not excluded. Separately, the AMD forum (pcforum.amd.com 0D5Pd00001OmOPuKAN) reports a barcode-like shadow in Ragnarök on a 9070XT under Windows, so Windows vendor-driver bugs affect both games.
  - The angle does not explain how CrossOver and D3DMetal work: the Wine layering, winemac.drv's d3dmetal glue (cx263 dlls/winemac.drv/d3dmetal.c), the D3DMetal DXIL-to-Metal pipeline, and where 'AMD Compatibility Mode' comes from. The string is not in the winecx source, so it originates in D3DMetal. A community angle cannot cover this, but it matters for the user's question.

## sparkle-root-cause
Summary: This pass found one way both DXMT and D3DMetal measurably break D3D rules: custom sampler border colours. God of War creates two samplers whose border colour is (32,32,32,32). Metal has only three fixed border colours, and both layers return opaque white (1,1,1,1) instead of 32. DXVK on MoltenVK picks white for this colour too. Every other rule I probed matches D3D on D3DMetal; DXMT 0.80 additionally breaks two rules of its own. I tested this with my own small D3D11 programs on both runners (mprobe/*.out): compute and pixel shaders, f32tof16, NaN and Inf idioms, sin, out-of-bounds reads, texel snapping and border colours. The two DXMT-only bugs are (a) f32tof16 overflow gives Inf (0x7c00) where D3D and D3DMetal give 65504 (0x7bff), and (b) out-of-range typed-buffer reads return the neighbouring data instead of 0. Because they are DXMT-only, they cannot explain the sparkles shared with D3DMetal, though they may add extra dots under DXMT. On the CPU side, Rosetta matched x86 on every probe (SSE, AVX, F16C, FMA, rcp/rsqrt, DAZ/FTZ, minss NaN rules), and the dots were reported in February 2024, before Rosetta could advertise AVX. So the CPU side is unlikely. Ranked by fit with all the evidence: (1) the border colour, the only measured deviation shared by every Metal backend and absent on Linux drivers that support custom borders; how much it matters depends on what the game samples with it. (2) Shared undefined behaviour: DXMT never zero-initialises its temp or output registers, and Windows drivers give 0 in this case (vkd3d-proton#3339 precedent: dots after TAA). Whether D3DMetal zero-initialises is unknown. (3) Fast-math rewrites of whole expressions; single NaN/Inf idioms are fine in both layers. (4) Apple sampler LOD and filtering precision causing specular aliasing. Tests on the game side are the cheapest: settings not yet tried (Atmosphere, Shadow, Filter, Texture) and ROSETTA_ADVERTISE_AVX=0. The decisive diagnostic is a DXMT in-process Metal frame capture (no SIP change needed) with Xcode pixel history on one dot. The realistic fix path is a DXMT fork built in CI with env toggles (border fallback, zero-init, fast-math off, f32tof16 clamp) to bisect. A real fix would then be shader-side border emulation and zero-init in DXMT, upstreamable. D3DMetal has no knob for any of these and cannot be modified, so the only route there is a Feedback Assistant report with the probe repro.
Findings:
  - [F1] (obs, local-log, 2026-10-10) D3DMetal (GPTK 4.0b2 on CW Wine 25.1) returns opaque white (1,1,1,1) for a sampler with BorderColor (32,32,32,32). D3D requires 32. With a LESS_EQUAL comparison sampler and ref 2.0, the border tap returns 0 (D3D: 1). This was the same in compute and pixel shaders.
      evidence: probe output: 'border sample (uv -0.5) = 1 1 1 1 [D3D: 32 32 32 32]'; 'SampleCmp LE ref 2: border=0'
      source: /private/tmp/claude-501/-Users-parthsingh/54265fde-afed-4e3e-9a2e-3324e9627dd4/scratchpad/mprobe/d3dm.out (and d3dm3.out, pixel shader); probe source probe.c, probe.hlsl, probe3.c
      status: VERIFIED
  - [F2] (obs, source-code, 2026-10-10) DXMT 0.80 gives the identical border result: (1,1,1,1) and comparison 0. It logs 'Unsupported border color (32, 32, 32, 32)' and falls back to WMTSamplerBorderColorOpaqueWhite.
      evidence: dxmt.out / dxmt3.out; d3d11_state_object.cpp:743-760 (default OpaqueWhite at :743, WARN in the else-branch)
      source: /Users/parthsingh/Developer/mac-win-gaming/scratch/dxmt-src/src/d3d11/d3d11_state_object.cpp:743-760; scratchpad/mprobe/dxmt.out
      status: VERIFIED
  - [F3] (obs, local-log, 2026-10-10) The game creates exactly this kind of sampler (border 32,32,32,32), logged twice under DXMT.
      evidence: notproton-wine.log L551 and L559 (from the earlier DXMT run, as recorded in the spec)
      source: /Users/parthsingh/Developer/mac-win-gaming/spec/gow-dxmt-render-bugs.md:18-21
      status: REFUTED: The primary source can no longer be checked. notproton-wine.log has been overwritten: it is now 69 lines, last modified 11:33 by a D3DMetal run, and has no sampler or border lines. L551 and L559 now exist only second-hand, in spec/gow-dxmt-render-bugs.md:18-21 and the earlier workflow output tasks/w2nvbj55b.output. 'Exactly this kind of sampler' also overclaims. DXMT's WARN prints only the border colour, so the game samplers' Filter, ComparisonFunc, address modes and bound SRV format are unknown. The probe's settings (point filter, LESS_EQUAL, R32/D32 float, ref 2) are assumptions. DXMT caches state objects and warns only on a cache miss, so two warnings mean two distinct sampler descs share this border, perhaps one comparison sampler and one plain sampler. | corrected: An earlier DXMT run (log since overwritten, recorded in spec:18-21) logged the border warning (32,32,32,32) for two distinct sampler descriptions. We do not know their filter, comparison function or the texture formats they sample. Re-capture the log, and make the WARN also print Filter, ComparisonFunc and the address modes.
  - [F4] (obs, source-code, 2026-10-10) DXVK without VK_EXT_custom_border_color falls back to the nearest standard colour by sum of absolute differences, which for (32,32,32,32) is OPAQUE_WHITE. MoltenVK (Metal) lacks custom border colours, so the DXVK+MoltenVK route also returns white. Linux drivers expose custom border colours, so Proton would get 32.
      evidence: dxvk_sampler.cpp:84-125 determineBorderColorType ('use the sum of absolute differences to find the closest fallback'); Metal enum has only transparentBlack/opaqueBlack/opaqueWhite; the runner's MoltenVK 1.4.0 lists no VK_EXT_custom_border_color (spec)
      source: https://github.com/doitsujin/dxvk/blob/master/src/dxvk/dxvk_sampler.cpp (master 71ec7b5be6); https://developer.apple.com/documentation/metal/mtlsamplerbordercolor
      status: REFUTED: Partly right. DXVK master 71ec7b5be6 (2026-10-10) dxvk_sampler.cpp:84-130 does use a sum-of-absolute-differences fallback, which picks OPAQUE_WHITE for (32,32,32,32). For comparison samplers it compares only the R component, and the result is still white. Metal's MTLSamplerBorderColor has only transparentBlack, opaqueBlack and opaqueWhite (developer.apple.com JSON, fetched 2026-10-10). MoltenVK 1.4.0 (dxmt.err extension list) has no VK_EXT_custom_border_color, and MoltenVK #1987 was closed NOT_PLANNED on 2024-03-04. Latest MoltenVK is v1.4.2 (2026-07-24). The claim is wrong that 'the DXVK+MoltenVK route also returns white'. The DXVK used on macOS is DXVK-macOS 1.10.x: Gcenx fork, branch 1.10.x pushed 2026-08-08, latest release v1.10.3-20230507-repack from 2024-07-23. Upstream v1.10.3 is the same. In both, dxvk_sampler.cpp:76-79 returns VK_BORDER_COLOR_FLOAT_TRANSPARENT_BLACK when custom border colours are unsupported. The master SAD logic belongs to DXVK 2.x, which is not what runs on MoltenVK here. The Proton/Linux part is plausible but was not checked driver by driver (inf). | corrected: Metal exposes only three border colours. DXMT 0.80 and D3DMetal 4.0b2 fall back to white. DXVK-macOS 1.10.x on MoltenVK falls back to TRANSPARENT BLACK (0,0,0,0), not white. Only DXVK 2.x master uses the SAD-to-white fallback. On Linux, DXVK 2.x and drivers with VK_EXT_custom_border_color pass 32 through (inf). If the white dots also appear under DXVK-macOS, as earlier MacGamingDB notes suggest, they appear with both a white and a black fallback. That counts against the border colour being the shared cause.
  - [F5] (obs, primary-doc, 2026-10-10) The D3D11 spec says border colours are used at the filtering precision of the format. It names a 'depth value that makes the comparison always pass' as a typical border use. For comparison samplers with refs in [0,1], white (1.0) behaves the same as 32. The deviation only matters for refs above 1 or for numeric (non-comparison) reads of float textures.
      evidence: D3D11.3 spec 7.18.9.1 Border Color; FL9 depth-sampler note ('A typical choice would be using a depth value ... that would result in the depth comparison always passing')
      source: https://microsoft.github.io/DirectX-Specs/d3d/archive/D3D11_3_FunctionalSpec.htm §7.18.9.1 (text lines 8102-8112, 8394-8402 of local dump scratchpad/d3dspec/spec.txt)
      status: unverified
  - [F6] (inf, primary-doc, 2026-10-10) God of War lights characters and volumetrics with a unified volume-texture indirect-lighting system. That makes 3D-texture reads near volume edges a plausible user of a non-comparison border sampler. This is unverified: the slides (689 MB pptx) were not downloaded.
      evidence: SMS GDC 2019 page: 'unified volume-texture based solution for indirect lighting of environments, characters and volumetric effects'
      source: https://sms.playstation.com/stories/gdc-2019-indirect-lighting/media/300
      status: unverified
  - [F7] (obs, local-log, 2026-10-10) f32tof16 overflow differs between the layers. D3DMetal gives 0x7bff (65504, as D3D requires) for 70000/65520/1e6. DXMT 0.80 gives 0x7c00 (Inf) and fc00 for -70000. So this is a DXMT-only bug and not the shared root cause.
      evidence: d3dm.out: '7bff 7bff 7bff 7bff'; dxmt.out: '7c00 7c00 7bff 7c00'; airconv CreateConvertToHalf is a plain air.convert (air_builder.cpp:1301-1318)
      source: scratchpad/mprobe/d3dm.out, dxmt.out; /Users/parthsingh/Developer/mac-win-gaming/scratch/dxmt-src/src/airconv/nt/air_builder.cpp:1301-1318
      status: VERIFIED
  - [F8] (obs, source-code, 2026-10-10) DXVK fixed the same f32tof16 Inf bug in 2020 for Trine 4 artifacts (#1826). It still lowers F32toF16 (clamp) and FtoI on every driver except RADV.
      evidence: commit 61a07fc9b 'Fix up incorrect infinity returned by f32tof16' (2020-11-21); dxvk_device.cpp:788-793
      source: https://github.com/doitsujin/dxvk/commit/61a07fc9b; https://github.com/doitsujin/dxvk/blob/master/src/dxvk/dxvk_device.cpp#L788-L793
      status: unverified
  - [F9] (obs, local-log, 2026-10-10) The NaN/Inf idioms match D3D in BOTH layers, in compute and pixel shaders: n!=n, max(NaN,0)=0, saturate(NaN)=0, min(NaN,1)=1, clamp(NaN)=0, min(Inf,65504)=65504, Inf*0=NaN, Inf-Inf=NaN, 1/0=Inf, rsqrt(0)=Inf, 0/0=NaN, sqrt(-1)=NaN, NaN comparisons false. sin(1e-4, 0.5, 100, 10000) is within about 2e-8 of exact in both. Single-instruction NaN/Inf folding is therefore ruled out on both.
      evidence: d3dm.out, d3dm3.out, dxmt.out, dxmt3.out lines 'NaN:', 'Inf:', '1/0=', 'sin('
      source: /private/tmp/claude-501/-Users-parthsingh/54265fde-afed-4e3e-9a2e-3324e9627dd4/scratchpad/mprobe/
      status: VERIFIED
  - [F10] (obs, primary-doc, 2026-10-10) Metal shader converter 4.0 turns NaN/Inf optimisation ON by default. The opt-out is IRCompatibilityFlagDisableNanInfOptimization (bit 9). The manual also warns that sin/cos precision may differ. Whether D3DMetal 4.0b2 sets bit 9 is unknown (binary not inspected), but F9 shows the common guards still work in D3DMetal.
      evidence: UserManual.md:18 changelog, :271-275 'NaN/Inf optimization ... enabled by default to match Metal's default behavior', :518 sine/cosine note; metal_irconverter.h:190-203 flag list
      source: https://developer.apple.com/metal/shader-converter/ (Version history: '4.0 ... NaN/Inf optimization on by default'); local copy scratchpad/msc4b2/x/MetalShaderConverter.pkg/Payload/opt/metal-shaderconverter/docs/UserManual.md
      status: unverified
  - [F11] (obs, source-code, 2026-10-10) DXMT airconv allocates temp, indexable-temp and output registers with plain allocas and never zero-initialises them (no memset or null store found). D3D11 calls temps uninitialised (reads undefined), but Windows drivers in practice return 0. Unwritten outputs and temps therefore become LLVM undef, and the Metal backend may produce garbage.
      evidence: dxbc_converter.cpp:325-361 (temps), :501-503 and :808-810 (outputs); grep for memset/zero-init in dxbc_converter.cpp returns nothing; D3D11 spec text line 7261 'Temporary storage ... is uninitialized'
      source: /Users/parthsingh/Developer/mac-win-gaming/scratch/dxmt-src/src/airconv/dxbc_converter.cpp:325-361,501-503,808-810
      status: unverified
  - [F12] (obs, issue-tracker, 2026-10-05) Precedent: Borderlands 4 white dots / 'fireflies' on Proton came from a pixel shader leaving SV_Target unwritten. Windows drivers write 0; on Vulkan the garbage became dots through TAA/DLSS. The fix was to zero-initialise fragment outputs.
      evidence: vkd3d-proton#3339 body ('When v == 0, SV_Target is left undefined ... TAA/DLSS turn that into dots. Windows drivers evidently write 0'), closed 2026-10-05
      source: https://github.com/HansKristian-Work/vkd3d-proton/issues/3339
      status: unverified
  - [F13] (obs, issue-tracker, 2026-10-10) Precedent: AC Origins 'white dots & lines' only in dark scenes, on AMD Windows and AMDVLK. The cause was hardware coordinate truncation (trunc_coord) for textureGather, fixed in the driver. It shows that sampler-coordinate rules can produce dots that are only visible in the dark.
      evidence: dxvk#3545 (2023-07-02, 'only appear in dark scenes'); AMDVLK#328 comment: 'related to trunc_coord ... radv disables trunc_coord for textureGather'
      source: https://github.com/doitsujin/dxvk/issues/3545; https://github.com/GPUOpen-Drivers/AMDVLK/issues/328
      status: unverified
  - [F14] (obs, local-log, 2026-10-10) On the Apple GPU (both layers), point sampling at u*W = 1-1/1024 picks texel 0. A D3D reference with exactly 8 sub-texel bits (RNE) picks texel 1, but the spec only requires 'at least 8 bits', so this is legal. Gather footprints match D3D at the tested positions. This is a hardware difference shared across all Metal layers, with low likely relevance.
      evidence: d3dm2.out == dxmt2.out: 'point texel at u*W=1-1/1024: 0 [D3D: 1]', gathers '1 2 2 1' / '0 1 1 0'; spec line 8467 'subtexel precision ... at least 8-bits'
      source: scratchpad/mprobe/d3dm2.out, dxmt2.out, probe2.c, probe2.hlsl
      status: unverified
  - [F15] (obs, local-log, 2026-10-10) Out-of-bounds reads: D3DMetal returns 0 for every case tested. DXMT 0.80 returns neighbouring data (9 9 9 9) for an out-of-range Buffer<float4> read, where D3D requires 0. Main 3bcaf16b fixes this. The bug is DXMT-only.
      evidence: d3dm4.out vs dxmt4.out 'Buffer<float4>[7] (4 elems) = 9 9 9 9'
      source: scratchpad/mprobe/d3dm4.out, dxmt4.out, probe4.c
      status: unverified
  - [F16] (obs, local-log, 2026-10-10) Under Rosetta 2 on this M3 Pro, x86 FP semantics are exact in every case probed, with and without ROSETTA_ADVERTISE_AVX=1: rcpss/rsqrtss (max rel err 2^-11.70, rcpss(1)=0x1.ffep-1 like Intel), minss/maxss NaN operand order, cvttss2si indefinite, MXCSR DAZ and FTZ handled separately, F16C cvtps2ph RNE/RTZ, FMA single rounding.
      evidence: rosetta-noavx.out, rosetta-avx.out, daz.out, ftz2.out
      source: /private/tmp/claude-501/-Users-parthsingh/54265fde-afed-4e3e-9a2e-3324e9627dd4/scratchpad/rosetta-fp/
      status: unverified
  - [F17] (inf, primary-doc, 2026-10-10) ROSETTA_ADVERTISE_AVX only publishes CPUID, on macOS 15+, and defaults to 0. The launch script forces it to 1. Character white dots were reported in February 2024 on CrossOver 23 with macOS 14-era Rosetta, which had no AVX advertising, so AVX is not a necessary cause.
      evidence: gptk4-readme.txt:46; compat_run.sh:46; r/macgaming 1avnm96 (2024-02-20) via spec
      source: scratchpad/gptk4-readme.txt:46; /Users/parthsingh/Developer/mac-win-gaming/src/engine/dylib/feats/compat_run.sh:46; spec/gow-dxmt-render-bugs.md:470-476
      status: unverified
  - [F18] (inf, community, 2026-10-10) The game ran on CrossOver 21.1 / macOS 12.1 (M1), when Rosetta had no AVX, so it does not need AVX. ROSETTA_ADVERTISE_AVX=0 is a safe A/B.
      evidence: AppleGamingWiki God_of_War ref 1 (2022-02-08, Crossover 21.1, macOS 12.1)
      source: https://www.applegamingwiki.com/wiki/God_of_War
      status: unverified
  - [F19] (obs, source-code, 2026-10-10) DXMT's fast-math state: pixel and compute shaders get contract, reassoc and arcp; all stages get afn and nsz; nnan/ninf are never set. Math calls use air.fast_*, which the author says honours NaN/Inf (935b71b). Precise fmax/fmin and compares are forced when an operand is constant or zero (35155a3, 6a25be4, ee3f414). There is no config switch to turn fast math off.
      evidence: git log in dxmt-main: 2c45910 (2024-06-29), 35155a3 (2025-09-17), 935b71b (2026-01-20) message 'NaNs&INFs are honored', 73a08b2, 3d8d2aa; dxbc_converter_base.cpp:2938-2959
      source: /private/tmp/claude-501/-Users-parthsingh/54265fde-afed-4e3e-9a2e-3324e9627dd4/scratchpad/dxmt-main (git log); /Users/parthsingh/Developer/mac-win-gaming/scratch/dxmt-src/src/airconv/nt/dxbc_converter_base.cpp:2938-2959
      status: unverified
  - [F20] (unk, source-code, 2026-10-10) DXMT never emits air.compile_options for its generated module; it only strips them from linked helper modules. Whether the AGX backend defaults such modules to fast math or invariance is unknown. The Metal toolchain needed to inspect AIR is not installed.
      evidence: airconv_context.cpp:178 removeNamedMetadata(*module,"air.compile_options") inside linkShader only; 'xcrun metal' → 'missing Metal Toolchain'
      source: scratchpad/dxmt-main/src/airconv/airconv_context.cpp:160-185
      status: unverified
  - [F21] (obs, primary-doc, 2026-10-10) Apple: [[invariant]] is only guaranteed with preserveInvariance or -fpreserve-invariance (default false). DXMT marks position air.invariant (4cd3f15, 'Not sure if it really has any effect') but sets no compile option. DXVK has declared SV_Position invariant since 11f08c7de (2020-01-22) to fix Z-fighting between shaders.
      evidence: Apple doc preserveInvariance 'The default value is false'; dxmt 4cd3f15 (2025-02-01); dxvk 11f08c7de
      source: https://developer.apple.com/documentation/metal/mtlcompileoptions/preserveinvariance; https://github.com/doitsujin/dxvk/commit/11f08c7de
      status: unverified
  - [F22] (obs, primary-doc, 2026-10-10) MoltenVK's MVK_CONFIG_FAST_MATH_ENABLED defaults to 2: fast math unless a shader requests SignedZeroInfNanPreserve or ContractionOff. DXVK requests SignedZeroInfNanPreserve and DenormFlushToZero for D3D11 when the device supports it (f5fa7a909). DXVK also added d3d11 floatControls disable for SotTR (307f43ff1) because enabling float controls caused rendering issues there.
      evidence: MoltenVK_Configuration_Parameters.md:201-223 (main 67b268269, 2026-10-08); dxvk f5fa7a909 dxbc_options.cpp patch; 307f43ff1 message
      source: https://github.com/KhronosGroup/MoltenVK/blob/main/Docs/MoltenVK_Configuration_Parameters.md; https://github.com/doitsujin/dxvk/commit/f5fa7a909
      status: unverified
  - [F23] (unk, community, 2026-09-29) Highball-db: two D3DMetal reports on Apple M5 (macOS 26.6.2 and 27.2, 1 min and 36 min) rate God of War 5/5 with nothing listed as imperfect. The DXMT report on M4 Pro notes 'Noise artifacts on Kratos and Atreus depending on lighting and depth'. M5 not showing dots would point at a GPU-generation factor, but the reports never say whether dots were looked for.
      evidence: highball-db#79, #254 (halite-inc), #46 (atkgitxp); db/games/god-of-war.json knownIssues
      source: https://github.com/gauthierpiarrette/highball-db/issues/254; https://github.com/gauthierpiarrette/highball-db/issues/46
      status: unverified
  - [F24] (obs, local-log, 2026-10-10) The GoW install ships libSceGnm.dll, libSceGpuAddress.dll and libSceJobManager.dll, a PS4-API compatibility layer on top of D3D11. Shaders sit in compressed *.shaderpack files. DXBC headers are visible, but the chunk data is compressed, so a static opcode scan was not possible.
      evidence: ls of the install dir; 3411 'DXBC' hits in 010_forest_010.shaderpack whose chunk tables decode as garbage
      source: ~/Library/Application Support/Steam/steamapps/common/GodOfWar/
      status: unverified
  - [F25] (obs, local-log, 2026-10-10) Settings not yet tried in the A/B: AtmosphereQuality=Original, ShadowQuality=Original, FilterQuality=Original, TextureQuality=Original, ModelQuality=Original. Current file: HDR=Off, Reflection/Occlusion=Disable, FSR/DLSS Off, RenderScale=100, VideoDevice=AMD Compatibility Mode.
      evidence: settings.ini contents
      source: ~/Library/Application Support/Steam/steamapps/common/GodOfWar/settings.ini
      status: unverified
  - [F26] (obs, primary-doc, 2026-10-10) The D3DM_MTL4=1 line in the GoW profile has no effect on this DX11 game. Per Apple it only selects the Metal 4 backend of D3DMetal's DirectX 12 layer.
      evidence: gptk4-readme.txt:50; profiles/1593500.env line 'D3DM_MTL4=1'
      source: scratchpad/gptk4-readme.txt:50; ~/Library/Application Support/notproton/profiles/1593500.env
      status: unverified
  - [F27] (obs, source-code, 2026-10-10) A DXMT frame capture works in-process with no debugger attach. It needs MTL_CAPTURE_ENABLED=1, DXMT_CAPTURE_EXECUTABLE=GoW (the exe base name with .exe stripped) and DXMT_CAPTURE_FRAME=n or F10. Apple's readme says debugging CrossOver Wine processes under D3DMetal needs SIP disabled (gpucapture on macOS 27).
      evidence: dxmt_capture.cpp:11-17; util_env.cpp:66-75 (getExeBaseName strips .exe); gptk4-readme.txt:60-66
      source: /Users/parthsingh/Developer/mac-win-gaming/scratch/dxmt-src/src/dxmt/dxmt_capture.cpp:11-17; src/util/util_env.cpp:66-75
      status: unverified
  - [F28] (inf, source-code, 2026-10-10) DXMT already passes per-sampler metadata (the LOD bias) through argument buffers to shaders. A custom-border-colour emulation (flag plus colour) could use the same channel.
      evidence: dxmt_context.cpp:330 'encoded_buffer[arg.StructurePtrOffset + 2] = ...sampler->lod_bias'; eec0b65a (2026-05-29, author feifan@codeweavers.com)
      source: scratchpad/dxmt-main/src/dxmt/dxmt_context.cpp:330
      status: unverified
  - [F29] (inf, issue-tracker, 2026-10-10) Linux/Proton has no white-dot reports for this game (Proton#5511, 27 comments), and DXVK's God of War issues are crashes and performance. Together with F1/F2/F4 this points at something common to all Metal backends rather than at Wine's shared CPU-side code.
      evidence: spec summary of gh api over Proton#5511 and dxvk issue search
      source: https://github.com/ValveSoftware/Proton/issues/5511; /Users/parthsingh/Developer/mac-win-gaming/spec/gow-dxmt-render-bugs.md:465-467
      status: unverified
Actions:
  - [A1] Game-side bisect at one fixed low-light spot, one change per relaunch and screenshots. Try AtmosphereQuality=Low, ShadowQuality=Low, FilterQuality=Min, TextureQuality=Low, all untried so far. Leave the earlier eliminated toggles as they are.
      effect: Localises the pass. Border-colour or volume-texture use predicts Atmosphere or Shadow sensitivity. Specular aliasing from LOD/aniso predicts Filter/Texture sensitivity. | cost: 20-30 min, no rebuild | risk: none (settings.ini only; back it up) | evidence: F25, F6, F5, F14
  - [A2] Add ROSETTA_ADVERTISE_AVX=0 to profiles/1593500.env for one run. compat_run.sh:46 honours an existing value.
      effect: Expected no change, which closes the CPU/Rosetta branch for good. If the dots do change, the cause is an AVX code path in the game. | cost: 5 min | risk: low (the game ran without AVX on CrossOver 21) | evidence: F16, F17, F18
  - [A3] On the DXMT runner, take an in-process Metal frame capture: MTL_CAPTURE_ENABLED=1 DXMT_CAPTURE_EXECUTABLE=GoW DXMT_CAPTURE_FRAME=<n> (or F10). Open the .gputrace in Xcode 27 and use pixel history on one dot. Check whether the draw that first produces it binds a border-32 sampler, reads an unwritten output or temp, or writes Inf/huge values.
      effect: The one decisive diagnostic that names the pass and shader, and so picks between the border, uninitialised-register and fast-math hypotheses. | cost: 1-2 h. The shader debugger may also need the free Metal Toolchain component (xcodebuild -downloadComponent MetalToolchain); this is a download and needs the user's OK. | risk: none (read-only) | evidence: F27, F20
  - [A4] Fork 3Shain/dxmt at main e94c312 (it already fixes the typed-buffer out-of-bounds bug) and build it in GitHub Actions with env toggles: DXMT_BORDER_FALLBACK=white|black|clamp (d3d11_state_object.cpp:743-760); zero-initialise temps and outputs (memset the allocas at dxbc_converter.cpp:325-361 and :501/:808); fast math off (UseFastMath no-op and FastVariant=false); clamp f32tof16 to ±65504 unless the input is Inf (DXVK 61a07fc9b logic). A/B each toggle at the A1 spot.
      effect: Bisects the shared causes on DXMT. If border or zero-init removes the dots, the root cause is confirmed for every Metal layer, because D3DMetal shows the same border deviation. | cost: 3-6 h (patch, CI, install into a copy of the runner as in the spec) | risk: medium: dev build, shader cache rebuild (v18→26), small performance cost for zero-init and safe math | evidence: F2, F7, F8, F11, F15, F19
  - [A5] If A4 confirms the border cause, implement real custom-border emulation in DXMT. Pass a flag and colour via the per-sampler metadata slot used for lod_bias (dxmt_context.cpp:330), then select border vs sample in airconv when coordinates fall outside [0,1] for samplers marked BORDER. Upstream as a PR. If zero-init confirms instead, upstream a d3d11 option or a default zero-init.
      effect: A permanent fix on the free DXMT engine, with no D3DMetal dependency. | cost: 1-2 days | risk: medium (shader-gen change; must be scoped to unsupported border colours only) | evidence: F28, F2, F11
  - [A6] For D3DMetal, which has no knob for border, zero-init or fast math and must not be modified, file Feedback Assistant. Attach mprobe/probe.exe, probe.hlsl and d3dm.out showing border (32,…)→(1,1,1,1) and SampleCmp border=0. Use DXMT as GoW's engine once the A4/A5 fix lands.
      effect: The only route to a D3DMetal fix. It meanwhile justifies keeping DXMT as GoW's default backend, since the user also finds DXMT faster. | cost: 30 min | risk: none | evidence: F1, F10
  - [A7] Keep scratchpad/mprobe (probe.exe … probe4.exe plus .dxbc) as a regression suite and rerun it on every new DXMT or GPTK build. Check f32tof16, border, NaN/Inf idioms, out-of-bounds reads and texel snapping against the [D3D: …] columns.
      effect: Detects semantic regressions in one minute without launching the game. | cost: already built; 1 min per run | risk: none | evidence: F1, F2, F7, F9, F14, F15
Unknowns:
  - Which pass or shader binds the two (32,32,32,32) border samplers, whether they are comparison samplers, and what texture format they read. This decides whether the white fallback matters (F5).
  - Whether D3DMetal zero-initialises DXBC temps and outputs, and whether it sets IRCompatibilityFlagDisableNanInfOptimization (closed binary; not inspected per rules).
  - Whether Metal's AGX backend applies fast-math or invariance defaults to AIR modules that carry no air.compile_options, which affects DXMT. Inspecting this needs the Metal Toolchain download.
  - Whether M5 Macs really lack the dots: two 5/5 D3DMetal reports never mention artifacts either way.
  - Whether the CrossOver 24 DXVK+MoltenVK route really showed the dots: MacGamingDB says yes, while Tsai's 2022 CrossOver 21 video reportedly did not.
  - Contents of the GoW GDC 2019 indirect-lighting slides (689 MB pptx not downloaded; needs user permission) and whether volume textures are sampled with BORDER addressing.
  - Whether GoW's shaders read uninitialised registers or leave render-target outputs partly unwritten. Shaderpacks are compressed, so static DXBC analysis was not possible.
  - DXMT Discord #reports and the CodeWeavers forum thread (Cloudflare) remain unsearched.
Skeptic says missing:
  - Untested shared candidate that fits the evidence better: float16 and R11G11B10 render-target and typed-UAV overflow. D3D11.3 FS §3.2.2 (fetched 2026-10-10) says a large float32 written to a 16-bit float RenderTarget must give 'the maximum representable ... value ..., NOT including signed infinity'. Metal's RT conversion probably rounds to nearest, which overflows to Inf (inf). DXMT main commit 2ac7d10 (Feifan He, 2026-06-17, 'sanitize rtv clear color ... To match native D3D behavior', dxmt_format.cpp:1372-1384) clamps clear colours to ±65504, but nothing clamps pixel-shader outputs. Inf in an HDR buffer spreads through TAA and bloom as white dots. Auto-exposure in low light raises the values, which fits 'worse at night'. Cheapest decisive probe: extend mprobe to write 70000 and 1e6 to R16G16B16A16_FLOAT and R11G11B10_FLOAT render targets and typed UAVs, plus an additive blend of 60000+60000, on both layers.
  - The border-colour deviation is narrower than ranked. D3D clamps the border to the format's range (FS §7.18.9.1), so white is already correct on UNORM, sRGB, D16 and D24 targets. With depth refs in [0,1], comparison samplers differ only when ref is exactly 1.0. The bound SRV format and ComparisonFunc have to be known before ranking it #1. It would also change whole off-texture regions, not single-pixel sparkles.
  - DXVK-macOS falls back to transparent black, not white. So the claim that every Metal backend returns white is false, and dots seen under DXVK-macOS would count against the border hypothesis.
  - The probe output contradicts 'every other rule matches': d3dm2.out and dxmt2.out both give point texel 0 at u*W=1-1/1024 where the annotation says D3D:1. This is legal under the spec ('at least 8 bits' subtexel, FS §7.18.16.1) but differs from Windows hardware that snaps to exactly 8 bits. Gather matched. It is a shared Metal-vs-Windows-hardware difference that the summary left out.
  - Reference implementations for a border fix on Apple GPUs: Mesa Honeykrisp (Asahi Vulkan, MIT licence) exposes VK_EXT_custom_border_color on the same GPUs. It emulates the custom colour with a clamp-to-0 / clamp-to-1 sampler pair plus shader math (gitlab mesa main src/asahi/vulkan/hk_sampler.c, 'we need both clamp-to-1 and clamp-to-0 variants'; hk_physical_device.c:154,501-503). AGX hardware has a 'Custom' border-colour mode (src/asahi/genxml/cmdbuf.xml:342-347, 372-377) that Metal does not expose. MoltenVK #1987, comment by cdavis5e (2023-08-08): custom border colours 'need an undocumented SPI'. That gives a DXMT fork a concrete design instead of a vague 'shader-side emulation'.
  - Lost evidence: the DXMT-run notproton-wine.log was overwritten by later runs. Keep a per-run log copy, and add Filter, ComparisonFunc and AddressU/V/W to DXMT's border WARN. A one-line change would identify the game's two samplers without a frame capture.
  - Probe environment mismatch: the DXMT probe reported 'Apple M3 Pro vendor=106b' (no AMD spoof), while the game ran with vendor 0x1002. The game folder has no amd_ags_x64.dll (obs ls, 2026-10-10), so AMD AGS intrinsics are ruled out. Whether the game takes vendor-specific shader paths is still unknown.
  - For the user's CrossOver question: DXMT's main developer commits from a codeweavers.com address (commit 2ac7d10), so upstream DXMT fixes probably reach CrossOver's DXMT backend (inf). Fixes the user upstreams to DXMT would therefore help both the free route and CrossOver users.

## alternatives-landscape
Summary: Landscape as of 2026-10-10, for an M3 Pro on macOS 27.0.1 running God of War (DX11) with no paid software.

Three facts set the strategy.

1. **Rosetta.** Apple says macOS 27 is the last release with general-purpose Rosetta. After it, Apple keeps only "a subset … aimed at supporting older unmaintained gaming titles, that rely on Intel-based frameworks." Whether that subset covers x86 Windows games running under Wine is not public (F1).

2. **D3DMetal cannot be fixed by us and cannot follow us to ARM64.**
   - GPTK §2D forbids modifying or reverse-engineering it. §2A(iii)/§2C do allow non-commercial redistribution of the redist files (F14).
   - The 4.0b2 binaries are x86_64-only (F13).
   - CodeWeavers' own ARM64/FEX CrossOver Preview ships without D3DMetal and recommends DXMT (F4).
   - DXMT is LGPL, copyright CodeWeavers, and the only translator we may fix. Its main branch is adding ARM64EC builds and D3D12 (F33).

3. **The white sparkles are not unique to our stack.** They are reported on CrossOver with DXVK, D3DMetal and DXMT, and on Heroic+GPTK. Paying for CrossOver would not fix them (F40).

The CPU/heat gap has a cheap, overlooked cause: msync is OFF in our runs (WINEMSYNC=0 carried over), although our CW 25.1 engine contains msync (F37). There is also no frame cap, even though both layers support one (F15, F34).

**Ranked free stack, today (Rosetta present):**
1. Our NotProton fork on an engine rebuilt from CodeWeavers' LGPL CrossOver 26.3 source (Wine 11.0; D3DMetal glue, msync and the DXMT driver table). Alternatives are dappermint's CX 26.3-on-Wine-11.19 tree, or porting Dormison's D3DMetal 4.0 host-callback table (F21, F22, F25, F23).
   - Settings: msync on, an FPS cap, DXMT as the default DX11 path (fixable), user-imported unmodified D3DMetal 4.0 as an option and for DX12.
2. Short of a rebuild: keep CW 25.1 + D3DMetal 4.0b2 but turn on msync, set D3DM_MAX_FPS, and try DLSS→MetalFX.
3. Alternative free stacks to borrow from or compare against:
   - Dormison/Sevoflurane: technically closest to "Proton for Mac", but two weeks old (F23, F24).
   - Sikarugir Wine 11 + Template 1.0.21: mature; engine source provenance unknown (F27).
   - Highball + highball-engine: God of War on D3DMetal rated 5/5 on M5 (F28).
   - frankea/Whisky (F26).
4. Heroic + Gcenx GPTK 3.0-3: old Wine 7.7 base; the dots are reported there too (F31, F16).

Not fit:
- Original Whisky (archived) and Mythic (stalled) (F26, F30).
- Lutris (no macOS client) (F32).
- Gcenx WineHQ builds: no DXMT, no D3DMetal glue (F17).
- Parallels/VMware: God of War unplayable or poor (F38).
- Cloud: GeForce NOW is free with 1-hour sessions, but it is not a local "Proton" (F39).

**2027 (macOS 28):**
1. ARM64 Wine + FEX via ARM64EC (Hangover DLLs + a Darwin FEX helper, the recipe in highball-engine) + ARM64EC DXMT + our winemac DXMT export (F10, F33). This needs Apple's cross-architecture entitlement (F5) or SIP off, and the free-account variant was reported blocked (F7).
2. Track the CrossOver 27 source drop: CodeWeavers targets early 2027 for D3DMetal on ARM64 (F4).
3. Fallback: stay on macOS 27 for gaming.

Upstream WineHQ ARM64-macOS and Metal-swapchain work is merging but incomplete (F8, F18).
Findings:
  - [F1] (obs, primary-doc, 2026-09-01) Apple: macOS 27 is the final release to support Rosetta for Intel-only apps; afterwards it keeps only a subset of Rosetta for older unmaintained games that rely on Intel-based frameworks.
      evidence: Apple Developer News, Sept 1 2026, 'Upcoming changes to Rosetta support': 'macOS 27: Final release to support Rosetta … Rosetta functionality for older, unmaintained gaming titles that rely on Intel-based frameworks will continue to be supported.' Apple doc 'About the Rosetta translation environment', Important aside: 'available through macOS 27 … Beyond this timeframe, we will keep a subset of Rosetta functionality aimed at supporting older unmaintained gaming titles'
      source: https://developer.apple.com/news/?id=w5ngl9k2 ; https://developer.apple.com/documentation/apple-silicon/about-the-rosetta-translation-environment
      status: VERIFIED
  - [F2] (obs, primary-doc, 2026-07-31) CodeWeavers reads Apple's plan as Rosetta 2 being 'largely discontinued with macOS 28 next year'.
      evidence: CodeWeavers blog (M. Johnson), 'CrossOver Preview: The right to bear ARM64 on Mac', intro paragraph
      source: https://www.codeweavers.com/blog/mjohnson/2026/7/31/crossover-preview-the-right-to-bear-arm64-on-mac
      status: unverified
  - [F3] (unk, inference, 2026-10-10) Nothing public says whether Apple's post-macOS-28 'gaming subset' of Rosetta will run x86_64 Wine and Windows games.
      evidence: Neither Apple text names Wine or translated Windows binaries. They only say 'titles that rely on Intel-based frameworks' (F1 sources)
      source: https://developer.apple.com/news/?id=w5ngl9k2
      status: unverified
  - [F4] (obs, primary-doc, 2026-07-31) The CrossOver Preview (Jul 31 2026) ships native ARM64 Wine with CodeWeavers' custom macOS FEX for i386/x86_64.
- Builds are universal, and the ARM64 parts need macOS 26.5 or later.
- 'No D3DMetal in this build'; ARM64 DXMT is included and recommended.
- The known gaps are targeted for CrossOver 27 'early next year'.
      evidence: CodeWeavers blog, sections 'How we got here' (July 2026 milestone), 'Where we're going' (limitations, CrossOver 27 target) and 'What to test' (arm64 builds are universal, need macOS 26.5+, include ARM64 DXMT)
      source: https://www.codeweavers.com/blog/mjohnson/2026/7/31/crossover-preview-the-right-to-bear-arm64-on-mac
      status: VERIFIED
  - [F5] (obs, primary-doc, 2026-08-07) Native ARM64 Wine with FEX on macOS needs OS features added in macOS 26.5 / Xcode 26.4, and they are gated by restricted entitlements.
- Features: the x18 custom ABI, 4K-page spawn, a PAGEZERO remap linker flag, and per-thread TSO (thread_set_x86_64_compat).
- Entitlements: com.apple.developer.cross-architecture-support (paid account) or -unmanaged (free account).
- The only alternative is disabling SIP and using boot-args.
      evidence: Brendan Shanks (CodeWeavers), wine-devel thread 'Wine on ARM64 macOS', sections x18 / 4K pages / PAGEZERO / TSO / Entitlements
      source: https://list.winehq.org/hyperkitty/list/wine-devel@list.winehq.org/thread/CKG5CEN2BE5VRXZ7O7NX4YUSBH3247WH/
      status: unverified
  - [F6] (obs, source-code, 2026-10-10) The macOS 27.0 SDK on this Mac declares the new ARM64-Wine APIs.
      evidence: MacOSX.sdk (27.0) declares:
- usr/include/spawn.h:165 posix_spawnattr_set_4k_page_size_np, __API_AVAILABLE(macos(26.0))
- usr/include/mach/mach_traps.h:305 thread_set_x86_64_compat(uint32_t enable)
- usr/include/os/arch/arm64.h:45 os_set_custom_x18_abi_enabled
      source: /Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk/usr/include/
      status: unverified
  - [F7] (obs, community, 2026-10-10) A developer could not enable the free-account cross-architecture entitlement and fell back to disabling SIP/AMFI. Apple publishes no entitlement documentation page for these keys.
      evidence: Same wine-devel thread, reply by labtec835: 'trying to add it manually as a capability failed (blocked by security policy) … I have disabled SIP and AMFI'. Apple's doc JSON for com.apple.developer.cross-architecture-support(-unmanaged) returned no document
      source: https://list.winehq.org/hyperkitty/list/wine-devel@list.winehq.org/thread/CKG5CEN2BE5VRXZ7O7NX4YUSBH3247WH/
      status: unverified
  - [F8] (inf, issue-tracker, 2026-10-10) ARM64-macOS support in upstream WineHQ is landing piecemeal and is not complete.
      evidence: GitLab MR search:
- Merged: !11402 (2026-07-16, bshanks, 'Hard code the host address space limit on macOS') and !11668 (2026-08-14, 'Populate the CPU name and vendor on ARM64 macOS').
- !12257 closed 2026-10-09.
- !11638 'Mac: Support Apple silicon mac for running native windows on arm softwares' is still open
      source: https://gitlab.winehq.org/wine/wine/-/merge_requests?search=arm64+macOS
      status: unverified
  - [F9] (obs, issue-tracker, 2026-10-07) Upstream FEX has no macOS plans. It is MIT-licensed and its latest release is FEX-2610.
      evidence: FEX-Emu/FEX#5046 'Mac Support', Sonicadvance1 2025-11-13: 'There are no plans for MacOS support in FEX at this time.' gh release list: FEX-2610 published 2026-10-07; repo license MIT
      source: https://github.com/FEX-Emu/FEX/issues/5046
      status: unverified
  - [F10] (obs, source-code, 2026-10-09) highball-engine (LGPL) has a working free ARM64 recipe, measured 2026-10-04 on an M4 / macOS 27.0, but no renderer yet.
- Recipe: upstream Wine 11.18 built natively, llvm-mingw ARM64EC, Hangover 11.16's FEX DLLs installed as xtajit64/xtajit, and a Darwin build of FEX's unix helper.
- It needs a signed loader carrying Apple's cross-architecture entitlement.
- Results: a prefix boots in 2.4 s, and x86 runs within 20% of Rosetta on a compute loop.
- No renderer because DXMT needs the Mac-driver Metal glue that only CrossOver's tree has.
- The CX 26.3 tree fails to load kernel32 on arm64 (c0000045).
      evidence: highball-engine README section 'The arm64 line'. inputs-arm64.json notes for wine, fex and toolchain. fex/fexunixlib_darwin.cpp. patches-arm64/0018-loader-arm64-macos-pagezero-reserve.patch and 0019-ntdll-arm64-macos-image-pages.patch
      source: https://github.com/gauthierpiarrette/highball-engine
      status: unverified
  - [F11] (obs, source-code, 2026-08-30) Hangover 11.16 (LGPL-2.1, released 2026-08-30) targets arm64 Linux only. On macOS its DLLs are useful only with a Darwin FEX helper (see F10).
      evidence: gh repo description 'Hangover runs Win64 and Win32 applications on arm64 Linux'; release hangover-11.16 2026-08-30; inputs-arm64.json fex note: 'Hangover's own helper is Linux-only … macOS answers with SIGKILL'
      source: https://github.com/AndreRH/hangover
      status: unverified
  - [F12] (obs, community, 2026-08-01) One community benchmark (M5 Air, macOS 27.0) found FEX in the CrossOver ARM64 Preview matched or beat its Rosetta build. The author flags thermal confounds and asks readers to treat FEX as 'at least as fast', not twice as fast.
- Dota 2 (DXMT): 59.1 fps average vs 30.4 on Rosetta; 1% lows 29.0 vs 8.7.
- FFXIV DX11 benchmark: 12624 vs 11966.
      evidence: Blendlogic, 'CrossOver ARM64 and FEX Tested', sections 'Dota 2: Three Ways to Run It' and 'The Benchmark You Can Run Yourself'
      source: https://blendlogic.com/posts/crossover-arm64-fex-mac-gaming.html
      status: unverified
  - [F13] (obs, local-log, 2026-10-10) The user's GPTK 4.0 beta 2 D3DMetal is x86_64-only.
- No arm64 slice: it cannot load into an ARM64 Wine process.
- No i386: it cannot serve 32-bit games.
- D3DMetal is therefore tied to Rosetta until Apple ships an arm64 build.
      evidence: `file` (Mach-O header read only):
- redist/lib/external/libd3dshared.dylib: 'Mach-O 64-bit … x86_64'
- external/D3DMetal.framework/Versions/A/D3DMetal: 'x86_64'
- wine/x86_64-windows/*.dll: 'PE32+ … x86-64'
- The redist has only wine/x86_64-unix and wine/x86_64-windows
      source: /private/tmp/claude-501/-Users-parthsingh/54265fde-afed-4e3e-9a2e-3324e9627dd4/scratchpad/gptk-eval/redist/lib
      status: VERIFIED
  - [F14] (obs, primary-doc, 2026-10-10) Apple's GPTK licence forbids modifying or reverse-engineering D3DMetal, but it does allow non-commercial distribution of the Redistributables. The project's note says 'forbids modifying or redistributing'; the redistribution half is wrong.
- Use is limited to 'developing, testing, or evaluating video games', so ordinary play is a grey area.
- Sikarugir and Gcenx already redistribute D3DMetal under these terms.
      evidence: License.rtf (textutil line numbers):
- §2A (l.32): '(i) install, internally use, and test … for the sole purpose of developing, testing, or evaluating video games … (iii) distribute the Apple Software solely for non-commercial purposes'
- §2C (l.36): 'any part of the Redistributables may be distributed separately … subject to the non-commercial restriction'
- §2D (l.38): 'may not … decompile, reverse engineer, disassemble … modify, or create derivative works'
      source: /private/tmp/claude-501/-Users-parthsingh/54265fde-afed-4e3e-9a2e-3324e9627dd4/scratchpad/gptk-eval/License.rtf
      status: VERIFIED
  - [F15] (obs, primary-doc, 2026-10-10) The GPTK 4.0b2 Read Me documents these knobs and tools:
- D3DM_MAX_FPS caps the frame rate.
- D3DM_MTL4 applies only to the DirectX 12 layer, so it does nothing for God of War (DX11).
- D3DM_ENABLE_METALFX turns DLSS into MetalFX.
- ROSETTA_ADVERTISE_AVX defaults to 0.
- gpucapture works on macOS 27, with SIP noted as required to debug CrossOver's Wine processes.
- Bugs go to Feedback Assistant.
      evidence: gptk4-readme.txt lines 46 (ROSETTA_ADVERTISE_AVX), 48 (D3DM_ENABLE_METALFX), 50 (D3DM_MTL4 '…DirectX 12 translation layer'), 52 (D3DM_MAX_FPS), 60-66 (gpucapture/SIP), 100 (feedbackassistant)
      source: /private/tmp/claude-501/-Users-parthsingh/54265fde-afed-4e3e-9a2e-3324e9627dd4/scratchpad/gptk4-readme.txt
      status: unverified
  - [F16] (obs, source-code, 2026-09-25) Gcenx's current state:
- homebrew-wine now ships only the game-porting-toolkit cask, 3.0-3 (released 2026-03-03), built from Apple's Wine 7.7 fork. The wine-crossover cask was deleted 2026-04-16.
- Gcenx's official WineHQ macOS packages are at 11.18 (2026-09-25).
      evidence: Casks/game-porting-toolkit.rb: version '3.0-3', requires_rosetta. Commit f201026 'Delete Casks/wine-crossover.rb' (2026-04-16). Release notes for Game-Porting-Toolkit-3.0-3: 'based on commit apple/homebrew-apple 2bc4428'. macOS_Wine_builds release 11.18 (2026-09-25). spec/d3dmetal-plan.md: the Gcenx GPTK wine reports 'wine-7.7'
      source: https://github.com/Gcenx/homebrew-wine ; https://github.com/Gcenx/game-porting-toolkit/releases/tag/Game-Porting-Toolkit-3.0-3 ; https://github.com/Gcenx/macOS_Wine_builds/releases/tag/11.18
      status: unverified
  - [F17] (obs, issue-tracker, 2026-07-15) Gcenx's WineHQ packages do not support DXMT. He was asked to stop adding patches to them, and an attempt to put the DXMT interface into upstream Wine stalled and then broke in 11.12/11.13.
      evidence: 3Shain/dxmt#194, Gcenx comment 2026-07-15: 'I was asked to no longer apply additional patches/hacks to the Winehq packages … an attempt to get an interface added into upstream wine itself that failed to go anywhere, that became broken in wine-11.12 and … wine-11.13'
      source: https://github.com/3Shain/dxmt/issues/194
      status: unverified
  - [F18] (obs, issue-tracker, 2026-10-05) Upstream Wine is building a standard Metal-layer path for DXMT-style backends, but it is not finished.
- Merged: !10935 'winemac: Add cross-process MetalViewSwapChain' (2026-06-01) and !12230 (2026-10-05).
- Still open: !11058 'winemac: Implement ExtEscape queries for Metal layer creation', described as 'for projects that implement … graphics backend directly on top of Metal … like DXMT'.
      evidence: GitLab API, merge_requests 10935, 11058 and 12230 (state, dates, description)
      source: https://gitlab.winehq.org/wine/wine/-/merge_requests/11058
      status: unverified
  - [F19] (obs, primary-doc, 2026-01-13) Wine 11.0 (2026-01-13) swaps %gs in the macOS syscall dispatcher so the Windows TEB and the macOS thread descriptor do not conflict. The earlier MR !6866 swaps GSBASE on macOS x86_64. These are the pieces the D3DMetal glue relies on.
      evidence: Wine 11.0 release description: 'On macOS, the %gs register is swapped in the syscall dispatcher.' MR !6866 merged 2025-07-28 'ntdll: On macOS x86_64, swap GSBASE between the TEB and macOS TSD when entering/leaving PE code'
      source: https://gitlab.winehq.org/wine/wine/-/releases/wine-11.0
      status: unverified
  - [F20] (obs, primary-doc, 2026-10-10) CrossOver versions and what they bundle:
- Current: CrossOver 26.3.0 (July 21 2026).
- CrossOver 26.0 (Feb 10 2026) is Wine 11.0 with D3DMetal 3.0 and DXMT v0.72.
- CrossOver 25 is Wine 10.0 with D3DMetal 2.1 and first included DXMT.
- No CrossOver 27 has been released.
      evidence: CrossOver changelog: '26.3.0 CrossOver - July 21, 2026'; 26.0.0 'Wine 11.0 … Update to D3DMetal 3.0. Update to DXMT v0.72'; 25.x 'Wine 10.0 … Inclusion of DXMT … D3DMetal 2.1'
      source: https://www.codeweavers.com/crossover/changelog
      status: unverified
  - [F21] (obs, primary-doc, 2026-10-10) CodeWeavers publishes the LGPL source for CrossOver 26.3.0. Our engine is built from the older 25.1 source (Wine 10.0 base, D3DMetal 2.1-era glue). The source page lists no FEX source.
      evidence: codeweavers.com/crossover/source links media.codeweavers.com/pub/crossover/source/crossover-sources-26.3.0.tar.gz; its project table has Wine, vkd3d, DXVK, MoltenVK etc. and no FEX. Local engine: scratch/winecx at tag winecx-25.1.0 (spec/d3dmetal-plan.md)
      source: https://www.codeweavers.com/crossover/source
      status: unverified
  - [F22] (inf, source-code, 2026-10-10) D3DMetal 4.0 expects a host-callback table (the 'Win32Dispatch host half'). Dormison implements it; our CW 25.1 tree has nothing like it, and Dormison says CrossOver 26.3 lacks it too.
- [inf] Our engine runs GPTK 4.0b2 on D3DMetal 2.x-era glue. That fits the NULL-call workaround in the bring-up notes (hard-linked .so files, D3DM_WINE_UNIX_CALL=1).
      evidence: kageroumado/dormison dlls/winemac.drv/d3dmetal.c:411-435: 'D3DMetal 4.0's Win32Dispatch host half lives in ntdll … __wine_d3dmetal_set_host_callbacks'. grep for set_host_callbacks/Win32Dispatch in scratch/winecx/dlls/{winemac.drv,ntdll/unix} finds nothing. Dormison README section 'In Dormison, not in CrossOver 26.3': 'the D3DMetal 4.0 callback table'. spec/cxwine-d3dmetal-bringup.md item 6
      source: https://github.com/kageroumado/dormison/blob/main/dlls/winemac.drv/d3dmetal.c
      status: unverified
  - [F23] (obs, source-code, 2026-10-10) Dormison (LGPL) is a free engine on upstream Wine 11.16 + wine-staging 11.16 with:
- D3DMetal host support for GPTK 3.0 and 4.0, plus DXMT, DXVK over MoltenVK and wined3d
- msync+ (a fork of CrossOver's msync)
- an arm64 wineserver
- a per-game frame limiter and a MetalFX/Lanczos present-time upscaler

It is very new: repo created 2026-09-27, release r5 on 2026-10-10, 3 stars.
      evidence: dormison README sections 'What it does', 'Changes from Wine' and 'Compared to CrossOver'; License section 'Wine's: LGPL 2.1 or later'; gh: created_at 2026-09-27, release r5 2026-10-10
      source: https://github.com/kageroumado/dormison
      status: unverified
  - [F24] (obs, source-code, 2026-10-10) Sevoflurane (MIT app, v1.4 on 2026-10-10) runs Windows Steam inside Wine on Dormison or CrossOver. It downloads GPTK through the user's own Apple Account.
- It applies a 'byte-exact fix' to the user's D3DMetal copy for known-bad builds; [inf] that conflicts with GPTK §2D (no modification).
- Its game database has 16 games and no God of War.
      evidence: sevoflurane README:
- l.93-95 and l.131-132: GPTK via Apple Account
- l.694: 'A D3DMetal build known to crash a game gets a byte-exact fix on your copy'
- License: MIT
- kagerou.glass/sevoflurane/games: '16 games, 100 runs'
      source: https://github.com/kageroumado/sevoflurane
      status: unverified
  - [F25] (obs, community, 2026-10-09) dappermint/winecx-gptk is a CI build of a Wine that can run D3DMetal.
- It rebases CrossOver 26.3's diff (221 files over Wine 11.0) onto Wine 11.15→11.19.
- Measured on M5: D3D12 via D3DMetal at FL 12_2, plus msync and DXVK.
- frankea/Whisky#163 found that stock Wine 11 cannot run the D3DMetal payload, because its unwinder skips personality routines in builtin modules.
      evidence: winecx-gptk README: 'crossover 26.3's diff (221 files against its wine 11.0 base) merged onto wine 11.15 … 11.19'. frankea/Whisky#163 (2026-07-31): 'fixme:seh:virtual_unwind calling personality routine in system library not supported yet'
      source: https://github.com/dappermint/winecx-gptk ; https://github.com/frankea/Whisky/issues/163
      status: unverified
  - [F26] (obs, source-code, 2026-08-30) Whisky: the original was archived after a final 2.3.5 release (2025-04-05) and is 'no longer actively maintained'. The active community fork frankea/Whisky (GPL-3.0, v3.7.0 on 2026-08-30) has Wine 11.0, DXMT and DXVK, a GPTK-capable engine, Metal 4 and MetalFX.
      evidence: Whisky-App/Whisky: archived=true, release v2.3.5 2025-04-05, README 'Maintenance Notice'. frankea/Whisky README 'Active community fork … archived on April 9, 2025'; release app-v3.7.0 notes
      source: https://github.com/Whisky-App/Whisky ; https://github.com/frankea/Whisky
      status: unverified
  - [F27] (obs, source-code, 2026-10-05) Sikarugir (renamed from Kegworks, the Wineskin successor) is active.
- Wine 11 engine WS12WineSikarugir11.0_1 and Template 1.0.21, both 2026-10-01.
- The template bundles D3DMetal 4.0b2 and DXMT v0.80-244 (newer than the 0.80 release).
- DXMT is the default renderer and D3DMetal a toggle; the README carries the D3DMetal 4.0 licence.
- What source the Wine engine is built from is not documented.
      evidence: gh: Kegworks-App/Kegworks resolves to Sikarugir-App/Sikarugir. Engines release v1.0 asset WS12WineSikarugir11.0_1.tar.xz (2026-10-01); Template-1.0.21.tar.xz (2026-10-01). README 'DirectX support' block. Xipzer/mac-windows-gaming docs/ENGINES.md: 'Template 1.0.21 … D3DMetal 4.0b2, DXMT v0.80-244'
      source: https://github.com/Sikarugir-App/Sikarugir ; https://github.com/Sikarugir-App/Engines/releases/tag/v1.0
      status: unverified
  - [F28] (obs, community, 2026-10-10) Highball (GPL-3.0 app, beta 0.10.14 on 2026-10-08) defaults to Sikarugir's Wine 10 engine, with an opt-in Wine 11 engine built from CrossOver 26.3 (highball-engine).
- Its God of War entry: DXMT shows 'noise artifacts on Kratos and Atreus' on an M4 Pro (#46).
- D3DMetal with GPTK 4 was rated 5/5 on M5 on both engines (#79, 1 min; #254, 36 min on x64-crossover26.3-r10).
      evidence: highball README; highball-engine README 'Status'; highball-db db/games/god-of-war.json fields provenance, notes and knownIssues
      source: https://github.com/gauthierpiarrette/highball-db/blob/main/db/games/god-of-war.json
      status: unverified
  - [F29] (obs, source-code, 2026-10-10) Other free NotProton forks already exist:
- Xipzer/mac-windows-gaming: Sikarugir Wine 11 + D3DMetal 4.0b2.
- Drustburn/steamplay-mac: built from CrossOver 26.3 sources with Highball patches, Proton's lsteamclient patches in source, msync on by default, and an 'Auto' backend that reads PE imports.

Upstream NotProton (GPL-3.0, 1.1.4 on 2026-10-10) targets CrossOver 26.3 or Preview 20261006, including its FEX variant.
      evidence: Xipzer README 'Stack'. Drustburn/steamplay-mac README 'How it works' table. NotProtonNot/NotProton README paragraph 2; release v1.1.4
      source: https://github.com/Drustburn/steamplay-mac ; https://github.com/Xipzer/mac-windows-gaming ; https://github.com/NotProtonNot/NotProton
      status: unverified
  - [F30] (obs, source-code, 2026-02-05) Mythic has stalled.
- Latest release: v0.6.0, a pre-release from 2025-12-27.
- MythicApp/Engine is deprecated in favour of MythicApp/wine.
- MythicApp/wine's default branch is mythic-crossover-24.0.7-stable, last pushed 2026-02-05.
      evidence: gh release list MythicApp/Mythic. MythicApp/Engine README 'This repository is now deprecated'. MythicApp/wine API: default_branch and pushed_at
      source: https://github.com/MythicApp/Mythic
      status: unverified
  - [F31] (obs, source-code, 2026-09-16) Heroic 2.22.3 (GPL-3.0, 2026-09-16) offers these macOS runners: Gcenx's GPTK (Wine 7.7 base), Gcenx's WineHQ builds, its own wine-crossover mirror (23.7.1-1, Wine 8 era), and any installed CrossOver.
      evidence: src/backend/wine/manager/downloader/constants.ts:13-23 (WINECROSSOVER_URL, WINESTAGINGMACOS_URL, GPTK_URL). src/backend/utils/compatibility_layers.ts:304-393 (getCrossover, getGamePortingToolkitWine). Heroic-Games-Launcher/wine-crossover latest release 23.7.1-1
      source: https://github.com/Heroic-Games-Launcher/HeroicGamesLauncher
      status: unverified
  - [F32] (inf, inference, 2026-10-10) Lutris has no macOS client. It ships nothing for Mac, so it is not a candidate.
      evidence: The README describes a desktop client with no macOS install path, and a GitHub issue search for 'macOS support' returned nothing
      source: https://github.com/lutris/lutris
      status: unverified
  - [F33] (obs, source-code, 2026-10-06) DXMT:
- Licence: LGPL-2.1+, 'Copyright (c) 2023-2026 Feifan He for CodeWeavers'.
- Releases: latest v0.80 (2026-04-23); main is at e94c312 (2026-10-06).
- Main adds a D3D12 module: 27 files, about 9.3k lines, behind meson option enable_d3d12, started 2026-07-06. The maintainer replied 'Don't (at the moment)' to D3D12 testing.
- Main also has an ARM64EC (-marm64x) cross file.
- Intel-Mac support will be removed once macOS 28 ships.
      evidence: dxmt-main/LICENSE:1. gh release v0.80 2026-04-23. src/meson.build:15-16. git log of src/d3d12 (2026-07-06). build-arm64ec.txt. Commit 3b78076 'add -marm64x'. #194 reply from 3Shain 2026-07-15. Wiki Device-System-Runtime-Specifications footnote 1
      source: /private/tmp/claude-501/-Users-parthsingh/54265fde-afed-4e3e-9a2e-3324e9627dd4/scratchpad/dxmt-main ; https://github.com/3Shain/dxmt
      status: unverified
  - [F34] (obs, source-code, 2026-10-10) DXMT already has a frame cap (d3d11.preferredMaxFrameRate) and a MetalFX spatial upscale factor (d3d11.metalSpatialUpscaleFactor) in its config.
      evidence: scratch/dxmt-src (v0.80, 589adb7) src/d3d11/d3d11_swapchain.cpp:142 (metalSpatialUpscaleFactor), :169 (preferredMaxFrameRate)
      source: /Users/parthsingh/Developer/mac-win-gaming/scratch/dxmt-src/src/d3d11/d3d11_swapchain.cpp
      status: unverified
  - [F35] (obs, primary-doc, 2026-10-04) The Vulkan route on macOS:
- MoltenVK is at 1.4.2 (2026-07-24).
- DXVK-macOS stopped at v1.10.3-20230507-repack (2024-07-23), because MoltenVK lacks the Vulkan 1.3 features DXVK 2.x needs.
- Mesa's KosmicKrisp is a conformant Vulkan driver on Metal 4 (macOS 26+). It advertises VK_EXT_custom_border_color only behind MESA_KK_EXPERIMENTAL=custom_border.
- Gcenx and Sikarugir maintain KosmicKrisp builds and DXVK enablement patches.
      evidence: gh releases: MoltenVK v1.4.2; DXVK-macOS. dappermint/winecx-gptk docs/kosmickrisp.md ('moltenvk does not expose the vulkan 1.3 features dxvk 2.x and 3.x require'). docs.mesa3d.org KosmicKrisp page, sections intro and 'Environment variables'. Gcenx/kosmickrisp-dxvk commits 2026-07-06. Sikarugir-App/mesa-kosmickrisp release 20261001
      source: https://docs.mesa3d.org/drivers/kosmickrisp.html
      status: unverified
  - [F36] (obs, local-log, 2026-10-10) Our CW 25.1 engine was built without Vulkan, so DXVK, vkd3d and the Vulkan renderer are unavailable on it. Something in the session also falls back to wined3d over OpenGL.
      evidence: notproton-wine.log: '0124:err:vulkan:vulkan_init_once Wine was built without Vulkan support.', repeated 'init_vulkan Failed to load Wine graphics driver supporting Vulkan', and 'wined3d_check_gl_call GL_INVALID_FRAMEBUFFER_OPERATION'
      source: /Users/parthsingh/Library/Application Support/notproton/launchers/1593500/notproton-wine.log
      status: unverified
  - [F37] (obs, local-log, 2026-10-10) msync is OFF for God of War, although the CW 25.1 engine includes it and reads WINEMSYNC.
- The value is carried over per prefix; the launch script defaults it to 0.
- The God of War D3DMetal test video ran with MSync on, and Drustburn's fork defaults it on.
- [inf] Server-side sync is a plausible contributor to the 230-290% CPU and to frame-time variance.
      evidence: notproton-run.log: 'sync: WINEMSYNC=0 from carried-over' (last 5 runs). compatdata/1593500/notproton-msync contains 0. compat_run.sh:957-964 (`export WINEMSYNC="${WINEMSYNC:-0}"`). scratch/winecx/server/msync.c:432 and dlls/ntdll/unix/msync.c:427 read getenv("WINEMSYNC"). YouTube QlFfx2u0ioc description 'D3DMetal, MSync'
      source: /Users/parthsingh/Library/Application Support/Steam/steamapps/compatdata/1593500/notproton-run.log
      status: VERIFIED
  - [F38] (obs, community, 2026-06-28) Virtual machines are a poor fit for God of War.
- AppleGamingWiki rates God of War in Parallels unplayable: it fails to start or runs at unplayable frame rates.
- VMware Fusion is free (Nov 2024) and has had Metal-accelerated DX11 in Windows 11 on Arm since 13.5 (2023-10-19), but x86 games then run under Windows' Prism emulation.
      evidence: AppleGamingWiki God_of_War wikitext Compatibility/macOS: 'parallels = unplayable' (revision 2026-06-28). VMware Fusion 13.5 release notes and blog; Broadcom KB 315609 (via search)
      source: https://www.applegamingwiki.com/wiki/God_of_War ; https://blogs.vmware.com/teamfusion/?p=3113
      status: unverified
  - [F39] (obs, community, 2026-10-10) GeForce NOW supports the Steam copy of God of War. Its free tier gives 1-hour sessions with ads in the queue. 2026 terms and current availability are not confirmed.
      evidence: Overclock3D and Tabletowo reports of God of War on GeForce NOW (2022). Engadget/TechRadar on the free tier's pre-roll ads and 1-hour sessions
      source: https://overclock3d.net/news/software/god-of-wars-steam-version-has-been-discovered-on-nvidias-geforce-now-database/
      status: unverified
  - [F40] (obs, community, 2026-10-10) The white dots are reported on every Mac stack, CrossOver (paid) included:
- CrossOver 26 Preview + GPTK 3 (D3DMetal) on an M4 Mac mini: snowfall 'rendered as white dots on characters', no fix.
- Heroic + GPTK wine-7.7: 'white dot noise on characters in low light'.
- MacGamingDB: dots on CrossOver 24 DXVK, 25 D3DMetal and 26 DXMT.

AppleGamingWiki still rates CrossOver 'perfect' (CX 21.1 on M1; CX 24.0.4 on M3 Pro at 60-80 fps).
      evidence: YouTube QlFfx2u0ioc description (2025-09-08). AppleGamingWiki God_of_War, 'wine notes' and 'crossover notes'. spec/gow-dxmt-render-bugs.md (Hypotheses section, MacGamingDB quotes)
      source: https://www.youtube.com/watch?v=QlFfx2u0ioc ; https://www.applegamingwiki.com/wiki/God_of_War ; /Users/parthsingh/Developer/mac-win-gaming/spec/gow-dxmt-render-bugs.md
      status: VERIFIED
  - [F41] (obs, community, 2026-06-08) Game Porting Toolkit 4 was announced at WWDC26 and is still beta. The user's copy is 4.0 beta 2, and no final release was found. One beta report shows large DX12/Metal 4 gains (GTA V about 106→176 fps on an M4 Pro); none of that applies to DX11 titles.
      evidence: AppleInsider 2026-06-08 'game porting toolkit 4 ushers in support for agentic coding'; iThinkDiff GPTK 4 + macOS 27 article; local Read Me title 'Evaluation environment for Windows games 4.0 beta 2'
      source: https://appleinsider.com/articles/26/06/08/game-porting-toolkit-4-ushers-in-support-for-agentic-coding
      status: unverified
  - [F42] (obs, local-log, 2026-10-10) Apple's gpucapture tool is present on this Mac (macOS 27.0.1, SIP enabled). It can capture a GPU trace of the running game under either backend to locate the shader pass that writes the dots.
- [inf] Our Wine is ad-hoc signed without hardened runtime, so it may be capturable without disabling SIP.
      evidence: `which gpucapture` → /usr/bin/gpucapture; `gpucapture --help` lists start/stop/list; `csrutil status`: enabled. GPTK Read Me l.60-66
      source: /usr/bin/gpucapture
      status: unverified
  - [F43] (inf, source-code, 2026-10-10) NotProton's overlay shim, present under both of our backends, interposes setRenderPipelineState on every render encoder. It only swaps the Steam overlay's own pipelines, so it is an unlikely sparkle cause.
      evidence: src/engine/overlay-shim/overlay_shim.m:474-505 (hook_set_pipeline_state substitutes only pipelines[] states) and :608 (interpose setRenderPipelineState). Wine log line 'pipeline 2 BGRA8Unorm bound to RGB10A2Unorm attachment, substituted'
      source: /Users/parthsingh/Developer/mac-win-gaming/src/engine/overlay-shim/overlay_shim.m
      status: unverified
Actions:
  - [A1] Turn msync on for God of War on the cxwine-25.1 engine. Fully stop the prefix first, then either:
- set WINEMSYNC=1 in profiles/1593500.env, or
- write 1 to compatdata/1593500/notproton-msync.

Compare CPU% (Activity Monitor) and the frame-time graph against the msync-off baseline in the same scene.
      effect: Fewer wineserver round-trips: lower CPU than the current 230-290%, less heat and fewer frame-time spikes. CrossOver's own God of War D3DMetal test ran with MSync on. | cost: 10 minutes | risk: Low. Older CrossOver had msync bugs (Steam downloads, fixed in 25.1). Revert by writing 0. | evidence: F37, F20, F29
  - [A2] Cap the frame rate:
- D3DMetal: D3DM_MAX_FPS=60 (or 45/40 on battery).
- DXMT: add d3d11.preferredMaxFrameRate=60 to DXMT_CONFIG.

Make it a per-game profile key.
      effect: More even frame pacing, lower sustained power and temperature, and less thermal throttling, which a community benchmark found can swing performance by up to 73%. | cost: 5 minutes | risk: None; reversible. | evidence: F15, F34, F12
  - [A3] Make DXMT the default DX11 backend of the free engine and treat the sparkle as a DXMT bug we fix ourselves. Steps, in order:
1. Try a post-0.80 build: main CI e94c312, or the v0.80-244 build inside Sikarugir Template 1.0.21.
2. Find the offending shader with gpucapture (A5).
3. Patch airconv (fast-math or f32tof16 hypotheses) in a fork.

Keep D3DMetal as an option.
      effect: DXMT is the only translator we may legally modify. The user reports it runs faster, it survives the ARM64/FEX transition, and a fix could go upstream. | cost: Hours for the new build; days for a shader fix | risk: Medium: a main-branch DXMT can regress other games, so pin it per game. | evidence: F14, F33, F40, F27, F13
  - [A4] Rebuild the free engine from CodeWeavers' LGPL CrossOver 26.3.0 sources instead of 25.1, using the known configure fix ac_cv_cpp_def___aarch64__=no. Alternatively use dappermint's CX26.3-on-Wine-11.19 tree. Also:
- Port Dormison's LGPL D3DMetal 4.0 host-callback table (winemac d3dmetal.c:411-435 plus the ntdll half).
- Build with MoltenVK so the Vulkan path exists.
- Then re-pin the hashes and the ntdll detour.
      effect: Brings the Wine base from 10.0 to 11.x and the D3DMetal glue up to match GPTK 4.0. This may remove the hard-link/D3DM_WINE_UNIX_CALL workarounds, and it is the base Highball's 5/5 God of War D3DMetal report used. | cost: 1-2 days (the build recipe already exists for 25.1) | risk: Medium: the detour, bridge ABI and runner pins must be redone, and Dormison's glue is two weeks old. | evidence: F21, F22, F23, F25, F28, F36
  - [A5] Capture a GPU trace with gpucapture in a low-light scene with dots: `gpucapture list`, then `gpucapture start --pid <GoW.exe>` (set MTL_CAPTURE_ENABLED=1). Use Xcode pixel history on one dot, under DXMT and under D3DMetal. Try first without changing SIP.
      effect: Finds the render or compute pass and shader that writes the dot, turning blind knob toggling into a targeted fix (A3) or a precise Apple Feedback report for D3DMetal. | cost: 1-2 hours | risk: Low. If SIP must be disabled, re-enable it afterwards; do not keep it off. | evidence: F42, F15, F40
  - [A6] Switch the game off its AMD code path and off FSR:
- DXMT: DXMT_ENABLE_NVEXT=1, remove dxgi.customVendorId, plus DXMT's nvapi64/nvngx.
- D3DMetal: D3DM_ENABLE_METALFX=1 with nvngx-on-metalfx and nvapi64 overrides =n,b.
- In game: DLSS instead of FSR.
      effect: Possible removal of the dots or of the inconsistent lighting, which the Highball reporter tied to FSR. Testers found DLSS→MetalFX looked and ran better than FSR in God of War. | cost: 30 minutes | risk: Low. The NVIDIA path may expose other NvAPI gaps. | evidence: F15, F28, F40
  - [A7] Run once with ROSETTA_ADVERTISE_AVX=0 (Apple's default). compat_run.sh:46 currently forces it to 1.
      effect: Rules out the CPU-side AVX code path (for example particle or skinning math) as the source of the dots, at almost no cost. | cost: 10 minutes | risk: Low. If the game needs AVX it fails to start; revert. | evidence: F15
  - [A8] Prototype the 2027 ARM64 engine:
- Base: highball-engine's arm64 recipe (Wine 11.18+, ARM64EC, Hangover's FEX DLLs, Darwin FEX helper).
- Add our winemac DXMT export (dxmt_export.c) and an ARM64EC DXMT build.
- Test whether a free Apple developer account can get com.apple.developer.cross-architecture-support-unmanaged.
- Track the CrossOver 27 source drop and the upstream MRs !11058 and !11638.
      effect: A free path that survives macOS 28. Our winemac DXMT export is the piece highball-engine's arm64 line lacks (it has no renderer yet). | cost: Several days | risk: High: the entitlement may be unobtainable (one report says blocked), FEX on macOS is immature, and D3DMetal stays x86_64-only. | evidence: F10, F5, F7, F13, F18, F8, F4
  - [A9] Change the project's D3DMetal policy:
- Allow non-commercial auto-fetch or user import with Apple's notices intact (GPTK §2A(iii)/§2C).
- Never patch or byte-fix the binary (§2D), unlike Sevoflurane.
- Correct engine.md/d3dmetal-plan.md, which say redistribution is forbidden.
      effect: Removes a false constraint on bundling and keeps the project inside Apple's licence. | cost: 1 hour | risk: Low. The 'evaluating video games' purpose clause stays a grey area. | evidence: F14, F24, F27
  - [A10] Stop evaluating dead-end options for God of War:
- original Whisky, Mythic, Lutris (no macOS)
- Gcenx's WineHQ builds (no DXMT or D3DMetal glue)
- Parallels/VMware
- DXVK-macOS 1.10.3

Compare only against Highball, Sikarugir, Dormison/Sevoflurane, frankea/Whisky and the CrossOver Preview.
      effect: Stops the repeated test-and-tweak cycle on options that cannot work. | cost: none | risk: none | evidence: F26, F30, F32, F17, F38, F35
Unknowns:
  - Whether Apple's post-macOS-28 Rosetta 'gaming subset' will run x86_64 Wine and translated Windows games (Apple names only 'titles that rely on Intel-based frameworks').
  - Whether com.apple.developer.cross-architecture-support-unmanaged can actually be obtained on a free Apple developer account. Apple has published no entitlement documentation, and one developer reports it was blocked.
  - Whether and when Apple ships an arm64 D3DMetal. CodeWeavers targets D3D12 on ARM64 for CrossOver 27 (early 2027); its approach, and whether CrossOver 27's sources (DXMT driver table, D3DMetal ARM64 glue) will be published, are unknown.
  - Whether CodeWeavers' custom macOS FEX source is published. FEX is MIT, so they are not obliged to publish it.
  - The sparkle root cause, and whether it reproduces on M5-class GPUs: the M5 D3DMetal reports rate the game 5/5 without mentioning dots, while the dot reports come from M3/M4.
  - How much msync alone lowers God of War's 230-290% CPU on the CW 25.1 engine. Not measured.
  - Whether running GPTK 4.0b2 on our 2.x-era CW 25.1 glue (no 4.0 host-callback table) costs performance or correctness beyond the NULL-call fixed by hard-linking.
  - What source and patch set Sikarugir's WS12WineSikarugir11.0 engine is built from.
  - Whether GPTK §2A(i) 'evaluating video games' covers end users simply playing games.
  - GeForce NOW free-tier terms in 2026, and whether God of War is still on the service.
  - Whether DXMT's Discord (#reports) holds a God of War sparkle report or fix. It is not publicly searchable.
Skeptic says missing:
  - PERFORMANCE COUNTER-EVIDENCE [obs]: UTM's Triton post (https://blog.getutm.app/2026/introducing-triton-directx-11-driver-for-qemu/, 2026-07-24) found D3DMetal under Rosetta 'still outperforms DXMT running on native ARM64' in FireStrike: 'a significant improvement in performance over DXMT'. That cuts against making DXMT the default DX11 path for speed. The user feels the opposite (DXMT faster), but that run had msync off and no frame cap, so the comparison needs redoing with msync on and an FPS cap.
  - A WAY TO 'FIX' D3DMETAL WITHOUT MODIFYING IT [obs]: utmapp/d3dmetal-native (MIT, created 2026-07-04, pushed 2026-10-09) wraps D3DMetal.framework at the API boundary 'using swizzling and vtable patching to intercept API calls and change the output'. It never patches the binary. The plan skipped this pattern: an open shim between Wine and D3DMetal that could override states, clamp outputs, add a frame limiter or pacing. Whether runtime vtable interception counts as 'modify' under §2D is a grey area [unk].
  - CROSSOVER LICENCE HEARSAY [community]: UTM says it was 'told that they [CrossOver] have a special agreement with Apple' to bundle D3DMetal. If so, CrossOver's D3DMetal distribution is no precedent for a free fork.
  - GAME-SPECIFIC FACT FOR SPARKLES/PACING [obs]: DXVK's app profile for God of War (doitsujin/dxvk src/util/config/config.cpp:306-311) is commented 'relies on NVAPI/AMDAGS for barrier stuff, needs nvapi for DLSS'. It sets d3d11.relaxedBarriers=True, dxgi.hideNvidiaGpu=False, dxgi.maxFrameLatency=1. DXMT has no GoW profile (grep). Our adapter reports AMD 0x1002, which may put the game on its AGS (AMD extensions library) UAV-overlap path. The game folder has no amd_ags_x64.dll [obs], so the path may be linked in or simply absent [unk]. Untested ideas: max frame latency 1 for consistency, and a vendor/nvapi A/B.
  - NO ROOT-CAUSE WORK ON THE SPARKLES: Proton#5511 (Linux, real AMD/NVIDIA GPUs, 27 comments) reports no dots, yet every Mac backend shows them (DXVK+MoltenVK, D3DMetal, DXMT). [inf] That points to something common to Apple GPUs/Metal or to the game's path on them: uninitialized threadgroup or resource memory (DXVK turns on shaderZeroInitializeWorkgroupMemory, dxvk_device_info.cpp; I found no zero-init in DXMT airconv), precision/denormal handling, or a vendor-extension path. The Truwa run used DLSS through D3DMetal, which probably means an NVIDIA-reporting adapter [inf], and still had dots, so the AMD vendor ID alone is an unlikely cause. The landscape angle stopped at 'everyone has it' and proposed no capture-based test, such as Xcode pixel history on a dot or a DXMT build that zero-inits TGSM.
  - UPSCALER LEAD [community]: on MacGamingDB (CX 25.0 D3DMetal, base M3) a user says 'turning of fsr helps it but not too much'. Our FSR/TAA/DLSS→MetalFX state was never A/B-tested against the dots.
  - SAME-CHIP BENCHMARK [community]: MacGamingDB has CX 25.0.1 + D3DMetal on an M3 Pro (14-core GPU) at 60 fps, High, 1920x1200, rated 'very good'. That is a concrete target for judging our D3DMetal run (230-290% CPU, hot) and was not used.
  - HOW CROSSOVER WORKS (not covered) [obs]: the CX 26 support article (support.codeweavers.com/en_US/miscellanous/advanced-settings-in-crossover-mac-26, modified 2026-02-10) has three relevant points. 'Auto' graphics picks the backend per game from a proprietary database. DLSS-via-MetalFX is enabled for both D3DMetal and DXMT. MSync is a per-bottle toggle. So DXMT also has a MetalFX upscaler path to try, and some of CrossOver's 'magic' is per-game config, not code.
  - VERSION CURRENCY [unk]: nobody checked whether Apple shipped anything after GPTK 4.0 beta 2, such as a 4.0 final with macOS 27 or an arm64 slice. My searches found nothing newer, and that is unverified. The CX Intel preview carries Wine 11.13 changes (CW blog 2026-07-31), newer than the CX 26.3 / Wine 11.0 source the plan would rebuild from. Whether preview source is published was not checked.

## performance
Summary: PERFORMANCE / HEAT / CONSISTENCY for God of War on CodeWeavers Wine 25.1 + GPTK4 D3DMetal (M3 Pro 16-inch, 18-core GPU, 6P+6E cores). All dates are 2026-10-10 unless stated.

Where the CPU time goes (measured or source-verified):
- Every layer runs as Rosetta-translated x86_64: the game's PE code, D3DMetal.framework, libd3dshared, ntdll.so, wineserver and DXMT's winemetal.so (lipo).
- Sync is server-side in every run so far (WINEMSYNC=0). Each Windows wait/set is a round trip to a separate translated wineserver.
- Our CW 25.1 build already contains msync and esync. Both are switched off by an env variable.
- The msync author measured CPU-bound FFXIV at 93 FPS with server sync versus 219 FPS with msync+ulock on an M2 Max.
- The 230-290% CPU (one prior observation of ~285%) is about 2.3-2.9 cores. That fits the ~2.2x translation CPU tax Blendlogic measured, so it may be normal rather than a bug [inf].
- Heat is probably GPU-led [inf]. The game renders at 3008x1692 at 100% scale on the external 6016x3384 / 144 Hz LG monitor. That is 2.4x the pixels of the public M3 Pro reference (1800x1169 Original, 60-80 fps).

Why "DXMT felt faster" is not a clean comparison:
- The DXMT runs used a different Wine (WineHQ 11.15). That Wine maps Windows thread priorities to Mach QoS; CW 25.1 has no such mapping.
- The DXMT runs had DXMT's Metal-paced 60 fps cap from default.env. The D3DMetal runs have no D3DM_MAX_FPS, only the game's own FPSLimit=60 with Vsync on.
- 60 is not a factor of 144 Hz. DXMT's own docs say the cap should divide the refresh rate, so the DXMT runs were probably paced at 48 fps and D3DMetal at an uneven 2/3-vblank cadence [inf].
- No FPS, CPU or power numbers were recorded for either layer. Profile values never reach the run log (apply_profile runs before the log is opened).

Build flags are not a lever: -g -O2, no LTO, standard release flags.

Community DXMT-vs-D3DMetal data is mixed and game-specific:
- Subnautica ran about 2x faster on DXMT.
- NFS Heat had the same FPS but less stutter on DXMT.
- For God of War, D3DMetal with DLSS beat DXMT 0.60 (Truwa, 2025-09).

Levers ranked by expected effect:
1. Pixel load: render scale, FSR2, or DLSS converted to MetalFX via D3DM_ENABLE_METALFX. The MetalFX path is not set up yet; nvngx-on-metalfx has not been renamed. Strongest for heat and FPS; magnitude estimated from a public reference, not measured here.
2. WINEMSYNC=1. Strongest CPU lever; measured elsewhere, assumed for God of War.
3. Display/cap alignment: use 120 Hz or the built-in ProMotion display, cap at a refresh divisor, and choose one cap mechanism. Frame-time consistency; assumed.
4. A clean same-Wine DXMT vs D3DMetal A/B. The CW 25.1 macdrv_functions table is ABI-compatible with DXMT's expectations in source.
5. Small knobs: ROSETTA_ADVERTISE_AVX, D3DM_MTL4, Steam overlay, WINENCPU (needs a forwarding fix), and porting upstream thread-priority mapping. All assumed.

Game Mode probably never engages: God of War is borderless-only, and Wine's borderless "fullscreen" is not macOS native full-screen [inf]. The Metal HUD shows this directly.

Long term: Rosetta becomes games-only after macOS 27. CrossOver's ARM64/FEX preview ships DXMT, not D3DMetal, and DXMT builds arm64ec, so DXMT has a post-Rosetta path that D3DMetal currently lacks.

Before any change: run the measurement protocol in action A1 (MTL_HUD logs, powermetrics, ps -M / sample / xctrace, cold start, three runs per variant).
Findings:
  - [F1] (obs, local-log, 2026-10-10) Every God of War run so far used Wine server-side synchronisation: WINEMSYNC=0 (carried over), and WINEESYNC is unset.
      evidence: notproton-run.log L39, L219, L303, L371, L462: 'sync: WINEMSYNC=0 from carried-over'. profiles/1593500.env has no WINEMSYNC/WINEESYNC. compat_run.sh:958-972 reads the notproton-msync file, defaults to 0 and writes it back.
      source: /Users/parthsingh/Library/Application Support/Steam/steamapps/compatdata/1593500/notproton-run.log
      status: VERIFIED
  - [F2] (obs, source-code, 2026-10-10) Our CodeWeavers Wine 25.1 build already contains msync (Mach semaphores + ulock) and esync. Both are off unless WINEMSYNC=1 or WINEESYNC=1 is set. esync is disabled whenever msync is on.
      evidence: scratch/winecx/server/msync.c:425-435 and dlls/ntdll/unix/msync.c:427 (getenv WINEMSYNC); dlls/ntdll/unix/esync.c:61 and server/esync.c:53 (WINEESYNC && !do_msync); msync.c:86-102 uses __ulock_wait2. nm on the runner's bin/wineserver shows _console_server_get_msync_idx/_create_esync; nm on ntdll.so shows ___msync_wait_objects.
      source: /Users/parthsingh/Developer/mac-win-gaming/scratch/winecx/server/msync.c
      status: unverified
  - [F3] (obs, primary-doc, 2026-10-10) The msync author's benchmark (M2 Max, CX23-based Wine) shows a large gain for CPU-bound games. FFXIV indoors: 93 FPS server-side sync, 145 esync, 170 msync, 219 msync with ulock. A contended wait test took >170 s server-side versus 3.79 s with msync+ulock.
      evidence: README, section 'Benchmarks', table 'FFXIV indoors, CPU bound | 219 FPS | 170 FPS | 145 FPS | 93 FPS'.
      source: https://github.com/marzent/wine-msync#benchmarks
      status: VERIFIED
  - [F4] (obs, source-code, 2026-10-10) D3DMetal's own sync calls go through the same msync/esync dispatch as the game's. The libd3dshared ABI-wrapped NtCreateEvent/NtSetEvent/NtResetEvent/NtReleaseSemaphore etc. call the sysv_ functions, which check do_msync()/do_esync() first. So WINEMSYNC=1 also covers the translation layer's waits.
      evidence: scratch/winecx/dlls/ntdll/unix/sync.c:320-699 (if (do_msync()) ... if (do_esync()) in each primitive); GPT_ABI_WRAPPER at sync.c:350, 460, 509, 577, 615, 636, 673; unix_private.h:588-620 (CX Hack 23015).
      source: /Users/parthsingh/Developer/mac-win-gaming/scratch/winecx/dlls/ntdll/unix/sync.c
      status: unverified
  - [F5] (obs, primary-doc, 2026-02-10) CodeWeavers' own documentation: MSync is the only sync toggle in CrossOver 26 ('Some applications run with better performance with MSync enabled and some applications show no difference'). The CrossOver 23.7-24 page adds that some applications are broken by MSync.
      evidence: 'Advanced Settings in CrossOver Mac 26', MSync paragraph, last modified 2026-02-10. 'Advanced Settings in CrossOver Mac 23.7-24', MSync paragraph.
      source: https://support.codeweavers.com/en_US/advanced-settings-in-crossover-mac-26
      status: unverified
  - [F6] (obs, community, 2025-09-08) Public God of War-on-Mac configurations run D3DMetal with MSync or ESync, not default sync. Truwa (M4 mini, CrossOver 26 Preview, GPTK3, D3DMetal, MSync, 1080p Original, DLSS Balanced): usually above 45 fps, with stutter in cutscenes. MacPlanet (M3 Air, CrossOver 25.0.1): D3DMetal + ESync. macgameguide: D3DMetal + ESync.
      evidence: YouTube QlFfx2u0ioc description (posted 2025-09-08); YouTube K6mR3lllvPM description (2025-04-25); macgameguide.com/game/god-of-war Step 1 (cached 2026-10-10).
      source: https://www.youtube.com/watch?v=QlFfx2u0ioc
      status: unverified
  - [F7] (obs, local-log, 2026-10-10) Every CPU-side layer runs as x86_64 code translated by Rosetta: D3DMetal.framework, libd3dshared.dylib, Wine's ntdll.so, wine loader and wineserver (in both the CW 25.1 and WineHQ 11.15 runners), and DXMT's winemetal.so. Rosetta translates Wine-mapped PE pages at runtime; CodeWeavers has to toggle the execute bit to force re-translation after cross-process writes.
      evidence: lipo -archs = x86_64 for runners/crossover-cxwine-25.1/CrossOver/lib64/apple_gptk/external/{libd3dshared.dylib, D3DMetal.framework/Versions/A/D3DMetal}, lib/wine/x86_64-unix/{ntdll.so,wine}, bin/wineserver, and runners/crossover-winehq-11.15/.../winemetal.so. scratch/winecx/dlls/ntdll/unix/virtual.c:6283-6292 (CW HACK 18947).
      source: /Users/parthsingh/Library/Application Support/notproton/runners/crossover-cxwine-25.1/CrossOver
      status: unverified
  - [F8] (obs, community, 2026-08-01) Measured translation cost: Cyberpunk 2077 ran at 19.6 fps through CrossOver/Rosetta versus 20.6 native, but used 2.2x the CPU (36.3% vs 16.6%) and 16% more power (18.4 W vs 15.8 W). The CrossOver ARM64/FEX preview (DXMT only, no D3DMetal) matched or beat the Rosetta path: FFXIV 12624 vs 11966; Dota 2 59.1 vs 30.4, confounded by start temperature.
      evidence: Blendlogic 'CrossOver ARM64 and FEX Tested', sections 'Cyberpunk 2077: What Translation Actually Costs', 'Dota 2: Three Ways', 'What Still Doesn't Work' (August 2026, M5 Air, macOS 27.0).
      source: https://blendlogic.com/posts/crossover-arm64-fex-mac-gaming.html
      status: unverified
  - [F9] (obs, community, 2026-08-01) Start temperature can outweigh any software change. The same FFXIV benchmark scored 12624 from a cold start (54.8 °C) and 7297 from a hot one (67.4 °C), and power fell from about 34 W to 19 W. That machine is a fanless M5 Air; the size of this effect on a fan-cooled 16-inch M3 Pro is not measured.
      evidence: Blendlogic, section 'What I Got Wrong About Throttling' (August 2026).
      source: https://blendlogic.com/posts/crossover-arm64-fex-mac-gaming.html
      status: unverified
  - [F10] (obs, local-log, 2026-10-10) Current render load. The game runs borderless on Monitor=1, the external LG ULTRAGEAR+ (6016x3384 panel, 'looks like' 3008x1692 at 144 Hz), at 3008x1692 with RenderScale=100, FSR/DLSS off, preset Original, Vsync On, FPSLimit=60, HDR Off. RetinaMode=0, so the game renders at 3008x1692 (5.09 Mpx) and macOS scales it 2x to the 6016x3384 panel.
      evidence: steamapps/common/GodOfWar/settings.ini (Monitor=1, DisplayMode=Borderless, WindowLeft=-3008, WindowWidth=3008, WindowHeight=1692, RenderScale=100, FSRQuality=Off, DLSSQuality=Off, Vsync=On, FPSLimit=60, HDR=Off). system_profiler SPDisplaysDataType. notproton-run.log 'video: RetinaMode=0'.
      source: /Users/parthsingh/Library/Application Support/Steam/steamapps/common/GodOfWar/settings.ini
      status: VERIFIED
  - [F11] (obs, community, 2024-09-06) Public M3 Pro reference: CrossOver 24.0.4, 1800x1169 (2.10 Mpx), Original preset, 60-80 FPS with an average of about 70-75; 80 FPS by upscaling from the lowest resolution. The current 3008x1692 is 2.42x as many pixels, so if the game is GPU-bound the current setup cannot hold 60 [inf].
      evidence: AppleGamingWiki 'God of War', reference 2 (User:clloak, 2024-09-06): 'Resolution: 1800x1169 ... Framerate: 60-80FPS ... overall framerate hovers around 70-75'.
      source: https://www.applegamingwiki.com/wiki/God_of_War
      status: unverified
  - [F12] (obs, community, 2026-02-21) God of War PC offers DLSS 2.3 and FSR 2.0 temporal upscaling and an FPS limiter (30-120 or off). It always runs borderless windowed. Its minimum CPU is an i5-2500K, which has no AVX2.
      evidence: PCGamingWiki wikitext: 'upscaling tech = DLSS 2.3, FSR 2.0'; '120 fps notes = FPS-limiter ranges from 30-120, or off'; vsync refcheck 2026-02-21 'the game runs in borderless windowed mode'; minCPU = Intel Core i5-2500K.
      source: https://www.pcgamingwiki.com/wiki/God_of_War
      status: unverified
  - [F13] (inf, source-code, 2026-10-10) The frame-cap mechanism differed between engines. DXMT runs got d3d11.preferredMaxFrameRate=60, which DXMT implements as presentDrawable:afterMinimumDuration (Metal/CoreAnimation pacing). DXMT documents that the value should divide the refresh rate (40 on a 60 Hz display gives 30). The D3DMetal profile has no D3DM_MAX_FPS and relies on the game's CPU-side FPSLimit=60 plus Vsync. On the 144 Hz LG, 60 is not a factor, so DXMT was probably held to about 48 fps and D3DMetal frames probably alternate between 2 and 3 vblanks [inf].
      evidence: profiles/default.env: 'DXMT_CONFIG=dxgi.forceSDR=1;d3d11.preferredMaxFrameRate=60'. dxmt-src/dxmt.conf:25-36. dxmt-src/src/d3d11/d3d11_swapchain.cpp:762-766. dxmt-src/src/winemetal/unix/winemetal_unix.c:1233-1238. profiles/1593500.env (no D3DM_MAX_FPS). settings.ini Vsync=On, FPSLimit=60. system_profiler: LG at 144.00 Hz.
      source: /Users/parthsingh/Developer/mac-win-gaming/scratch/dxmt-src/dxmt.conf
      status: VERIFIED
  - [F14] (obs, primary-doc, 2026-10-10) Apple's GPTK4 Read Me documents these performance knobs: D3DM_MAX_FPS (caps the frame rate; the mechanism is not documented), D3DM_ENABLE_METALFX (DLSS to MetalFX, macOS 26+), D3DM_MTL4 (the Metal 4 backend for the DirectX 12 layer, on by default on macOS 27) and ROSETTA_ADVERTISE_AVX (changes only the CPUID advertisement). The shader cache is at $(getconf DARWIN_USER_CACHE_DIR)/d3dm/<GAME>/shaders.cache.
      evidence: scratchpad/gptk4-readme.txt lines 44-52 (environment variables) and 91-96 (shader cache).
      source: /private/tmp/claude-501/-Users-parthsingh/54265fde-afed-4e3e-9a2e-3324e9627dd4/scratchpad/gptk4-readme.txt
      status: unverified
  - [F15] (inf, source-code, 2026-10-10) macOS Game Mode is probably never active for God of War [inf]. Apple turns Game Mode on only for macOS full-screen mode. Wine's 'fullscreen' is a borderless window covering the screen and explicitly excludes NSWindowStyleMaskFullScreen; native full screen is offered only to resizable windows. God of War is borderless-only. The launcher bundle does declare LSApplicationCategoryType=public.app-category.games.
      evidence: support.apple.com/en-us/105118 (published 2026-09-14): requires 'a game that supports macOS full-screen mode'. scratch/winecx/dlls/winemac.drv/cocoa_window.m:1926 (nowFullscreen = !(styleMask & NSWindowStyleMaskFullScreen) && screen_covered_by_rect) and :1167-1173 (FullScreenPrimary only if resizable). compat_run.sh:1353. launcher Info.plist.
      source: /Users/parthsingh/Developer/mac-win-gaming/scratch/winecx/dlls/winemac.drv/cocoa_window.m
      status: unverified
  - [F16] (obs, source-code, 2026-10-10) WineHQ 11.15 (the old DXMT engine) maps Windows thread priorities to Mach latency/throughput QoS, precedence and realtime policies. CW 25.1 (based on Wine 10.0) has none of this; the only thread_policy_set calls are in msync's own pump thread. In CW 25.1, low-priority game threads therefore keep default QoS, which plausibly means more P-core time and heat [inf].
      evidence: src/engine/scratch/wine/server/thread.c:243-330 (apply_thread_priority, THREAD_*_QOS_POLICY). Upstream commits 2186b8f841 'server: Implement apply_thread_priority on macOS for application priorities' and 04e42153a1 (realtime), both committed 2025-02-19; gh compare wine-10.0...2186b8f841 = ahead by 557. grep of scratch/winecx: THREAD_PRECEDENCE_POLICY only in server/msync.c.
      source: https://github.com/wine-mirror/wine/commit/2186b8f841
      status: unverified
  - [F17] (inf, inference, 2026-10-10) 'DXMT felt faster' compares more than the D3D layer. The DXMT runs differed in the Wine build (WineHQ 11.15 vs CW 25.1), in thread-priority mapping (F16) and in the frame-cap mechanism (F13). Sync was server-side in both. No FPS, CPU or power numbers were recorded for either. The only CPU number on file is about 285% for D3DMetal, from a single observation.
      evidence: profiles/1593500.env header comment (previous WineHQ 11.15 prefix in engine-backup-winehq-11.15). backups/1593500.env.dxmt-baseline. spec/cxwine-d3dmetal-bringup.md:3 '~285% CPU, 2 GB'. spec/engine.md:130 (WINEMSYNC has no effect on WineHQ 11.15). F13, F16.
      source: /Users/parthsingh/Developer/mac-win-gaming/spec/cxwine-d3dmetal-bringup.md
      status: REFUTED: The conclusion holds, but one cited source says the opposite of what F17 attributes to it. spec/engine.md:130 is under 'Unverifiable (open)'. It reads 'Whether WINEMSYNC has any effect on WineHQ 11.15. compat_run.sh only forwards it.' That is an open question, not a finding of 'no effect'. Independent evidence supports server-side sync for the DXMT runs. strings on the WineHQ 11.15 runner's own bin/wineserver and lib/wine/x86_64-unix/ntdll.so (Gcenx build) show no WINEMSYNC, WINEESYNC, msync or esync strings, only upstream inproc_sync symbols. Those rely on Linux ntsync, so they fall back to the server on macOS [inf]. The CW 25.1 binaries do contain WINEMSYNC and WINEESYNC. No FPS, CPU or power numbers exist in spec/*.md apart from the one '~285% CPU' figure. That figure is weaker than presented. cxwine-d3dmetal-bringup.md:3 says 'Visual check pending (screen was locked)', so it was taken with the screen locked. The bring-up profile (backups/1593500.env.cxwine-d3dmetal) also had WINEDEBUG=+loaddll,+seh,err+all, while the current default is err+all,fixme-all (compat_run.sh:1186). The thread-priority difference is real. The WineHQ 11.15 wineserver imports _thread_policy_set (nm -u). CW 25.1 has no Windows-priority-to-QoS mapping. It does create the wine main thread at QOS_CLASS_USER_INTERACTIVE (loader.c:2355-2356), and when msync is on it gives the msync server thread tier-0 latency/throughput QoS with precedence 63 (server/msync.c:465-499). | corrected: 'DXMT felt faster' is confounded: the two setups differ in Wine build (Gcenx WineHQ 11.15 vs CW 25.1 = Wine 10.0 base), thread-priority mapping and frame-cap mechanism. Both used server-side sync. For WineHQ 11.15 that rests on strings evidence: no msync/esync code in its wineserver/ntdll. engine.md:130 lists this as open, not as 'no effect'. No FPS, CPU or power data exists for either layer. The only CPU figure (~285%) was taken with the screen locked under a +seh/+loaddll debug profile, so it says nothing about real gameplay load.
  - [F18] (obs, local-log, 2026-10-10) Our CW 25.1 build uses standard release optimisation: -g -O2 for the unix side and ObjC, and -g -O2 for the mingw PE side. There is no LTO and no -O0. configure was run without any debug or optimisation override. -g adds only DWARF info, so rebuilding with different flags is not a meaningful lever [inf].
      evidence: scratch/winecx/config.log:22440 CFLAGS='-g -O2 -DIS_WOW64_BUILD ...', :22529 OBJCFLAGS='-g -O2', :22655/:22685 i386/x86_64_CFLAGS='-g -O2'. Makefile:66, 108, 117. config.log header: './configure --enable-win64 --enable-archs=x86_64,i386 --without-x --without-freetype ... enable_winegstreamer=yes'.
      source: /Users/parthsingh/Developer/mac-win-gaming/scratch/winecx/config.log
      status: unverified
  - [F19] (obs, source-code, 2026-10-10) Debug logging is at its lean default: WINEDEBUG=err+all,fixme-all, and the current profile no longer carries a verbose WINEDEBUG. Trace overhead is not a current lever.
      evidence: compat_run.sh:1186 'export WINEDEBUG="${WINEDEBUG:-err+all,fixme-all}"'. profiles/1593500.env (no WINEDEBUG). tools/sparkle-ab.sh lean_log().
      source: /Users/parthsingh/Developer/mac-win-gaming/src/engine/dylib/feats/compat_run.sh
      status: unverified
  - [F20] (obs, primary-doc, 2026-10-08) The launch script exports ROSETTA_ADVERTISE_AVX=1 by default. Apple says the variable only changes what CPUID advertises, and that Rosetta translates AVX/AVX2 but not AVX-512. God of War's minimum CPU (i5-2500K) does not need AVX2, so the variable is not needed for launch [inf]. Whether advertised AVX paths are faster or slower under Rosetta is unknown.
      evidence: compat_run.sh:44-46. gptk4-readme.txt:46. developer.apple.com 'About the Rosetta translation environment', section 'Learn what Rosetta can't translate'. F12.
      source: https://developer.apple.com/documentation/apple-silicon/about-the-rosetta-translation-environment
      status: unverified
  - [F21] (obs, source-code, 2026-10-10) CW 25.1 has WINENCPU (CW HACK 24711) to cap the processor count the game sees; the default is 12 here. compat_run.sh forwards only named variables and the WINE_ (with underscore) prefix to the game, so WINENCPU or WINEESYNC set in a profile would not reach Wine. WINEMSYNC is forwarded explicitly.
      evidence: scratch/winecx/dlls/ntdll/unix/system.c:1419-1433 (getenv("WINENCPU")). compat_run.sh:1465 sed regex '(CX_GRAPHICS|D3DM_|DXMT_|DXVK_|MTL_|ROSETTA_|WINE_|SDL_)'; :1477 '--env WINEMSYNC'. sysctl: hw.perflevel0/1.physicalcpu = 6/6.
      source: /Users/parthsingh/Developer/mac-win-gaming/src/engine/dylib/feats/compat_run.sh
      status: unverified
  - [F22] (obs, local-log, 2026-10-10) The D3DMetal shader cache for God of War is warm: about 30 MB (bytecode 11.7 MB, stage 19.9 MB, pipeline 0.26 MB), with version.bin rewritten at 11:17. Earlier analysis found that D3DMetal compiler knobs are part of the cache key, so each knob toggle recompiles shaders and causes first-visit stutter [inf].
      evidence: ls -la $(getconf DARWIN_USER_CACHE_DIR)/d3dm/GoW.exe/shaders.cache/MTLGPUFamilyApple9_0. spec/cxwine-d3dmetal-bringup.md:28 'Compiler knobs are part of the shader-cache key'.
      source: /var/folders/8d/75xwxy796ngc1v5mmd3631_c0000gn/C/d3dm/GoW.exe/shaders.cache
      status: unverified
  - [F23] (obs, primary-doc, 2026-10-10) Apple's Metal Performance HUD environment variables:
- MTL_HUD_ENABLED=1.
- MTL_HUD_LOG_ENABLED=1 logs per-frame present interval and GPU time once a second.
- MTL_HUD_LOG_SHADER_ENABLED=1 logs each shader compile with its time and a cached flag.
- MTL_HUD_ENCODER_TIMING_ENABLED=1 gives per-encoder GPU time.
The HUD also shows whether presentation is direct or composited and whether Game Mode is on. compat_run.sh already forwards MTL_* variables to the game.
      evidence: developer.apple.com/documentation/xcode/monitoring-your-metal-apps-graphics-performance: Overview, 'Enable the HUD and logging with environment variables', 'Utilize the logging capabilities', 'Understand encoder GPU time tracking'. compat_run.sh:1465.
      source: https://developer.apple.com/documentation/xcode/monitoring-your-metal-apps-graphics-performance
      status: unverified
  - [F24] (obs, source-code, 2026-10-10) DXMT shows its own per-frame CPU statistics in the Metal HUD (Commit, Sync, Encode prepare+flush+drawable wait, render/clear pass counts, MetalFX scale) and runs named threads (dxmt-encode-thread, dxmt-finish-thread), so its CPU cost can be attributed per layer. Apple documents no equivalent for D3DMetal.
      evidence: dxmt-src/src/d3d11/d3d11_swapchain.cpp:815-870 (hud.printLine Commit/Sync/Encode/Render). dxmt-src/src/dxmt/dxmt_command_queue.cpp:150, 169 (setThreadName). gptk4-readme.txt has no HUD statistics section.
      source: /Users/parthsingh/Developer/mac-win-gaming/scratch/dxmt-src/src/d3d11/d3d11_swapchain.cpp
      status: unverified
  - [F25] (obs, local-log, 2026-10-10) The DLSS-to-MetalFX path is not set up. Apple's Read Me requires renaming nvngx-on-metalfx.{so,dll} to nvngx, copying nvngx.dll and nvapi64.dll into system32, and setting D3DM_ENABLE_METALFX=1. The runner and the prefix still hold nvngx-on-metalfx.* and the variable is unset. The game ships nvngx_dlss.dll, but its settings show DLSSQuality=Off and the adapter is 'AMD Compatibility Mode'.
      evidence: gptk4-readme.txt:35-38, 48. ls runners/crossover-cxwine-25.1/CrossOver/lib/wine/x86_64-windows → nvapi64.dll, nvngx-on-metalfx.dll. pfx/drive_c/windows/system32 → nvapi64.dll, nvngx-on-metalfx.dll. GodOfWar/nvngx_dlss.dll. notproton-wine.log L66-68.
      source: /Users/parthsingh/Library/Application Support/Steam/steamapps/compatdata/1593500/pfx/drive_c/windows/system32
      status: unverified
  - [F26] (obs, community, 2026-04-07) Community DXMT-vs-D3DMetal results depend on the game:
- Subnautica: DXMT 'almost double' D3DMetal (2025-03-13).
- Sons of the Forest: equal.
- NFS Heat: same FPS, 'noticeably less stutter' on DXMT (2026-04-07).
- Quake on CrossOver 26.3: 'DXMT gives better performance' (2026-08-07).
- God of War: D3DMetal with DLSS 'performs better' than DXMT v0.60+ (Truwa, 2025-09-08).
      evidence: reddit r/macgaming 1jagbaz, 1sevufl, 1vhshee (text via api.pullpush.io). YouTube QlFfx2u0ioc description note 4.
      source: https://www.reddit.com/r/macgaming/comments/1sevufl/nfs_heat_runs_smoother_on_dxmt_than_d3dmetal_on/
      status: unverified
  - [F27] (obs, primary-doc, 2026-10-10) Apple Developer Forums: a user reports that D3DMetal's GPU synchronisation adds large CPU overhead in D3D12 titles (frame times hurt by about 42%) and says DXMT handles it better. Apple's accepted answer: D3D11 and D3D12 sync models differ, so the cases are not comparable; the stack is Rosetta+Wine+D3DMetal combined; attach Instruments/GPU traces. No source shows the same overhead for D3D11.
      evidence: Thread 821733 'D3DMetal Extreme Over Synchronization Issues' (macOS 26.4, CrossOver 26.1 RC, FB22426600) and its Accepted Answer.
      source: https://developer.apple.com/forums/thread/821733
      status: unverified
  - [F28] (inf, community, 2025-06-10) After macOS 27, Rosetta continues only for a subset of older unmaintained games. CodeWeavers' ARM64 CrossOver preview uses FEX with DXMT and no D3DMetal, and DXMT CI already produces arm64ec builds. A post-Rosetta free path therefore exists for DXMT but not, today, for D3DMetal [inf]. The CodeWeavers blog itself was not reachable (Cloudflare 403).
      evidence: mjtsai.com 2025-06-10 quoting Ars Technica: 'Rosetta will continue to work as a general-purpose app translation tool in both macOS 26 and macOS 27 ... only ... older games'. Blendlogic, August 2026, 'What Still Doesn't Work'. spec/gow-dxmt-render-bugs.md:235, :248 (clang-release-arm64ec artifact).
      source: https://mjtsai.com/blog/2025/06/10/ending-macos-intel-support/
      status: unverified
  - [F29] (inf, source-code, 2026-10-10) CW 25.1's winemac.so exports macdrv_functions. Its first 10 slots match DXMT's expected macdrv_functions_t, and its win_data starts with the same four fields (client_cocoa_view is the 4th). DXMT 0.80 could therefore probably run on the CW 25.1 Wine with msync, giving a same-Wine A/B. Runtime and unixlib compatibility are untested.
      evidence: nm -g runners/crossover-cxwine-25.1/.../winemac.so → '_macdrv_functions'. scratch/winecx/dlls/winemac.drv/d3dmetal.c:39-66, 70-76, 376. dxmt-src/src/winemetal/unix/winemetal_unix.c:1555-1590.
      source: /Users/parthsingh/Developer/mac-win-gaming/scratch/winecx/dlls/winemac.drv/d3dmetal.c
      status: unverified
  - [F30] (obs, source-code, 2026-10-10) Per-game profile values are never written to the run log. apply_profile runs at compat_run.sh:65-66 and logs to ${log:-/dev/null}, but log is only set at :126. Past runs' knob states cannot be reconstructed from logs; notproton-run.log has no 'profile:' lines.
      evidence: compat_run.sh:52-66, 126. grep 'profile:' notproton-run.log → none.
      source: /Users/parthsingh/Developer/mac-win-gaming/src/engine/dylib/feats/compat_run.sh
      status: unverified
  - [F31] (inf, source-code, 2026-10-10) The NotProton overlay shim's per-frame cost is small [inf]. Per render encoder it does an os_unfair_lock plus a table scan; per setRenderPipelineState it loops over 4 or fewer overlay pipelines. The Metal 4 present bridge adds a command buffer only when D3DMetal uses signalDrawable, and this session logged no present_composited line.
      evidence: src/engine/overlay-shim/overlay_shim.m:245-290, 447-509, 516-590. notproton-wine.log L41 (ensure_mtl4_queue_hooks) with no 'present_composited' line.
      source: /Users/parthsingh/Developer/mac-win-gaming/src/engine/overlay-shim/overlay_shim.m
      status: unverified
  - [F32] (unk, local-log, 2026-10-10) The D3DMetal session log contains wined3d OpenGL errors from threads 01e8 and 01ec. Which process (GoW.exe or crs-handler.exe) created a wined3d GL context, and what it costs, is unknown.
      evidence: notproton-wine.log L51, L55 'err:d3d:wined3d_check_gl_call GL_INVALID_FRAMEBUFFER_OPERATION ... dlls/wined3d/context_gl.c'; L33 crs-handler.exe load.
      source: /Users/parthsingh/Library/Application Support/notproton/launchers/1593500/notproton-wine.log
      status: unverified
  - [F33] (inf, local-log, 2026-10-10) The Read Me ties D3DM_MTL4 to the DirectX 12 layer, yet the DX11 God of War session created a Metal 4 command queue (D3DM_MTL4=1 in the profile). The knob may therefore affect the DX11 path too, which makes it an A/B candidate.
      evidence: notproton-wine.log L41 'ensure_mtl4_queue_hooks: AGXG15XFamilyCommandQueue_mtlnext'. profiles/1593500.env 'D3DM_MTL4=1'. gptk4-readme.txt:50.
      source: /Users/parthsingh/Library/Application Support/notproton/launchers/1593500/notproton-wine.log
      status: unverified
  - [F34] (obs, local-log, 2026-10-10) Machine and tools:
- M3 Pro with an 18-core GPU and 6P+6E CPU cores; built-in 3456x2234 Liquid Retina XDR display.
- lowpowermode 0; pmset has no powermode key, so High Power Mode is likely unavailable [inf].
- powermetrics has the cpu_power, gpu_power, thermal and tasks samplers.
- xctrace 27.0 has the Game Performance, Metal System Trace and Time Profiler templates.
      evidence: system_profiler SPDisplaysDataType; sysctl hw.perflevel0/1.physicalcpu; pmset -g; powermetrics --help; xcrun xctrace list templates.
      source: /usr/bin/powermetrics
      status: unverified
  - [F35] (inf, inference, 2026-10-10) The DXMT brightness problem that led the user away from DXMT came from the game's HDR10/PQ output going through DXMT's EDR-scaled PQ path. settings.ini now has HDR=Off, so that DXMT blocker is probably gone [inf]. The sparkles occur under both layers.
      evidence: spec/gow-dxmt-render-bugs.md:17-37 (PQ dimming, forceSDR does not cover SetColorSpace1). settings.ini HDR=Off. spec/cxwine-d3dmetal-bringup.md:20 (sparkles remain on D3DMetal).
      source: /Users/parthsingh/Developer/mac-win-gaming/spec/gow-dxmt-render-bugs.md
      status: unverified
Actions:
  - [A1] Measure before changing anything; every later action is judged against this baseline.

Setup:
- Pick one save and one spot: a low-light area plus one snow area.
- AC power, lid open, same display every run.
- Cold start: 10 min idle, then 3 runs of 120 s each, starting the timer 60 s after load.

Add to profiles/1593500.env:
  MTL_HUD_ENABLED=1
  MTL_HUD_LOG_ENABLED=1
  MTL_HUD_LOG_SHADER_ENABLED=1  (stutter runs only)
These are forwarded by compat_run.sh:1465.

Record:
- HUD numbers: avg FPS, p50 and p99 of present interval, GPU time, direct or composited, Game Mode on/off. Source: 'log stream --style compact --predicate "eventMessage CONTAINS \"metal-HUD\""' or notproton-wine.log.
- Power and threads: sudo powermetrics -s cpu_power,gpu_power,thermal,tasks --show-process-gpu --show-process-energy -i 1000 -n 120 -o pm-<label>.txt (CPU W, GPU W, GPU residency, thermal pressure, per-process CPU for GoW wine, wineserver, Steam).
- Every 10 s: ps -M -p $(pgrep -f 'GoW.exe' | head -1); also top -l 12 -s 10 -stats pid,command,cpu,th | grep -Ei 'wine|GoW'.
- sample <GoW pid> 10 -file s-gow-<label>.txt and sample $(pgrep -x wineserver) 10 -file s-ws-<label>.txt. Aggregate by image (D3DMetal, libd3dshared, ntdll.so, AGX driver, libsystem_kernel mach_msg/ulock, and unnamed translated PE code).
- Optional: xcrun xctrace record --template 'Game Performance' --attach <pid> --time-limit 20s.
- Also run lsof -p <GoW pid> | grep -i wined3d.

Acceptance rule: keep a change only if the median of 3 runs beats the baseline by more than the baseline's own run-to-run spread.
      effect: Shows whether the game is GPU-bound (GPU about 100% active, high GPU watts) or CPU/sync-bound (high wineserver CPU, mach_msg-heavy samples, frame-time spikes). Also confirms the real cadence of the 60 fps cap and whether Game Mode is on. Changes nothing in game behaviour. | cost: 45 min per configuration | risk: None. The HUD adds a little CPU, so keep it on in both A and B. powermetrics needs sudo. | evidence: F23, F34, F9, F30, F32
  - [A2] Remove the display/cap mismatch first. Options:
- Play on the built-in 120 Hz display (Monitor=0), or
- Set the LG to 120 Hz or 60 Hz in Displays, or
- Keep 144 Hz and cap at a divisor (72 or 48).
Then compare one cap at a time: game FPSLimit=60 alone, D3DM_MAX_FPS=60 with FPSLimit=Off, and both. Keep Vsync On. Judge with the HUD frame-interval graph and p99.
      effect: Even 16.7 ms frames instead of a 13.9/20.8 ms alternation; smoother 60 at the same load. On a 144 Hz panel, a cap of 48 or 72 should give a flat line, as DXMT's docs say. Effect assumed, verified in A1. | cost: 20 min | risk: Low. D3DM_MAX_FPS's pacing mechanism is undocumented and may sleep on the CPU. | evidence: F10, F13, F14, F23
  - [A3] Cut GPU pixel load, then re-measure watts and FPS.
- On the LG (output 3008x1692): try RenderScale 70-75, or FSR 2 Quality/Balanced.
- For Retina on the built-in display: set RetinaMode=1 (output 3456x2234) and use an upscaler at Performance or Balanced (internal about 1.9-2.5 Mpx).
Target: internal resolution of about 2.1-2.5 Mpx, where the public M3 Pro reference holds 60-80 fps.
      effect: Likely the largest cut in heat and gain in FPS when GPU-bound. At 2.42x fewer pixels, frame rate should approach the 60-80 fps reference. This estimate comes from a public reference, not our own measurement. | cost: 10 min per step | risk: Softer image; upscalers or temporal AA may change how visible the sparkles are. Note: RetinaMode=1 on the 6K LG would make the game render about 20 Mpx, so don't do that. | evidence: F10, F11, F12
  - [A4] Turn on msync. Either add WINEMSYNC=1 to profiles/1593500.env, or flip the existing MSync toggle (webpatch.c:221). Confirm the log shows 'sync: WINEMSYNC=1 from environment'. Re-run A1 and compare wineserver CPU%, total CPU%, CPU W and 1% lows. To revert, set WINEMSYNC=0 explicitly: the value is carried over in compatdata/1593500/notproton-msync.
      effect: Lower wineserver and total CPU and steadier frame times. The FPS gain applies only if CPU-bound (msync author's FFXIV: 93→219 FPS). For God of War this is assumed, not measured. | cost: 5 min plus one A1 pass | risk: Low to medium. CodeWeavers says some apps broke with MSync (CrossOver 24 doc). God of War with D3DMetal and MSync works for Truwa. | evidence: F1, F2, F3, F4, F5, F6
  - [A5] Enable D3DMetal's DLSS-to-MetalFX path following Apple's Read Me steps, in a copy of the runner and in the prefix only:
- Rename nvngx-on-metalfx.{so,dll} to nvngx.
- Put nvngx.dll and nvapi64.dll into system32.
- Set D3DM_ENABLE_METALFX=1.
This is file renaming and placement as Apple documents it; Apple's binaries are not modified. Then pick DLSS Quality or Balanced in-game and compare with FSR 2 at the same internal resolution.
      effect: Temporal MetalFX upscaling at the same internal resolution as FSR 2; one God of War tester found it faster and better-looking than FSR. Assumed for the M3 Pro. | cost: 30 min | risk: Medium: the adapter is reported as AMD and nvapi handling is unknown. Truwa still saw dots with DLSS. Keep the rename inside the user's own GPTK copy and never redistribute it. | evidence: F25, F14, F6, F12
  - [A6] Run a clean layer A/B on the same Wine. Clone the crossover-cxwine-25.1 runner and put DXMT 0.80 (or the main CI build) in place of GPTK's d3d11/dxgi/d3d10core in the clone. Keep WINEMSYNC=1, the same settings.ini, the same display and the same cap mechanism (prefer an external cap such as a game FPSLimit at a refresh divisor). Measure both with A1.
      effect: Shows whether D3DMetal or DXMT costs less CPU and power and paces better for God of War. Community data is mixed, so only this test settles it. | cost: 1-2 h | risk: Medium. DXMT on the CW 25.1 unixlib/macdrv is source-compatible but untested at runtime. Keep it in a separate runner directory. | evidence: F17, F29, F26, F24, F35
  - [A7] Test small knobs one per run, each with A1:
- ROSETTA_ADVERTISE_AVX=0 vs 1.
- D3DM_MTL4=0 vs 1.
- Steam in-game overlay off vs on.
- WINENCPU=6 and =8: first add WINENCPU, and WINEESYNC for completeness, to the forwarding regex at compat_run.sh:1465.
During play, also remove the sparkle-ab GPU-costly knobs such as D3DM_IGNORE_D3D11_RENDER_BARRIERS=0.
      effect: Each probably within ±5-10% (assumed). WINENCPU may cut job-worker spinning and E-core migration. AVX0/1 may change which code path the game takes. | cost: 10 min each | risk: Low. Each change to D3DM compiler knobs forces a shader-cache rebuild and first-visit stutter, so discard the first run after any such change. | evidence: F20, F21, F33, F31, F22
  - [A8] Backport upstream Wine's macOS thread-priority mapping (commits 2186b8f841, 04e42153a1 and follow-ups such as 622da47590) into scratch/winecx/server/thread.c. Rebuild the wineserver and re-measure CPU/GPU W and E-core residency with powermetrics --show-cpu-qos.
      effect: Low-priority game threads move to E-cores at lower QoS, so less heat at the same FPS. The effect is assumed. This also removes one difference between the DXMT-era and D3DMetal engines. | cost: 2-4 h | risk: Medium: scheduling or latency regressions, and the LGPL source diff must be maintained. | evidence: F16, F17
  - [A9] Fix logging so runs can be compared:
- Re-log the applied profile keys after log is set (compat_run.sh:126), or move apply_profile after it.
- Log the effective frame cap (FPSLimit and D3DM_MAX_FPS/DXMT_CONFIG), the display ID and refresh rate, and the settings.ini resolution and scaler per run.
      effect: Every future A/B becomes reproducible; past runs could not be. | cost: 20 min | risk: None | evidence: F30, F17
  - [A10] Thermal policy once 60 fps is reachable: compare Low Power Mode on vs off with the cap in place. Use 20-minute sessions rather than 60-second ones, and log GPU/CPU watts and thermal pressure.
      effect: Possibly the same 60 fps at lower watts and less fan noise if there is headroom (assumed). Short tests sit inside the boost window and mislead. | cost: 45 min | risk: Low; may drop below 60 when GPU-bound. | evidence: F9, F34
  - [A11] Long-term: track CodeWeavers' ARM64/FEX work and DXMT's arm64ec builds as the free post-Rosetta path. Do not invest in D3DMetal-only infrastructure that assumes Rosetta beyond macOS 27.
      effect: Avoids a dead end; FEX was measured at or above Rosetta in one test. | cost: None now | risk: None | evidence: F28, F8
Unknowns:
  - How the CPU splits between game threads, D3DMetal, wineserver round-trips and the Metal driver; nothing has been profiled yet.
  - Whether God of War is GPU-bound or CPU-bound at 3008x1692 on this machine. FPS, GPU residency and watts have never been recorded.
  - The real FPS, CPU% and power of the earlier DXMT runs, and which display, resolution and render scale they used.
  - How D3DM_MAX_FPS paces frames (Metal-paced present vs CPU sleep or spin); it is undocumented.
  - What D3DM_WINE_UNIX_CALL=1 does and whether it adds per-call CPU cost; Apple's Read Me does not document it.
  - Whether macOS Game Mode activates for the Wine borderless window; the Metal HUD shows this.
  - Whether the game presents direct-to-display or composited, on the LG and on the built-in panel.
  - Whether God of War's job system (libSceJobManager.dll) spin-waits on idle workers, and how WINENCPU changes that.
  - Effect of ROSETTA_ADVERTISE_AVX=1 on God of War's code paths and speed.
  - Whether D3DM_MTL4 changes the DX11 path; the log shows an MTL4 queue being created.
  - Whether D3DMetal reports an NVIDIA adapter or exposes DLSS once D3DM_ENABLE_METALFX=1 is set, while the game sees 'AMD Compatibility Mode'.
  - Which process created the wined3d GL context in the session log (L51, L55), and its cost.
  - Runtime compatibility of DXMT's winemetal.so with the CW 25.1 Wine (unixlib ABI); only the macdrv struct layout was checked.
  - Whether xctrace/sample can attach to the translated, ad hoc-signed Wine process without SIP changes; Apple's Read Me needs SIP off only for GPU capture of CrossOver processes.
  - Thermal-throttling magnitude on a fan-cooled 16-inch M3 Pro; the only measured data is from a fanless Air.
  - Build flags of the WineHQ 11.15 runner used for the DXMT runs.
  - Whether CodeWeavers' macOS FEX port is published as source; codeweavers.com and media.codeweavers.com returned 403/challenge.
Skeptic says missing:
  - A free, redistributable DLSS-to-MetalFX path exists in DXMT itself and was missed. The DXMT wiki Vendor-Extensions page (edited 2025-12-11) says to install DXMT's nvapi64.dll and nvngx.dll in x86_64-windows and system32 and set DXMT_ENABLE_NVEXT=1. DLSS SuperResolution is then translated to the MetalFX Temporal Scaler. This has been in DXMT since v0.40 (2025-03-13), and src/nvngx is present in our v0.80 source. The WineHQ 11.15 DXMT runner ships no nvngx or nvapi DLLs. CodeWeavers' CX26 doc also says DLSS-via-MetalFX is 'only enabled for D3DMetal and DXMT'. So the strongest FPS and heat lever does not require Apple's licensed D3DMetal.
  - DXMT also has MetalFX spatial upscaling at the swapchain: DXMT_METALFX_SPATIAL_SWAPCHAIN=1 plus d3d11.metalSpatialUpscaleFactor (dxmt.conf:38-49). It is a game-agnostic way to render at about 1504x846 and upscale.
  - FSR 2 needs no MetalFX at all: settings.ini already exposes FSRQuality and RenderScale. Separately, both layers report the adapter as AMD (VideoDevice=AMD Compatibility Mode, vendor 0x1002), so the game may hide DLSS until nvapi or vendor reporting says NVIDIA. That gating was not checked for the D3DM_ENABLE_METALFX route. compat_run.sh:1169-1171 only sets the nvngx override to n,b when D3DM_ENABLE_METALFX=1, and the runner still has nvngx-on-metalfx.* not renamed. A copy named nvngx-on-metalfx.dll already sits in the prefix's system32.
  - The LG panel supports VRR: a stored WindowServer config has 3008x1692@144 IsVRR=true, but the current one has IsVRR=false. Turning on Variable refresh is a free fix for the 60-on-144 pacing problem on both layers. The angle suggested only 120 Hz or the built-in display.
  - The D3DM_MTL4=1 and D3DM_SUPPORT_DXR=1 knobs do nothing for God of War. Apple's GPTK4 Read Me (lines 44 and 50) says both apply to D3DMetal's DirectX 12 translation layer, and MTL4 is already on by default on macOS 27. God of War is DX11. The profile line and compat_run.sh:1169 are no-ops, not 'small knobs'.
  - WINEESYNC and WINENCPU are never forwarded to the game process (compat_run.sh:1465 regex). Only WINEMSYNC is, at :1477. Turning msync on also changes scheduling, because CW msync raises its server thread's QoS (server/msync.c:465-499). An msync A/B therefore tests sync and scheduling together.
  - Shader cache affects frame-time consistency. D3DMetal caches at $(getconf DARWIN_USER_CACHE_DIR)/d3dm/<game>/shaders.cache (GPTK4 Read Me, troubleshooting). DXMT caches at DXMT_SHADER_CACHE_PATH = compatdata/1593500/shadercache (compat_run.sh:1460-1462) and, since DXMT v0.71 (2025-11-13), under DARWIN_USER_CACHE_DIR/dxmt/<exe>. The DXMT runs probably had a warm cache and the D3DMetal runs a cold one. That is another confounder the angle did not mention.
  - The Steam overlay (gameoverlayrenderer.dylib) was injected into every launch (run log L180, L339, L503). It is a cheap A/B for CPU use and pacing.
  - The angle did not cover the sparkle cause. Some DXMT release notes are relevant: v0.73 (2026-01-21) changed airconv fast-math behaviour, v0.80 (2026-04-23) added MTLFence-based resource sync and intrapass barriers, and v0.40 fixed a God of War flicker from undefined atomic components. Because sparkles appear on both layers and both report an AMD adapter, a game-side AMD code path or precision issue is plausible [inf]. That deserves a separate test, for example a DXMT dxgi.customVendorId=10de spoof with NVEXT on.
  - CodeWeavers' CX25 Advanced Settings page says CrossOver's default is 'Neither ESync nor MSync enabled'. Stock CrossOver users also run server-side sync unless they opt in, so community FPS reports for CrossOver may reflect either setting.
  - Unverified in this angle: the Truwa 2025-09 and Blendlogic 2.2x figures, the public M3 Pro 1800x1169 60-80 fps reference, Game Mode engagement, and CrossOver's ARM64/FEX preview shipping DXMT. I did not re-check any of them.

## future-path
Summary: Angle: where Mac gaming translation is heading in 2026-2027, and what a free Proton-for-Mac should bet on. Today is 2026-10-10.

(1) Apple keeps Rosetta in full only through macOS 27. From macOS 28 (fall 2027) Rosetta is limited to "certain older, unmaintained games". Apple has not said whether Wine, CrossOver or GPTK processes count. CodeWeavers is moving off Rosetta, which suggests it does not expect them to.

(2) Native ARM64 Wine on macOS is now technically possible. macOS 26.4/26.5 added the x18 ABI toggle, 4K-page spawn, PAGEZERO remapping and per-thread TSO; all are present in the local 27.0 SDK. Each of these needs Apple's restricted cross-architecture entitlement. A paid developer account gets it. The "-unmanaged" free variant was not obtainable by a free-account tester (Sept 2026). The upstream Wine merge requests have not landed as of 2026-10-09.

(3) CodeWeavers' answer is ARM64 Wine plus its own FEX fork plus DXMT. The preview has no D3DMetal and no D3D12, and CrossOver 27 is due early 2027. Upstream FEX says it has no macOS plans. Darwin FEX forks exist (dappermint, Highball). Highball reports ARM64 Wine with FEX within 20% of Rosetta, with no renderer yet.

(4) The GPTK 4 beta 2 D3DMetal binaries are x86_64-only, closed, and licensed against modification or redistribution. They cannot follow an arm64 Wine, and we cannot fix them. Their Metal 4 backend applies to DX12 only.

(5) DXMT is open source, moving from MIT to LGPL, and building arm64ec. It ships in CrossOver ARM64, has 1.0 planned, and has had D3D12 work under way since 2026-06; that work is DXBC-only and rejects SM6/DXIL shaders. It is the only DX11 layer that works on both the x86 and ARM paths. Its design avoids D3DMetal's D3D12-style over-syncing.

(6) KosmicKrisp, a conformant Vulkan on Metal 4 in Mesa, makes upstream DXVK 3.x usable on Mac. A third-party build runs it for D3D11 and D3D9 under Rosetta Wine, with gaps.

(7) I found no credible news of Valve, Epic or Apple shipping a Proton-like layer for Mac. Valve funds FEX for ARM Linux (Steam Frame). Free projects already doing this work: Highball (GPL-3, a manifest-based engine, an entitled arm64 loader) and dappermint/winecx (CrossOver 26.3 changes rebased onto Wine 11.19).

12-MONTH BET:
- Build on a single CodeWeavers-source Wine for x86_64 under Rosetta, moving from the 25.1 tree to the 26.3 line and then to CrossOver 27's source.
- Make DXMT the default D3D10/11 renderer, including God of War with in-game HDR off. Sparkles happen on both layers, so D3DMetal bought nothing except higher CPU use.
- Keep D3DMetal as an opt-in the user imports, for DX12/SM6 games only.
- Add DXVK 3.x on KosmicKrisp as a third, experimental renderer. Use it first to tell whether the sparkles come from the translation layer.
- Keep engines swappable through a manifest: Wine tree, architecture, and renderer overlays.
- Replace the binary ntdll detour with Proton's source-level redirect from steamclient to lsteamclient.
- Keep the gaming Mac on macOS 27 until an ARM64 stack runs the game.
- Prepare for ARM64 by watching Brendan Shanks's Wine merge requests, the CrossOver 27 source release, DXMT arm64ec builds and the Darwin FEX forks. Make the entitlement decision explicitly.

STOP:
- WineHQ 11.15 plus the D3DMetal hook port.
- Tweaking D3DMetal knobs for DX11 sparkles.
- The MoltenVK + frozen DXVK-macOS 1.10 path.
- Per-hash binary detours for each new engine build.

Primary pages from CodeWeavers' blog were blocked by Cloudflare; their content comes via AppleInsider, Blendlogic, WindowsForum and CodeWeavers' Brendan Shanks on wine-devel.
Findings:
  - [F1] (obs, primary-doc, 2026-10-10) Apple: macOS 27 is the final release to support Rosetta generally; Intel-only apps stop running on Apple silicon after it; Rosetta for older, unmaintained games relying on Intel-based frameworks continues.
      evidence: "macOS 27: Final release to support Rosetta — Intel-only apps will no longer run on Mac computers with Apple silicon after this update." / "Rosetta functionality for older, unmaintained gaming titles that rely on Intel-based frameworks will continue to be supported."
      source: https://developer.apple.com/news/?id=w5ngl9k2
      status: VERIFIED
  - [F2] (obs, primary-doc, 2026-10-10) Apple support page: from macOS 28 (the next major release), Rosetta is available only for certain older, unmaintained games that rely on Intel-based frameworks. macOS 26.4+ shows deprecation notifications.
      evidence: support.apple.com/en-us/102527 #about: "Starting with macOS 28, the next major macOS release, Rosetta functionality will be available only for certain older, unmaintained games that rely on Intel-based frameworks."
      source: https://support.apple.com/en-us/102527
      status: VERIFIED
  - [F3] (inf, inference, 2026-10-10) No Apple source says whether Wine, CrossOver or GPTK evaluation-environment processes fall inside the macOS 28 'games' Rosetta subset. CodeWeavers dropping its Rosetta dependency suggests it is not relying on that subset.
      evidence: F1/F2 wording names only 'older, unmaintained games'. AppleInsider 2026-07-31: 'CodeWeavers is removing its reliance on Rosetta 2'.
      source: https://appleinsider.com/articles/26/07/31/first-apple-silicon-native-crossover-build-in-testing-as-rosettas-end-nears
      status: unverified
  - [F4] (obs, community, 2026-07-31) CrossOver ARM64 Preview (2026-07-31) has three known limitations: no D3DMetal (Direct3D 12 'coming soon'), many launchers fail, and no conversion of existing bottles. CrossOver 27 is penciled in for early 2027.
      evidence: AppleInsider (Oliver Haslam, 2026-07-31) lists the three limitations from the CodeWeavers blog and says 'expected to be resolved before CrossOver 27 launches... early 2027'. The CodeWeavers blog itself returned a Cloudflare challenge.
      source: https://appleinsider.com/articles/26/07/31/first-apple-silicon-native-crossover-build-in-testing-as-rosettas-end-nears
      status: unverified
  - [F5] (obs, community, 2026-06-11) CrossOver 27 drops Intel Macs and 32-bit bottles and requires macOS Sonoma or later. 32-bit apps run in 64-bit (WoW64) bottles.
      evidence: WindowsForum summary of the CodeWeavers blog 'What's in and what's out for CrossOver 27' (2026-06-11). The primary page was blocked by Cloudflare.
      source: https://windowsforum.com/news/crossover-27-ends-intel-mac-support-and-32-bit-bottles-sonoma-apple-silicon-only.425511/
      status: unverified
  - [F6] (obs, primary-doc, 2026-08-07) CodeWeavers' Brendan Shanks: 'all the pieces are now present in macOS to natively run ARM64 Wine'. The pieces are: an x18 custom-ABI mode (macOS 26.5); posix_spawnattr_set_4k_page_size_np for 4K pages; a PAGEZERO resize/remap via Xcode 26.4's -Wl,-x86_64_layout_emulation (PAGEZERO about 0x170000000); and per-thread TSO via thread_set_x86_64_compat(). All need restricted entitlements: com.apple.developer.cross-architecture-support (paid accounts) or -unmanaged (free accounts). A provisioning profile goes in the loader's .app. The alternative is SIP off, which is not recommended.
      evidence: wine-devel thread 'Wine on ARM64 macOS', message dated Aug. 7, 2026, from Brendan Shanks, sections **x18**, **4K pages**, **PAGEZERO**, **TSO** and **Entitlements**.
      source: https://list.winehq.org/hyperkitty/list/wine-devel@list.winehq.org/thread/CKG5CEN2BE5VRXZ7O7NX4YUSBH3247WH/
      status: VERIFIED
  - [F7] (obs, source-code, 2026-10-10) The local macOS 27.0 SDK and linker contain the APIs Shanks named, so the user's macOS 27.0.1 machine can host an arm64 Wine once it has the entitlement.
      evidence: MacOSX.sdk 27.0: usr/include/spawn.h:165 posix_spawnattr_set_4k_page_size_np __API_AVAILABLE(macos(26.0)); usr/include/mach/mach_traps.h:304-305 thread_set_x86_64_compat(uint32_t enable); usr/include/os/arch/arm64.h:122-124 API_AVAILABLE(macos(26.4)) os_set_custom_x18_abi_enabled(bool). The ld-27037.1 strings include 'ignoring -x86_64_layout_emulation option, it can only be used with -arch arm64'.
      source: /Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk/usr/include/{spawn.h,mach/mach_traps.h,os/arch/arm64.h}
      status: unverified
  - [F8] (obs, community, 2026-09-09) In practice, a free developer account could not enable the cross-architecture entitlement as of Sept 2026: it is not listed in the public entitlement docs and was 'blocked by security policy'. The tester disabled SIP and AMFI instead. Shanks was still planning Wine merge requests and docs.
      evidence: Same thread, replies: labtec835 2026-09-08; Brendan Shanks 2026-09-09 ('definitely still planning MRs and documentation'); labtec835's follow-up ('trying to add it manually as a capability failed (blocked by security policy)... I have disabled SIP and AMFI').
      source: https://list.winehq.org/hyperkitty/list/wine-devel@list.winehq.org/thread/CKG5CEN2BE5VRXZ7O7NX4YUSBH3247WH/replies?sort=date
      status: unverified
  - [F9] (obs, source-code, 2026-10-10) Upstream Wine has no merged x18, PAGEZERO or TSO macOS-arm64 enablement as of 2026-10-09. Shanks's recent upstream commits are winemac cleanups, including WineMetalSwapChain autorelease pools on 2026-10-05.
      evidence: gh search/commits on wine-mirror/wine found nothing for 'x18 macOS', 'thread_set_x86_64_compat' or 'x86_64_layout_emulation'. Author 'Brendan Shanks' since 2026-07-01: winemac/ntdll housekeeping, incl. 'ntdll: Populate the CPU name and vendor on ARM64 macOS' (2026-08-14). The GitHub search index may lag.
      source: https://github.com/wine-mirror/wine/commits
      status: unverified
  - [F10] (obs, source-code, 2026-10-10) Wine 11.15 source already handles a variable host page size on aarch64. Its macOS loader is linked with -pagezero_size 0x1000, which arm64 macOS refuses (minimum 4 GB) unless the entitlement path is used.
      evidence: scratch/wine dlls/ntdll/unix/virtual.c:176-182 (#ifdef __aarch64__ static host_page_size); configure.ac:994 WINELOADER_LDFLAGS '-pagezero_size,0x1000'. Martin Storsjö's 2020 wine-devel post: 'Setting -pagezero_size to anything less than 4 GB seems to make macOS refuse to run the executable.'
      source: /Users/parthsingh/Developer/mac-win-gaming/src/engine/scratch/wine/dlls/ntdll/unix/virtual.c:176; https://www.winehq.org/pipermail/wine-devel/2020-August/171857.html
      status: unverified
  - [F11] (obs, issue-tracker, 2025-11-13) Upstream FEX has no plans to support macOS.
      evidence: FEX-Emu/FEX issue #5046 'Mac Support', Sonicadvance1 (lead) 2025-11-13: 'There are no plans for MacOS support in FEX at this time.' The same stance appears in discussion #3267 (2023-11-11).
      source: https://github.com/FEX-Emu/FEX/issues/5046
      status: unverified
  - [F12] (obs, community, 2026-10-04) Darwin builds of FEX exist only as forks. They are: CodeWeavers' custom FEX (in the preview); dappermint/FEX (commit 2026-08-26 'Windows/UnixLib: implement the unix helpers for macOS'); and Highball's fex/fexunixlib_darwin.cpp used with Hangover 11.16 FEX DLLs. Highball measured native arm64 Wine + FEX booting a prefix in 2.4 s and running 32- and 64-bit x86 code within 20% of Rosetta (M4, macOS 27.0, 2026-10-04). It has no renderer yet, because DXMT needs the macdrv_functions Metal glue that upstream Wine lacks (about 500 lines).
      evidence: gh api repos/dappermint/FEX/commits; highball-engine patches-arm64/README.md ('Measured on an M4 (macOS 27.0, 2026-10-04)...'); highball-engine inputs-arm64.json 'fex' entry.
      source: https://github.com/gauthierpiarrette/highball-engine/blob/main/patches-arm64/README.md
      status: unverified
  - [F13] (obs, source-code, 2026-10-10) Hangover (AndreRH) is the source of the FEX PE DLLs (libarm64ecfex.dll for x86-64 via ARM64EC, libwow64fex.dll for i386; MIT). Its README does not mention macOS support. Latest release: hangover-11.16 on 2026-08-30.
      evidence: gh release list -R AndreRH/hangover; a README grep for mac/darwin/apple returns nothing; README lines 66-83 list the DLLs.
      source: https://github.com/AndreRH/hangover
      status: unverified
  - [F14] (obs, community, 2026-08-15) A community benchmark found CrossOver ARM64 (FEX + DXMT) on par with or ahead of the Rosetta path. FFXIV Dawntrail DX11: 12624 vs 11966. Dota 2 average: 59.1 vs 30.4 fps, with a stated thermal bias. The ARM64 build had no D3D12 and no D3DMetal.
      evidence: Blendlogic, 'CrossOver ARM64 and FEX Tested' (August 2026), sections 'Dota 2: Three Ways to Run It', 'The Benchmark You Can Run Yourself' and 'What Still Doesn't Work'. Hardware: M5 MacBook Air, macOS 27.0 beta.
      source: https://blendlogic.com/posts/crossover-arm64-fex-mac-gaming.html
      status: unverified
  - [F15] (obs, local-log, 2026-10-10) The GPTK 4.0 beta 2 graphics bridge is x86_64-only. D3DMetal.framework, libd3dshared.dylib and d3d11.so/d3d12.so have no arm64 slice, and the PE DLLs are x86-64. As shipped, it can only run inside a Rosetta-translated x86_64 Wine.
      evidence: lipo -archs: redist/lib/external/D3DMetal.framework/D3DMetal = x86_64; external/libd3dshared.dylib = x86_64; wine/x86_64-unix/d3d11.so and d3d12.so = x86_64. file: wine/x86_64-windows/d3d12.dll = PE32+ x86-64. Metadata only, no disassembly.
      source: /private/tmp/claude-501/-Users-parthsingh/54265fde-afed-4e3e-9a2e-3324e9627dd4/scratchpad/gptk-eval/redist/lib
      status: VERIFIED
  - [F16] (inf, primary-doc, 2026-10-10) GPTK 4's Metal 4 backend (D3DM_MTL4, on by default on macOS 27) is for DirectX 12 only. God of War is DX11, so the profile's D3DM_MTL4=1 probably has no effect on it.
      evidence: gptk4-readme.txt:50 'D3DM_MTL4 - On macOS 27 or later, the Metal 4 backend for D3DMetal's DirectX 12 translation layer is enabled by default'. profiles/1593500.env sets D3DM_MTL4=1.
      source: /private/tmp/claude-501/-Users-parthsingh/54265fde-afed-4e3e-9a2e-3324e9627dd4/scratchpad/gptk4-readme.txt:50
      status: unverified
  - [F17] (obs, primary-doc, 2026-10-10) Apple's WWDC26 GPTK 4 messaging centers on native porting: agent skills, command-line Metal tools, and an 'evaluation environment [that] now supports Metal 4'. MetalFX gains a neural temporal upscaler on M5 Pro/Max. Nothing suggests a consumer Proton-like product or an arm64 evaluation environment.
      evidence: WWDC26 Games guide: 'The evaluation environment now supports Metal 4...'. apple/game-porting-toolkit (Apache-2.0, created 2026-06-08) README:9,32 describes GPTK 4 as the eval environment plus Metal Shader Converter, plus agent skills. Metal Shader Converter page lists the '4.0 beta'.
      source: https://developer.apple.com/wwdc26/guides/games/
      status: unverified
  - [F18] (obs, community, 2024-11-16) DXMT deliberately avoids Apple's closed Metal Shader Converter and uses its own airconv, so the stack stays free and fully integrated.
      evidence: 3Shain/dxmt discussion #15, 3Shain 2024-11-16: 'Metal already has a bunch of unpleasant limitations... I have 0 interest to deal with another proprietary piece'.
      source: https://github.com/3Shain/dxmt/discussions/15
      status: unverified
  - [F19] (obs, issue-tracker, 2026-10-10) DXMT roadmap: v0.80 (2026-04-23) is the last MIT release and the license moves to LGPL. A 1.0 is planned 'in the following months', covering D3D10/11 only, with the Metal 4 backend, tiled resources and video listed post-1.0. D3D12 implementation started 2026-06-29 (100+ commits by Feifan He, who is 3Shain), and main was active on 2026-10-06.
      evidence: gh release view v0.80 ('We are changing the license of DXMT from MIT to LGPL... planing for v1.0'); issue #151 'DXMT 1.0 Release Plan' (post-1.0 table includes 'Metal 4 Backend'); gh api commits?path=src/d3d12 (first stubs 2026-06-29, target created 2025-07-08); gh api users/3Shain name='Feifan He'.
      source: https://github.com/3Shain/dxmt/issues/151
      status: VERIFIED
  - [F20] (obs, source-code, 2026-10-10) DXMT's D3D12 path currently rejects DXIL (Shader Model 6) shaders, so modern DX12 games are not yet covered. Only DXBC/SM5.1 D3D12 goes through airconv.
      evidence: 3Shain/dxmt main src/d3d12/d3d12_pipeline_graphics.cpp:244-245: 'if (Parser.FindNextMatchingBlob(microsoft::DXBC_DXIL) != DXBC_BLOB_NOT_FOUND) return E_NOTIMPL;'
      source: https://github.com/3Shain/dxmt/blob/main/src/d3d12/d3d12_pipeline_graphics.cpp
      status: unverified
  - [F21] (obs, source-code, 2026-10-10) DXMT already builds for ARM64. CI produces arm64ec Windows DLLs and an arm64 macOS unix side, and CrossOver's ARM64 preview ships DXMT. It is the only DX11 layer that works on both the Rosetta and the FEX/ARM64 path.
      evidence: scratchpad/ci.yml:59-85 (setup-wine-arm64ec), :257-296 (LLVM Darwin arm64), :519-521 (build-clang-debugoptimized-arm64ec-windows-cross). Blendlogic: 'The ARM64 bottle runs Wine plus FEX plus DXMT'. highball issue #6: preview 'ships ARM64 DXMT'.
      source: /private/tmp/claude-501/-Users-parthsingh/54265fde-afed-4e3e-9a2e-3324e9627dd4/scratchpad/ci.yml:519
      status: REFUTED: The build facts hold. scratchpad/ci.yml is byte-identical to dxmt-main/.github/workflows/ci.yml at e94c312. It has the setup-wine-arm64ec job (:59), an LLVM Darwin arm64 build with CMAKE_OSX_ARCHITECTURES=arm64 (:257-296) and build-clang-debugoptimized-arm64ec-windows-cross (:519). The 'CrossOver ARM64 ships DXMT' part is now confirmed by a primary source: the CodeWeavers blog of 2026-07-31 (Wayback 20260827065551) says 'The ARM64 builds also include ARM64 DXMT!' and recommends the DXMT graphics option. The claim fails on its exclusivity part: 'the only DX11 layer that works on both the Rosetta and the FEX/ARM64 path' is false. Wine's built-in wined3d works on both paths, and CrossOver's own 'Auto' mode falls back to it (support.codeweavers.com Advanced Settings in CrossOver Mac 26). DXVK also builds for ARM64EC: the source has arm64ec paths (src/util/util_hotpatch.h, util_bit.h; dxvk#5600). A 2026-09-27 comment on dxvk#5423 reports that Proton Experimental ARM64 ships ARM64EC DXVK builds (community claim). On a Mac, DXVK still needs a Vulkan driver such as KosmicKrisp. | corrected: DXMT is the only Metal-native D3D10/11 layer with ARM64EC builds (CI job build-clang-debugoptimized-arm64ec-windows-cross, ci.yml:519). It is the renderer CodeWeavers ships and recommends in its ARM64 CrossOver Preview (blog 2026-07-31). wined3d also runs on both paths, and DXVK has ARM64EC builds (Proton ARM64), though on macOS DXVK needs a Vulkan-on-Metal driver such as KosmicKrisp.
  - [F22] (inf, community, 2024-09-03) A DXVK developer explains that D3DMetal shares its D3D12 synchronization model with its D3D11 path and over-syncs, while DXMT relies on Metal's own tracking and so could be faster. This fits the user's observation that D3DMetal used 230-290% CPU and DXMT felt faster.
      evidence: 3Shain/dxmt discussion #15, K0bin 2024-09-03: 'D3DMetal shares a lot of code between their D3D12 and D3D11 implementation... grossly over-syncing'. DXMT v0.80 added MTLFence-based resource synchronization (#73).
      source: https://github.com/3Shain/dxmt/discussions/15
      status: unverified
  - [F23] (inf, source-code, 2026-10-10) DXMT's unix side finds the window/Metal glue with dlsym(RTLD_DEFAULT, "macdrv_functions"). CodeWeavers Wine 25.1 exports macdrv_functions with the same first 9 slots. DXMT should therefore run on the existing cxwine-25.1 engine, which would give one engine with two renderers.
      evidence: scratch/dxmt-src/src/winemetal/unix/winemetal_unix.c:1584-1587; scratch/winecx/dlls/winemac.drv/d3dmetal.c:376-386 (init_display_devices, get_win_data, release_win_data, get_cocoa_window, create/release_metal_device, view_create/get_layer/release_metal_view, then Wine-side extras); C_ASSERT size 192 at :66.
      source: /Users/parthsingh/Developer/mac-win-gaming/scratch/winecx/dlls/winemac.drv/d3dmetal.c:376
      status: unverified
  - [F24] (obs, community, 2026-10-10) A free, GPL-3.0 'Proton for Mac' already exists: Highball, created 2026-08-23, 1501 stars. It is engine-agnostic, built from pinned SHA-256 Wine/DXMT/D3DMetal/DXVK builds, and selects renderer overlays per launch via WINEDLLPATH_PREPEND. It has a CC0 compatibility database and an arm64 line that runs only through its own signed WineLoader.app, which it says carries Apple's cross-architecture entitlement.
      evidence: Highball README sections 'Architecture in one paragraph' and 'Licensing'; highball-engine README:60-73 ('runs only through Highball's signed Wine loader... carries Apple's cross-architecture entitlement'); gh api repos/gauthierpiarrette/highball.
      source: https://github.com/gauthierpiarrette/highball
      status: unverified
  - [F25] (obs, community, 2026-10-09) A public tree carries CrossOver 26.3's Wine changes (221 files over Wine 11.0) rebased onto upstream Wine 11.19 (dappermint/winecx branch wine1119, updated 2026-10-09). It reports D3D12 through D3DMetal at FL 12_2 on M5. It states the GPTK payload 'only executes on crossover-derived wine builds'. Its arm64 lane borrows CrossOver's entitled wine.app, and it says a self-signed binary with the entitlement string 'is refused at exec'.
      evidence: dappermint/winecx-gptk README intro and the section 'what happens when rosetta goes'; arm64/README.md; gh api repos/dappermint/winecx/commits/wine1119 (2026-10-09 'merge wine 11.19'); branch crossover-26.3.0 exists.
      source: https://github.com/dappermint/winecx-gptk
      status: unverified
  - [F26] (obs, primary-doc, 2025-10-30) KosmicKrisp, LunarG's Vulkan-on-Metal driver, is Khronos-conformant Vulkan 1.3 (Vulkan 1.4 per the community repo in F27), upstream in Mesa, and built on Metal 4, which requires macOS 26 or later. It is a free alternative to MoltenVK that exposes the features DXVK 2.x/3.x need.
      evidence: LunarG blog 2025-10-30 ('Khronos Vulkan conformant product for Vulkan 1.3... upstreamed to Mesa'); docs.mesa3d.org/drivers/kosmickrisp.html ('implemented on top of Metal 4, which requires macOS 26 and up').
      source: https://docs.mesa3d.org/drivers/kosmickrisp.html
      status: unverified
  - [F27] (obs, community, 2026-10-09) Upstream DXVK 3.1.1 runs D3D11 (FL 11_1) and D3D9 on KosmicKrisp inside a Rosetta x86_64 Wine. It needs a fillModeNonSolid patch, lacks transform feedback (no D3D10/11 stream output) and graphics pipeline libraries (compile stutter), and a Mesa page-size bug under-reports memory budget 4x. Portal: 72.3 fps mean vs 51.1 on wined3d.
      evidence: dappermint/winecx-gptk docs/kosmickrisp.md, docs/kosmickrisp-results.md ('driver and dxvk' and 'd3d9 games' tables), docs/kosmickrisp-performance.md ('fixed: memory budget reported at a quarter').
      source: https://github.com/dappermint/winecx-gptk/blob/main/docs/kosmickrisp-results.md
      status: unverified
  - [F28] (obs, issue-tracker, 2026-10-10) MoltenVK is still maintained: v1.4.2 shipped 2026-07-24. Whisky-style stacks keep DXVK frozen at the 1.10.x macOS fork because MoltenVK lacks the Vulkan 1.3 features DXVK 2.x/3.x need. Highball's MoltenVK fix PR #2825 is still open.
      evidence: gh release list -R KhronosGroup/MoltenVK; gh pr view 2825 (OPEN, 2026-09-11); dappermint docs/kosmickrisp.md ('moltenvk does not expose the vulkan 1.3 features dxvk 2.x and 3.x require').
      source: https://github.com/KhronosGroup/MoltenVK/releases
      status: unverified
  - [F29] (inf, community, 2026-10-10) I found no credible 2025-2026 report of Valve, Epic or Apple shipping a Proton-like layer for macOS. Valve's Steam client went Apple-silicon native (beta June 2025; the local Steam is universal). Valve's Windows-on-ARM work (FEX + Proton) targets SteamOS/Linux (Steam Frame).
      evidence: wigolo and WebSearch for Valve/Epic/Apple Proton macOS (2025-06..2026-10) returned only guides and old 2023 GPTK coverage. heise 2025-06-19 (Steam Apple-silicon beta). lipo -archs /Applications/Steam.app/Contents/MacOS/steam_osx = 'x86_64 arm64'. HotHardware/The Verge coverage (Dec 2025) of Valve funding FEX.
      source: https://www.heise.de/en/news/Steam-native-for-Apple-Silicon-Better-gaming-on-the-Mac-10453417.html
      status: unverified
  - [F30] (obs, source-code, 2026-10-10) Proton's Wine redirects steamclient to lsteamclient in ntdll source (loader.c, with PROTON_DISABLE_LSTEAMCLIENT). Since we now build Wine from source, our binary ntdll detour, with its hard-coded WINE_MODREF offsets and per-hash x64/i386 payloads, can become a source patch that also carries over to arm64.
      evidence: ValveSoftware/wine branch proton_11.0 dlls/ntdll/loader.c:1151-1160 (use_lsteamclient), :2339-2387 (steamclient/steamclient64 basename match, LdrLoadDll lsteamclient, unix_steamclient_setup_trampolines). spec/engine.md section 3: the detour hooks build_module with hard-coded MODREF offsets (detour.c:37-38, detour32.c:56-59).
      source: https://github.com/ValveSoftware/wine/blob/proton_11.0/dlls/ntdll/loader.c
      status: unverified
  - [F31] (obs, source-code, 2026-10-10) Whisky is archived (last push 2025-05-11). Free Mac front-ends that are still active include Sikarugir (last push 2026-10-05, 3801 stars), frankea/Whisky (2026-10-01) and Highball. The free ecosystem depends on Gcenx and CodeWeavers' source drops.
      evidence: gh api repos/Whisky-App/Whisky {archived:true, pushed_at 2025-05-11}; repos/Sikarugir-App/Sikarugir; repos/frankea/Whisky.
      source: https://github.com/Whisky-App/Whisky
      status: unverified
  - [F32] (obs, local-log, 2026-10-10) In our own runs the God of War white sparkles appear under both DXMT and D3DMetal. Switching to D3DMetal therefore did not remove the visual defect; it cost more CPU and heat.
      evidence: spec/cxwine-d3dmetal-bringup.md 'Sparkle investigation (2026-10-10...)': 'Sparkles remain on D3DMetal, so the cause is shared with DXMT (not DXMT-specific).' The task brief reports D3DMetal at 230-290% CPU.
      source: /Users/parthsingh/Developer/mac-win-gaming/spec/cxwine-d3dmetal-bringup.md
      status: unverified
  - [F33] (unk, community, 2026-09-20) There is a conflicting claim on 4K pages. A community researcher says native arm64 processes cannot get 4 KiB pages at all; Shanks says posix_spawnattr_set_4k_page_size_np provides them under the restricted entitlement. The SDK declares the API (F7).
      evidence: FEX discussion #3267, shalaga44 2026-09-20 (links github.com/shalaga44/rosetta-4k-pages), vs F6/F7.
      source: https://github.com/FEX-Emu/FEX/discussions/3267
      status: unverified
Actions:
  - [A1] Make DXMT the default D3D10/11 renderer on the CodeWeavers-source engine. Overlay the DXMT d3d11/dxgi/d3d10core PE DLLs and winemetal on the crossover-cxwine-25.1 runner, and put God of War back on DXMT with in-game HDR off (forceSDR kept).
      effect: Lower CPU load and heat than D3DMetal's 230-290%. Sparkles stay the same as on D3DMetal, since they appear on both. Bugs land in open source we can capture, fix and upstream. Same renderer on the future ARM64 path. | cost: S (copy files into the runner, one test launch) | risk: CodeWeavers' d3dmetal.c table differs from DXMT's expectation in slot 0's signature or beyond slot 9, and DXMT crashes at swapchain creation. Fallback: keep the D3DMetal profile. | evidence: F23, F22, F32, F21, F19
  - [A2] Keep D3DMetal only as a user-imported, opt-in renderer for DX12/SM6 games. Stop tuning D3DM_* knobs for DX11 titles, including the sparkle bisection.
      effect: No more time spent on a closed x86_64-only binary we may not modify. D3DMetal stays where nothing free covers yet: SM6 D3D12, which DXMT returns E_NOTIMPL for. | cost: S | risk: Some DX11 games may work only on D3DMetal; per-game override still allowed. | evidence: F15, F16, F20, F17
  - [A3] Rebase the engine from CodeWeavers Wine 25.1 to the CrossOver 26.3 lineage. Either use dappermint/winecx branch crossover-26.3.0, or its wine1119 rebase onto upstream Wine 11.19. Plan a second rebase onto CrossOver 27's LGPL source when it is published (expected early 2027).
      effect: Picks up a year of CodeWeavers and upstream fixes, plus a tree others already maintain and test with GPTK 4. Brings the engine closer to the code that will carry arm64 macdrv_functions and DXMT glue. | cost: M (rebuild, re-port our 3 patches: ntdll file-name exports, coreaudio capture guard, debug aid) | risk: Rebase regressions; the third-party tree has 5 stars and one maintainer. Mitigate by pinning a commit and keeping 25.1 as the fallback runner. | evidence: F25, F4, F12
  - [A4] Replace the binary ntdll detour (NtdllPatcher, per-hash x64/i386 payloads, hard-coded MODREF offsets) with a source patch that ports Proton's use_lsteamclient/steamclient-to-lsteamclient redirect from ValveSoftware/wine proton_11.0 dlls/ntdll/loader.c.
      effect: No resolver or hook-site work per engine build. This removes the x86_64 5-byte hook-site blocker seen on cxwine-25.1, and the redirect carries over to an arm64/ARM64EC ntdll. | cost: M | risk: Proton's trampolines (unix_steamclient_setup_trampolines) assume Proton's lsteamclient unixlib; our bridge may need matching changes. | evidence: F30, F9
  - [A5] Add an experimental third renderer: upstream DXVK 3.x on KosmicKrisp (Mesa), x86_64 for now. Its first use is a single God of War sparkle test in the same low-light spot.
      effect: A third D3D11 implementation with a different shader pipeline (DXBC to SPIR-V to NIR to MSL). If sparkles vanish, the cause is shared by the two Metal translators. If they persist, it is in the game, Wine or CPU side. That ends the knob-tweaking loop. The lane is also a free path for D3D9 and Vulkan games. | cost: M (build Mesa KosmicKrisp x86_64 plus the fillModeNonSolid patch, or reuse dappermint's recipe; Vulkan loader env vars) | risk: No transform feedback (D3D11 stream output missing) and no graphics pipeline libraries (stutter). It may not run God of War at all; that is diagnostic, not shipping. | evidence: F26, F27, F28, F32
  - [A6] Make engines swappable through data. Describe each engine with a manifest (Wine tree + arch + loader + renderer overlays + sha256 pins), and select renderers per launch via a WINEDLLPATH_PREPEND-style overlay instead of cloned runner trees. Before building more, evaluate reusing or contributing to Highball (GPL-3.0) and highball-db (CC0) rather than maintaining a parallel fork.
      effect: Moving from x86_64 to arm64, or from CodeWeavers 25.1 to 26.3 to 27, becomes a manifest change. Less duplicated effort and a shared compatibility database. | cost: M | risk: Highball's Steam-in-bottle model differs from NotProton's Steam.app dylib integration; merging scope may be large. Keep NotProton's Steam bridge as the differentiator. | evidence: F24, F25, F31
  - [A7] ARM64 readiness, watch-and-prepare only. Do not ship an arm64 build until Brendan Shanks's Wine merge requests land and CrossOver 27 sources (with arm64 macdrv_functions) are out. Track: wine-devel 'Wine on ARM64 macOS', DXMT arm64ec CI artifacts, Hangover FEX DLLs, dappermint/FEX, and Highball's fexunixlib_darwin.cpp. Make the entitlement decision explicitly. Options: (a) a paid Apple Developer account, which conflicts with the no-paid rule; (b) the free '-unmanaged' variant, currently not obtainable per a tester; (c) reusing another free project's signed loader, if its license and signing permit; (d) SIP/AMFI off, for the developer's own machine only, never for users.
      effect: A working path off Rosetta before macOS 28 (fall 2027), without guessing at Apple's games subset. | cost: S now; L when building | risk: Apple may keep the entitlement paid-only or revoke third-party use. D3DMetal will not exist on arm64 unless Apple ships it, so DX12/SM6 games could have no free arm64 renderer in 2027. | evidence: F6, F7, F8, F9, F11, F12, F13, F14, F15, F21
  - [A8] Keep the gaming Mac on macOS 27, which has full Rosetta, until an arm64 stack runs God of War. Do not upgrade to the macOS 28 betas (June 2027) on the gaming machine.
      effect: The x86_64 Wine + DXMT/D3DMetal stack keeps working through the 12-month window. | cost: S (none) | risk: Security updates for macOS 27 eventually end; the subset may or may not cover Wine anyway. | evidence: F1, F2, F3
  - [A9] Stop investing in: (1) the WineHQ 11.15 + Apple non-native-code-region D3DMetal port (runners/d3dmetal-winehq-11.15), now superseded by CodeWeavers' source; (2) D3DM_* env bisection for sparkles; (3) the MoltenVK + DXVK-macOS 1.10 route; (4) new per-hash binary detours; (5) any assumption of 32-bit bottles; keep 32-bit games in 64-bit WoW64 prefixes.
      effect: Frees effort for A1/A3/A5/A6. Every remaining path is one that survives the move off Rosetta or is fixable in open source. | cost: S | risk: Low; old runners stay on disk as fallbacks. | evidence: F15, F25, F28, F30, F5, F32
Unknowns:
  - Whether Apple's macOS 28 Rosetta 'older, unmaintained games' subset will cover Wine-based launchers (CrossOver, GPTK eval environment, our runner), and by what mechanism (allowlist, framework, per-app).
  - Whether Apple will ship an arm64/ARM64EC D3DMetal. CodeWeavers says D3D12 is 'coming soon' for ARM64 without saying whether that means D3DMetal or its own layer.
  - Whether the free-account com.apple.developer.cross-architecture-support-unmanaged entitlement can actually be obtained (one free-account tester was blocked in Sept 2026), and whether a signed, entitled Wine loader from another free project (Highball) may legally and technically be reused by NotProton.
  - When Brendan Shanks's macOS ARM64 Wine merge requests land upstream, and whether CodeWeavers publishes its FEX fork source (FEX is MIT, so publication is not required).
  - Exact content of the CodeWeavers blog posts of 2026-06-11 and 2026-07-31, which Cloudflare blocked; I used secondary summaries and Shanks's wine-devel post.
  - Whether DXMT runs unmodified on the cxwine-25.1 engine through CodeWeavers' d3dmetal.c macdrv_functions table (slot 0 signature, extra slots).
  - Whether DXVK 3.x on KosmicKrisp can run God of War (stream output and transform feedback gaps) and whether the sparkles appear there.
  - Root cause of the God of War white sparkles: shared by DXMT and D3DMetal, not yet localized to a pass.
  - DXMT 1.0 date and when its D3D12 path will accept DXIL/SM6 shaders.
  - Whether any Valve or Epic Mac compatibility-layer plans exist that are not public.
Skeptic says missing:
  - The plan misses a free CPU and frame-pacing lever already in the current engine. The CX 25.1 tree has CodeWeavers' Mach-semaphore msync (scratch/winecx/dlls/ntdll/unix/msync.c:421-427 and server/msync.c:432, enabled only when WINEMSYNC=1), but every God of War run shows 'sync: WINEMSYNC=0 from carried-over' (notproton-run.log lines 303/371/462). compat_run.sh:964 defaults it to 0, a leftover from the WineHQ 11.15 era, which has no msync. A/B test WINEMSYNC=1 against D3DMetal's 230-290% CPU and frametime variance before any engine change.
  - The plan overstates what DXVK-on-KosmicKrisp can tell us about the sparkles. Prior evidence already places white dots under three independent Mac stacks: DXMT (highball-db#46), D3DMetal (YouTube 2025-09-08) and DXVK/MoltenVK (MacGamingDB). None of the 27 comments on Proton#5511 (Linux) mentions them. That points to a shared Apple-GPU or Metal shader-compiler numeric cause, or a shared Mac Wine/Rosetta path, not one translation layer. KosmicKrisp also compiles through Apple's Metal backend, so it cannot separate a 'translation layer' cause from a 'Metal/Apple GPU' cause. Better discriminators: a Metal GPU capture with pixel history on one dot (DXMT_CAPTURE_FRAME / DXMT_CAPTURE_EXECUTABLE exist in DXMT main), and a DXMT build with UseFastMath disabled (src/airconv/nt/dxbc_converter_base.cpp:2938-2959).
  - ROSETTA_ADVERTISE_AVX=1 is exported by default (compat_run.sh:46). It changes the game's CPU code paths under both renderers, and no spec treats it as a sparkle variable. One run with it set to 0 would rule it out. The prior is low, because the 2025 D3DMetal white-dot report probably ran without AVX advertising [unk].
  - The bet names no DXMT-side tools for FPS consistency or image quality, though they exist in DXMT main. They are d3d11.preferredMaxFrameRate (frame cap/pacing), MetalFX spatial upscaling (DXMT_METALFX_SPATIAL_SWAPCHAIN, d3d11.metalSpatialUpscaleFactor), DLSS-to-MetalFX via DXMT_ENABLE_NVEXT with customVendorId removed, and a persistent shader cache (DXMT_SHADER_CACHE_PATH). The bet also lacks a measurement method (Metal HUD frametimes) for comparing engines.
  - The GPTK licence was misread as banning redistribution. §2A(iii) and §1C permit non-commercial distribution of the redistributables, but use is limited to developing, testing or evaluating games, and modification is banned. That changes the risk calculation for the planned 'user imports D3DMetal' design and should be stated precisely.
  - Apple's own GPTK evaluation environment is x86_64 and Rosetta-based (gptk4-readme.txt:46,73; all redist binaries x86_64). Apple must either exempt it from the macOS 28 Rosetta cutback or ship an arm64 D3DMetal. CodeWeavers' wording 'No D3DMetal in this build' suggests one may come. The watch list should include GPTK 5 at WWDC 2027 [unk].
  - The 25.1 to 26.3 move is ready to start and the plan does not say so. crossover-sources-26.3.0.tar.gz is published (media.codeweavers.com, Last-Modified 2026-07-21, HTTP 200). dappermint/winecx has a crossover-26.3.0 branch (2026-08-12), a wine1119 branch (2026-10-09) and arm64/arm64-1117 branches, including 'winemac.drv: build the d3dmetal hooks on arm64 as well' (2026-08-26).
  - The 'upstream FEX has no macOS plans' signal is stale. It comes from one maintainer comment of 2025-11-13 on FEX#5046, before CodeWeavers shipped its Mac FEX fork (July 2026). Treat it as dated, not current.
  - The plan does not compare DXMT's release cadence with the user's pinned version. The game runs DXMT 0.80, which is 5.5 months and many fixes behind main, for example 3bcaf16b9, which adds a texel-buffer out-of-bounds check (a possible source of garbage values or NaN sparkles [inf]). A pinned main-branch build path should be part of the 'DXMT default' bet.
  - The 'no Valve Mac layer' finding holds. Proton PR #10087 (natbro, open 2026-08-23) only adds building Proton on an Apple Silicon host via Docker/Rosetta; it does not run games on macOS. It was not cited, and should be noted as not counter-evidence.