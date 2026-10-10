# 2026-10-09 — first Windows game running on the free engine

God of War (Steam 1593500) runs through native macOS Steam on WineHQ 11.15 + DXMT 0.80, no CrossOver.
Evidence: docs/2026-10-09-god-of-war-first-boot.png (calibration screen), docs/2026-10-09-god-of-war-menu-hud.png (main menu with cloud save, Metal HUD 28 fps at 3008x1692, GPU 42 ms).

## Fixed today
- D3DMetal variant faults in libsystem_pthread on stock WineHQ (both FH5 and GoW): now opt-in (NOTPROTON_ALLOW_D3DMETAL=1). Default backend DXMT.
- Cloud saves: WineHQ named the Windows user after the Unix login, so the game wrote a fresh profile and ignored the Steam Cloud save in users/steamuser. compat_run exports USER=steamuser for free builds (Wine reads USER first, dlls/ntdll/unix/loader.c set_home_dir). Verified: menu shows CONTINUE / NEW GAME+.
- Per-game profiles: ~/Library/Application Support/notproton/profiles/<appid>.env + default.env, KEY=VALUE, applied only when unset.
- GoW/default profile: DXMT_CONFIG=dxgi.forceSDR=1;d3d11.preferredMaxFrameRate=60. Without forceSDR DXMT reports the XDR display as 10-bit HDR (dxgi_output.cpp:592), the likely "too dark" cause.
- Steam AppError_16 after a force-killed game: Steam waits on the dead process; restart Steam.

## Left for the user (in-game, one time)
Display: Borderless, Output Resolution 1920x1080 (or lower), FSR 2.0 Off, Film Grain 0, Motion Blur 0, VSync On. Then Steam > GoW > Properties > Compatibility > MetalFX Upscaling 1.5x (2x if 1504x846). DXMT MetalFX multiplies the layer scale (dxmt_presenter.cpp:21), so the game must render below the display size.

## Open
- Forza Horizon 5: illegal instruction in game code under Rosetta, unplayable on CrossOver too (AppleGamingWiki). Uninstall pending (Steam dialog needs a click).
- The fresh users/parthsingh/Saved Games/God of War save (20 min played today) is kept; steamuser is now the active profile.

## MetalFX 1080p to 4K (profile set, not visually verified)
- Profile: d3d11.metalSpatialUpscaleFactor=2 + DXMT_METALFX_SPATIAL_SWAPCHAIN=1. Presenter multiplies the layer scale (dxmt_presenter.cpp:21), so the drawable becomes 2x the window size.
- To use it: in-game Output 1920x1080, then Steam Properties must not override. Brightness check still pending: the window did not come to front during the test.
