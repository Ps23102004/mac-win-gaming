# CodeWeavers Wine 25.1 + GPTK 4 D3DMetal bring-up (God of War 1593500), 2026-10-10

Result: game launches, runs >5 min stable (~285% CPU, 2 GB), no crash/hang. Visual check pending (screen was locked).

Fixes, in the order they were needed:
1. winegstreamer built (enable_winegstreamer=yes) AND all 602 builtin DLLs copied into the prefix
   (CW loader only finds builtins that exist in the prefix; old prefix predated them).
2. lsteamclient.dll/.so copied into runner lib/wine/{x86_64-windows,i386-windows,x86_64-unix}; patched ntdll staged in bridge/wine/cxwine-25.1.
3. WINEDLLOVERRIDES=ir50_32,winegstreamer=d (Indeo probe asserts; no GStreamer unix lib).
4. Prefix Windows version -> win10 (CW default is XP): `wine reg add HKCU\Software\Wine /v Version /d win10`.
5. winecoreaudio.drv patch: unix_get_endpoint_ids returns no capture endpoints unless WINE_COREAUDIO_CAPTURE
   set. Capture AudioUnit query blocks forever in coreaudiod HAL (no mic permission) -> main thread hung.
6. ROOT CAUSE of the D3DMetal NULL call (WineMonitor::QueryDescription / Init): GPTK ships d3d10/d3d11/d3d12/dxgi/nvngx
   .so as ONE image with shared statics. Separate copies => only dxgi's copy initialised its Win32 dispatch.
   Fix: hard-link them all to d3d11.so (`ln d3d11.so dxgi.so` ...). Also D3DM_WINE_UNIX_CALL=1 in the profile.
7. Debug aid left in ntdll.so (signal_x86_64.c): "NULLCALL" stack+dladdr dump on RIP==0 (stderr).
Gotchas: Steam restart reinstalls stock notproton-free/run (re-copy src/engine/dylib/feats/compat_run.sh after Steam is up);
stale `run waitforexitandrun` shell / osascript alert holding .notproton-prefix.lock => kill them (AppError_16).
Profile: ~/Library/Application Support/notproton/profiles/1593500.env (WINEDEBUG there is verbose; trim for play).

## Sparkle investigation (2026-10-10, workflow wf_4fb2b349-7cb)
Brightness fixed by user. Sparkles remain on D3DMetal, so the cause is shared with DXMT (not DXMT-specific).
D3DMetal 4.0b2 facts (from disassembly, verified by skeptics where noted):
- No env knob for fast-math or sampler border colour. Wine shader code is not in the D3DMetal render path.
- Already ON by default for GoW: SAMPLE_NAN_TO_ZERO, BOUNDS_CHECK, FLUSH_POS_INF_TO_NAN, LOD_BIAS, POSITION_INVARIANCE.
- GoW.exe has no app profile (falls to _UnknownApp): render-to-render UAV barriers IGNORED (+0x20=1), fragment-colour NaN flush OFF (+0x28=0).
- Levers: D3DM_IGNORE_D3D11_RENDER_BARRIERS=0, D3DM_FORCE_RTZ_TEXWRITE=1, D3DM_EXE_OVERRIDE=SWORN.exe (turns the NaN flush on;
  also sets engine id 2, whose only effect is IUnknown identity in D3D11Device::AsInterface). Compiler knobs are part of the shader-cache key.
- Game settings that can create/spread dots: ReflectionQuality, OcclusionQuality, MotionBlur, FilmGrain, RenderScale (85 = temporal upscale).
  TAA/bloom/MSAA have no switch. HDR is on (no tone mapping) and makes stray dots more visible.
- Unverified (not refuted): all of the above; no candidate was proven. Skeptics rejected only the *wording* of 6 candidates.
Kit: tools/sparkle-ab.sh (status|base|d3dm|game|all|toggle NAME on|off|restore). Currently `all` is applied.
Protocol: play the same low-light spot. Sparkles gone -> bisect with `toggle`. Still there -> `toggle hdr off`, then GPU capture
(MTL_CAPTURE_ENABLED=1, Xcode pixel history on one dot) to find the pass.
Persistence fix: Steam restart reinstalled the stock `run` because /Applications/Steam.app/Contents/MacOS/notproton.dylib embeds
compat_run.sh. Rebuilt (`make dylib` in src/engine) and deployed; stock copy in backups/notproton.dylib.stock-20261010.

## 2026-10-10 later: layout + performance
- Runner GPTK files now Apple's exact layout: six .so are symlinks to ../../external/libd3dshared.dylib
  (bytes verified identical before the switch; backup in backups/gptk-layout-before/). GoW boots on it, no crash in 100 s.
- Profile now has WINEMSYNC=1 and D3DM_MAX_FPS=72 (user: much smoother, fewer hitches, lower heat).
- Sparkles still present on D3DMetal and DXMT. Atmosphere Low test: no change (reverted to Original).
- Epic Games Launcher on macOS only lists Mac titles; Windows builds of Spider-Man Remastered and Hogwarts Legacy
  are not available through it. Steam (NotProton) is the route.
- ZX20 SSD: 272 GB free. Hogwarts Legacy needs a Steam library folder on ZX20 (Steam > Settings > Storage).

## Epic Games Launcher (Windows) in its own bottle — 2026-10-10
Bottle: ~/Library/Application Support/notproton/epic (pfx/, runner/ = APFS clone of the cxwine runner, wenv.sh, run-epic.sh). D: -> /Volumes/ZX20.
Why Epic's Mac app is useless here: it only lists Mac builds; Windows Spider-Man Remastered / Hogwarts Legacy need the Windows launcher.
Fixes needed, in order:
1. Epic MSI hangs in WiX custom action (needs 32-bit syswow64\msiexec.exe, which our prefixes lack AND the 32-bit helper then
   crashes under wow64). Workaround: extract files from the MSI (msiexec /a), copy to C:\Program Files (x86)\Epic Games, run the exe;
   the launcher self-updates.
2. Wine build had NO TLS and NO FreeType (configure had --without-freetype, no GnuTLS) => no HTTPS for any Windows program.
   Reconfigured with GNUTLS/FREETYPE against the x86_64 dylibs bundled in the WineHQ runner (copied to runner lib/x64deps;
   libintl needed libiconv). Rebuilt bcrypt/secur32/crypt32/dwrite/win32u unix libs and installed them in the main runner too
   (backups/cxwine-unix-before-tls). include/config.h needed SONAME_LIBGNUTLS/FREETYPE fixed by hand after configure.
   DYLD_FALLBACK_LIBRARY_PATH=$CX_ROOT/lib/x64deps must be set for dlopen("libgnutls.dylib") — NOT yet added to compat_run.sh.
3. Crash: launcher calls ntdll!RtlAreLongPathsEnabled (missing in CW 25.1). Added (spec/patches/0004-...). Only in the Epic clone's
   ntdll.dll: the main runner's ntdll.dll is detour-patched for the Steam bridge and was NOT replaced.
4. Do not pass -opengl: the launcher then calls wglGetProcAddress("glCreateShader") -> NULL -> crash. Plain launch + wined3d works.
5. EpicOnlineServicesInstaller.exe crashes (div by zero) during self-update; kill it, the launcher continues.
Open: sign-in (user), downloads, whether games launch from Epic under D3DMetal; EOS online login.

## 2026-10-10 evening: Epic + Spider-Man + GoW on SSD
- 32-bit Wine processes were broken in our build: HOST_ARCH detected as aarch64 (no --host), so the loader was built PIE and its
  8 GB low-memory reserve floated; 32-bit EXEs at 0x400000 failed to map. Fix: configure with --host=x86_64-apple-darwin
  --build=x86_64-apple-darwin (loader now -no_pie, WINE_RESERVE at 0x1000). Only the Epic clone runner has the new loader so far.
- Epic Online Services installs once 32-bit works + Wine fonts (share/wine/fonts from the WineHQ runner) + Wine Mono 9.4.0 (its
  installer uses .NET custom actions). Launcher runs with EOS; keep mscoree enabled in the Epic bottle.
- Legendary (GPL) handles Epic downloads/launch; login imported from the EGL prefix (Config/WindowsEditor symlinked as Config/Windows).
  Spider-Man Remastered -> epic/games/ (Mac); Hogwarts Legacy -> /Volumes/ZX20/EpicGames (needs --skip-sdl).
- Spider-Man Remastered fixes (patches 0005, 0006 + env): wintypes ApiInformation.Is*Present must return FALSE not E_NOTIMPL;
  combase ensure_mta must create an implicit MTA; DXGI adapter must match the registry GPU (D3DM_VENDOR_ID=0x106b
  D3DM_DEVICE_ID=0x03f1 D3DM_DEVICE_DESCRIPTION="Apple M3 Pro") or the game says "Unable to find active GPU". D3D12 via D3DMetal
  probes at FL 12_2 / DXR 1.1 / SM 6.6; D3DM_WINE_UNIX_CALL is no longer needed with Apple's symlink layout.
- God of War files moved to /Volumes/ZX20/SteamGames/GodOfWar (exFAT); steamapps/common/GodOfWar is a symlink. Prefix + saves stay
  on the Mac. Original kept as common/GodOfWar.moved-to-ssd until a launch from the SSD is confirmed.
