<!-- workflow wf_1f2a9d3f-60c, adversarially verified: 70 claims ok, 8 corrected -->

# Launch chain: `dylib/feats/compat_run.sh`

Scope: `src/engine`, branch `free-engine`, HEAD fa62e6d. `cr:N` means `dylib/feats/compat_run.sh:N`. Swift files are under `app/Sources/NotProtonApp/`. `app/.../Resources/payload/run` is byte-identical to compat_run.sh [obs].

## 1. How Steam reaches the script
- **Shell wrapping.** The command is re-wrapped only when it runs a `compatibilitytools.d/notproton*` `/run` (`np_compat_runs_tool`, dylib/feats/compat.c:589-603). It goes through `/bin/sh -c`, or through `'$STEAM_GAME_LAUNCH_SHELL' 'cmd'` when that variable is set (dylib/hooks/hook_launch.c:37-71; cr:8-11) [obs].
- **Script install.** RUN_SCRIPT is compiled into the dylib (compat.c:56). `np_init` calls `np_compat_ensure_tool_manifest` (dylib/core/loader.c:263) [obs].
  - `compatibilitytool.vdf`, `run`, `flavor` and `build` are rewritten on each start.
  - `toolmanifest.vdf` (`/run %verb%`) is written only if it is missing (compat.c:31-36, 437-483).
  - Any `notproton*` folder that is not listed is removed (compat.c:531-561) [obs].
- **Tool list.** Read from `~/Library/Application Support/notproton/tools`. Each line is `name\tbuild\tfex|rosetta\tdisplay`, and the name must start with `notproton` (compat.c:322-353, 423) [obs].

## 2. Inputs
- **Verbs:**
  - `getcompatpath` prints the compat data path and exits (cr:13-18).
  - `waitforexitandrun` is the only foreground route (cr:1117-1120).
  - `runinprefix` runs on the raw loader (cr:1128-1131).
  - Any other verb runs `steam.exe` as a helper (cr:1132-1139) [obs].
- **Steam environment:**
  - Trailing slashes are stripped from the install path (cr:94-100).
  - App ID is taken from `STEAM_COMPAT_APP_ID`, then `SteamAppId`, then the compatdata basename. A value of 0 or empty falls through; a non-numeric value becomes 0 (cr:102-105).
  - `SteamAppId` and `SteamGameId` are set, if unset, only for `waitforexitandrun` (cr:112-117).
  - `STEAM_COMPAT_LIBRARY_PATHS` is used for drive S: (cr:837).
  - Inside the bridge block, `STEAM_COMPAT_CLIENT_INSTALL_PATH` defaults to `Steam.AppBundle/Steam/Contents/MacOS` (cr:1097-1101) [obs].
- **Tool settings:**
  - `NOTPROTON_RETINA` (cr:440-444)
  - `NOTPROTON_RAW_CONTROLLERS` (cr:423, 482)
  - `WINEMSYNC`: carried over from `notproton-msync`, default 0, saved back (cr:886-895)
  - `NOTPROTON_HIDE_LAUNCHER_TILE` (cr:1261)
  - `WINEDEBUG`, default `err+all,fixme-all` (cr:1109) [obs]
- **Tool folder.** `flavor` and `build` are read, and `build` is limited to `[A-Za-z0-9.-]` (cr:27-34). `CX_ROOT=.../notproton/runners/crossover-$build/CrossOver` (cr:38) [obs].

## 3. Runner selection
- **Loader.** The arm64 loader (`aarch64-unix/wine.app` plus `wineserver-arm64`) is used unless flavor is `rosetta` or either file is not executable. The fallback is `x86_64-unix/wine` plus `wineserver` or `wineserver-x86` (cr:45-54) [obs].
- **Paths.** `WINEDLLPATH` gets `x86_64-windows:$wine_unix` in front of any existing value, and `PATH` gets `$CX_ROOT/bin` in front (cr:62-63) [obs].
- **Hard stop.** The script aborts if `build` is empty or `lib/wine` is missing (cr:493-498) [obs].
- **`verify_runner`.** It only logs (cr:922-945). It checks two things:
  - each arch's ntdll matches `bridge/wine/$build/<arch>/ntdll.dll`;
  - `lsteamclient.dll` exists for i386 and x86_64, and `lsteamclient.so` exists in the unix folder [obs].

## 4. Prefix (cr:882-918)
Steps run in this order:
1. `WINEPREFIX=$STEAM_COMPAT_DATA_PATH/pfx`.
2. Take lock fd 8 on `.notproton-prefix.lock`. Abort if it is busy or if any `pfx.replaced.*` exists (cr:784-801).
3. Record msync.
4. `refuse_other_build` (cr:163-205).
5. `refuse_foreign_prefix`: PE machine aa64 or 8664 versus the loader (cr:119-161).
6. Claim the prefix (cr:207-212).
7. `wineserver -k`.
8. Seed, lay out the profile, map S:, import `.reg` settings, then map S: again.

Details:
- **Template:**
  - Used only for a bare prefix (cr:674-707, 726).
  - The cache is `<compatdata>/notproton-template/crossover-$build-<unixdir>`, locked with non-blocking fd 9 on `.notproton-template.lock` (cr:732-750).
  - It is rebuilt when `ready` differs from the identity: `stat` of CX_ROOT plus sha256 of the run script, loader, wineserver, wine.inf, ntdll and lsteamclient (cr:709-719, 762-775).
  - It is built with `wineboot --init` in a clean environment in `pfx.building.$$`, then renamed (cr:506-515, 567-601).
  - Seeding uses `cp -c -R` only when the template and prefix share an APFS volume, otherwise `cp -R`. The result is then hard-linked into the prefix (cr:557-564, 603-672) [obs].
- **Migration.** Creates `steamuser` folders, merges and aliases `Local Settings/Application Data`, `Application Data` and `My Documents`, and links `crossover` to `steamuser` (cr:214-373). A failure raises an alert and exits (cr:906-909) [obs].
- **Settings.** One `.reg` import (cr:411-491) [obs]:
  - AeDebug Auto=0;
  - ShowCrashDialog=0;
  - RetinaMode;
  - the `steam://` handler;
  - WineBus Hidraw=0 for Steam-Input IDs plus 057e/2006, 2007 and 2009.

## 5. Drive S:
S: points at the longest library path that contains the install path. If its real path is named `steamapps` and the parent is writable and on the same volume, S: points at the parent. The target is recorded in `notproton-game-drive`, and a foreign link is left alone. A change restarts wineserver, and S: is unmapped when no library matches (cr:803-880) [obs].

## 6. Bridge (cr:920-1107)
- **Steam folder.** `steamclient64.dll`, `steamclient.dll`, `tier0_s64.dll`, `vstdlib_s64.dll`, `lsteamclient.dll`, `lsteamclient.so` (from `bridge/<unixdir>/`) and `steam.exe` go into `pfx/.../Steam`.
  - When the prefix is on a different APFS volume, the files are cloned from the cache at `<compatdata>/notproton-template/bridge`.
  - A missing source is only logged. A failed copy is fatal.
  - Any other dll, so or exe in that folder is pruned (cr:1012-1086) [obs].
- **Other placements:**
  - `syswow64/lsteamclient.dll`, fatal on failure;
  - `syswow64/Steam.dll`;
  - `winemetal.dll` into system32 and syswow64;
  - `legacycompat/` into the client folder (cr:946-1010, 1088-1102) [obs].
- **DLL settings.** The prefix's Steam folder is put first in `WINEDLLPATH`, and `steamclient=n;steamclient64=n;lsteamclient=b` is appended to `WINEDLLOVERRIDES` (cr:1094-1096) [obs].

## 7. Foreground launch
- **Unlock.** fd 8 is closed and the EXIT trap cleared before the verb branch (cr:1110-1111).
- **Bundle.** `notproton/launchers/<appid>/<name>.app`.
  - Old `.app` folders are removed first.
  - Info.plist is written.
  - The icon comes from a client .ico fetched with curl from steamstatic, librarycache art or the exe, and is converted with iconmaker (cr:1143-1283).
- **Game Mode.** The loader is hard-linked or copied into `Contents/MacOS/wine`, and the siblings in `$wine_unix` are symlinked beside it (cr:1285-1300).
- **`launcher` script** (cr:1302-1320):
  - logs to `notproton-wine.log`;
  - sets `DYLD_INSERT_LIBRARIES` only if `STEAM_DYLD_INSERT_LIBRARIES` is set, prepending the shim if it exists;
  - changes to `NOTPROTON_GAME_CWD`;
  - runs the loader.
- **`open -n -W -a`** (cr:1382-1407):
  - `--env` for `CX_ROOT`, `CX_HOME`, `WINESERVER`, `WINEDLLPATH`, `WINEDLLOVERRIDES`, `WINEMSYNC`, `WINEPREFIX`, `WINEDEBUG`, `PATH`, `STEAM_COMPAT_{DATA,INSTALL,CLIENT_INSTALL}_PATH`, `STEAM_COMPAT_APP_ID`, `STEAM_DYLD_INSERT_LIBRARIES` and `NOTPROTON_GAME_CWD`;
  - pass-through for `Steam[A-Za-z0-9]*`, `CX_APPLEGPTK_LIBD3DSHARED_PATH`, and the `CX_GRAPHICS`, `D3DM_`, `DXMT_`, `DXVK_`, `MTL_` and `ROSETTA_` prefixes;
  - `--args steam.exe <target and args>`.
  - Other variables (SDL_*, LANG) likely do not reach Wine [unk].

## 8. Exit and watchdog
- **Game detection.** Once per loop, lsof checks `/tmp/.wine-$uid/server-<hexdev>-<hexino>`. A game counts as running when a process's args match `^[A-Za-z]:\` and it is not a Wine helper (cr:531-537, 1322-1338).
- **Bundle exits.** The status is logged. If it is 128 or less, the script waits for 10 idle ticks, at most 300 ticks (cr:1340-1349, 1419-1425).
- **Game gone.** If a game was seen and then 10 idle ticks pass, the session ends with status 0 (cr:1427-1429).
- **TERM, INT or HUP.** Runs `wineserver -k/-w`, sends `kill -9` to survivors and kills `open` (cr:1351-1374).
- **Every exit.** The prefix is killed, then `exit $status` (cr:1433-1436) [obs].

## 9. Logs
- **`<compatdata>/<appid>/notproton-run.log`.** Truncated once it passes 256 KiB, and records `aborted during <stage>` on an early exit (cr:65-92).
- **`launchers/<appid>/notproton-wine.log`** (cr:1305-1306).
- **`~/Library/Application Support/notproton/notproton.log`** (dylib/util/log.c:75-82; dylib/util/file.c:59-65) [obs].

## 10. Free engine vs CrossOver
The script has no free-engine branch (grep finds only a DXMT comment at cr:960). The free-engine commits change only the `tool_name` wording and add `install_runner_builtins` (cr:129-135, 959-977, 1093; `git diff caeb7ff HEAD`) [obs].

1. **No compatibility tool is registered.**
   - The free `RunnerBuild` has no `tools:` (SupportedRunner.swift:202-216), so it defaults to `[]` (:31).
   - `SupportedRunners.tools` emits only `build.tools` (:88-108), and the `CompatToolList` file is built from that (Model/RunnerStore.swift:91-108, 135-149).
   - So there is no tools line and no tool folder.
   - The base 599ebf6 had no `tools` field (`git show 599ebf6:...SupportedRunner.swift`).
   - [obs code; inf effect]
2. **The x86_64 Rosetta loader is used.** The archive is `osx64` (FreeEngine.swift:42), the build pins only x86_64 and i386 ntdll, and flavor is nil (SupportedRunner.swift:205-214). See cr:45-53 [inf].
3. **No D3DMetal.**
   - `CX_APPLEGPTK_LIBD3DSHARED_PATH` is set only if `lib64/apple_gptk/.../libd3dshared.dylib` exists (cr:40-43). It is expected to be absent here [inf].
   - The DXMT d3d10core, d3d11, dxgi and winemetal files replace Wine's own in `lib/wine` (FreeEngine.swift:55-65, 162-175) [obs].
   - No override is needed for them [inf]. D3D12 [unk].
4. **`winemetal.dll` is copied** into system32 and syswow64 when the runner has it (cr:962-977) [obs].
5. **`WINEMSYNC`** defaults to 0 and is forwarded (cr:893, 1394). WineHQ support is [unk] (spec/steam-contract.md:30).
6. **Template key.** The formula is `crossover-$build-${wine_unix##*/}` (cr:504) [obs], giving `crossover-winehq-11.15-x86_64-unix` [inf].
7. **Patched ntdll.**
   - Pinned at NtdllPatcher.swift:255-287 [obs].
   - Compared, log-only, at cr:927-936 [obs].
8. **Unhardened loader.**
   - The entitlement step runs only for hardened loaders (RunnerPatcher.swift:80, 147, 245-256) [obs].
   - Because the loader is x86_64, injected dylibs need x86_64 slices [inf].
9. **App side.**
   - The license check is not called for free builds (RunnerSetup.swift:38, 71).
   - The free engine sorts ahead of installs that tie on manual and usable status (CrossOverSource.swift:117-124).
   - The download goes to `notproton/engines/WineHQ 11.15.app` (SupportPaths.swift:28; FreeEngine.swift:45, 76-78) [obs].
10. **Prefixes from FEX or another build are refused** (cr:151-161, 187-205) [obs].

## 11. Likely first-run failures
1. **No tool in Steam** (item 10.1). The `tools` file has no line for `winehq-11.15` [inf].
2. **Runner not set up:** `is not set up` (cr:495).
3. **Loader problem:** `bundle exited status=` (cr:1421) or `loader staging failed` (cr:1299).
4. **Bridge drift:** see cr:924, 932, 934, 943 and 1066.
5. **Prefix refused:** cr:200 or cr:158.
6. **wineboot fails:** cr:581 or 589, then `prefix settings import exited status=` (cr:490).
7. **DXMT fails:** `installed x86_64-windows/winemetal.dll into the prefix` appears only when the file was copied (cr:972). Also check `FreeEngine.hasRenderer` (FreeEngine.swift:88-92).
8. **Session ends early or hangs:** cr:1428, 1348 or 1358.

## Unverifiable (open)
- `open -n -W -a` does not pass the caller's environment, so SDL_*, LANG and other variables not on the list never reach Wine. This is macOS runtime behaviour that the source cannot show. Note that SDL_GAMECONTROLLER_IGNORE_DEVICES* is still used by the script itself (cr:424-425).
- WineHQ 11.15 has no msync (spec/steam-contract.md:30 marks this [unk]).
- D3D12 has no working path on the free engine. DXMT 0.80 ships only D3D10/11 and DXGI (FreeEngine.swift:55-65); a Wine vkd3d/MoltenVK path was not checked.
- The installed free runner has no aarch64-unix/wine.app and no lib64/apple_gptk. The on-disk runner was not inspected.
- The overlay dylibs need x86_64 slices. This follows from the x86_64 loader, not from RunnerPatcher's hardening skip.
- First-run symptom list in section 11, item 1 (no `handed to` line, no notproton-run.log): inferred from the absence of a tool and not observed.
