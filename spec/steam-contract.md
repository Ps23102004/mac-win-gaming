# Steam contract (how native macOS Steam is made to run Windows games)

Status tags: [obs] observed on this machine or in source, [inf] inferred, [unk] unknown.

## Injection
- [obs] `/Applications/Steam.app/Contents/Info.plist` gets `LSEnvironment.DYLD_INSERT_LIBRARIES = /Applications/Steam.app/Contents/MacOS/notproton.dylib`; Steam.app is re-signed ad hoc so dyld honors it (`app/Sources/NotProtonApp/Model/SteamInstaller.swift`, `SteamBundle.swift`).
- [obs] Valve's untouched launcher package is kept at `re/artifacts/valve-original-appdmg_osx.zip` for restore.
- [obs] Optional: `BootStrapperInhibitUpdateOnLaunch=enable` in `~/Library/Application Support/Steam/steam.cfg` blocks client self-update. Our default: off.

## Hooks (dylib/hooks, dylib/feats)
- [obs] 18 targets in `steamclient.dylib` / `steamui.dylib`, resolved by string/call anchors first, byte pattern fallback (`dylib/resolver`). Key ones: `CCompatManager::Init`, `CCompatManager::BIsCompatibilityToolEnabled`, launch builder, shortcut/icon, web UI.
- [obs] 2026-10-08: installed client resolves 18/18 against `signatures/macos.arm64/1788400362.json` (`out/anchorcheck`). Newer DBs' anchors also resolve. Check: `make -s out/anchorcheck && out/anchorcheck signatures/macos.arm64/*.json`.

## Compat tool registration (dylib/feats/compat.c)
- [obs] Writes `~/Library/Application Support/Steam/compatibilitytools.d/<tool>/` with `compatibilitytool.vdf` (`from_oslist windows`, `to_oslist macos`), `toolmanifest.vdf`, `run`.
- [obs] Tool name must contain "proton" or Steam Cloud skips the game.
- [obs] Steam then passes `STEAM_COMPAT_*` env and `waitforexitandrun`.

## Launch (dylib/feats/compat_run.sh)
- [obs] Prefix per game: `steamapps/compatdata/<appid>/pfx`; library mapped to drive S:.
- [obs] Game starts via `steam.exe` (Proton 9 steam_helper port) with `WINEDLLOVERRIDES=steamclient=n;steamclient64=n;lsteamclient=b`.
- [obs] `D3DM_*`, `DXMT_*`, `DXVK_*` env passed through.

## Steamworks bridge
- [obs] `lsteamclient` (Steamworks SDK licence) built locally via `make bridge` against Wine 11.15; ntdll gets a detour so the bridge loads (`ntdll-patch/`).

## Known gaps to verify in Phase 2
- [unk] VAC: unsupported.
- [unk] D3DMetal on WineHQ 11.15 with the DXMT `macdrv_functions` export (`winemac-patch/`); Maxyme fork did it on wine-crossover 8 via overlay-shim.
- [unk] msync: absent in WineHQ builds.
