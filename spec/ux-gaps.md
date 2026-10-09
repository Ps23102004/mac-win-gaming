<!-- workflow wf_1f2a9d3f-60c, adversarially verified: 48 claims ok, 13 corrected -->

# Free-engine audit: NotProton app and dylib against the one-click bar (verified)

Paths are relative to `src/engine/`. Paths starting `spec/` or `re/` are relative to `mac-win-gaming/`.

**Bottom line: the free engine never registers a Steam compatibility tool, so nothing after setup works until that is fixed.** The second priority is a single "Set it up" button, built on the existing install path.

## 1. The free engine registers no compatibility tool (blocker)
- [obs] The `winehq-11.15` build has no `tools:` argument, so it gets the default `[]` (`app/Sources/NotProtonApp/Model/SupportedRunner.swift:202-216`, `:31`).
- [obs] The chain from that empty list:
  - The tool list comes from `build.tools` (`SupportedRunner.swift:94-101`).
  - So the `tools` file gets no free row (`Model/RunnerStore.swift:91-93`), and an empty list is never written at all (`RunnerStore.swift:143`).
  - So the dylib registers no free tool (`dylib/feats/compat.c:357-408`, `:792-814`).
- [obs] This is a gap from porting the engine commit. leonseemann's base has no per-build tool list: there are zero `CompatTool(` occurrences in `re/src/fork-leonseemann/app/Sources`, only the single `notproton` name (`re/src/fork-leonseemann/dylib/feats/compat.c:16`).
- [obs] On this machine, `~/Library/Application Support/notproton/tools` and `Steam/compatibilitytools.d` do not exist, and `app.log` reports `runner=not set up`.
- [obs] Names missing from `toolPreference` sort last (`SupportedRunner.swift:73-76`, `:102-107`).
  - Unmapped Windows games run the first listed tool that is registered (`compat.c:822-836`, via `dylib/hooks/hook_compat.c:85`). If CrossOver is also installed, that is the CrossOver tool.
  - The fallback name the UI shows is `g_tools[0]` (`compat.c:817-820`).
- **Fix (`SupportedRunner.swift`):**
  - Add `tools: [CompatTool(name: "notproton-free", flavor: .rosetta, display: "NotProton Free (WineHQ + DXMT)")]`.
  - Put `"notproton-free"` first in `toolPreference`.
  - Keep the name version-free so per-game mappings survive engine updates.
  - The name must start with `notproton` (`compat.c:322-324`), which also satisfies the "proton" rule (`compat.c:15-17`).
  - `rosetta` is one of the two flavors the parser accepts (`compat.c:343`).

## 2. Single-button onboarding (b)
- [obs] `installIntoSteam()` already chains four steps (`app/Sources/NotProtonApp/SystemStatus.swift:421-466`):
  - Steam patch.
  - Tool setup, if the install is free or licensed and no runner exists (`:438`).
  - Valve binaries.
  - `SteamInstaller.finish`.
- [obs] It never downloads the engine. It uses `usableCrossOver` (`:431`), the first usable install (`:135-137`). Discovery sorts the free engine ahead of an auto-found CrossOver but behind a manually added one (`Model/CrossOverSource.swift:117-121`).
- [obs] `installFreeEngine()` (`:370-379`) skips the install lock and the running-game check that `setUpRunner` takes (`:351-353`, `:397-407`). It still replaces the existing clone (`:375`; `Model/RunnerInstaller.swift:28-36`).
- [obs] The UI is built around CrossOver:
  - A "CrossOver" section header and an "Add CrossOver…" footer (`Views/StatusView.swift:344-355`).
  - A red (`.bad`) "Not found" row (`:532-537`).
  - A separate "Free Wine Engine" row (`:539-552`).
  - The user has to close Steam (`:326-331`) and restart it by hand (`SystemStatus.swift:307`, `:392`).
- **Fix:**
  - `SystemStatus.swift`: add `setUpEverything()`. It runs `FreeEngine.install` if `!freeEngineInstalled`, then `installIntoSteam()`, then `NSWorkspace.shared.open(SupportPaths.Steam.app)` if Steam was stopped (`:430`).
  - `StatusView.swift`: when `crossOverRows.allSatisfy { $0.install?.isFree == true }`, show one prominent "Set It Up" row and move the rest into a collapsed "Advanced" section. `CrossOverRow` has no `isFree` member (`Model/CrossOverRow.swift:15-30`), hence `install?.isFree`.
  - Change the CrossOver wording in:
    - `dylib/feats/compat_run.sh:37`, `:172`, `:177`, `:201`, `:496`
    - `dylib/feats/webpatch.c:304`, `:337`
- [obs] License checks are skipped for free builds in `RunnerSetup.swift:38` and `:71`, and in `SystemStatus.swift:32` and `:172`. However, `installIntoSteam` still calls the check for a free install (`SystemStatus.swift:435`); only its result is ignored (`:438`).

## 3. Make the free tool the saved default (a)
- [obs] Steam Play is switched on in memory on every compat query (`compat.c:609-621`, from `hook_compat.c:25` and `:41`).
- [obs] Unmapped Windows-only apps fall back to the first registered listed tool (`hook_compat.c:65-90`, `compat.c:822-836`). Apps with a macOS build are left alone (`compat.c:663-668`).
- [obs] The Steam Play default picker is pre-selected with the fallback name (`webpatch.c:357-365`, `dylib/hooks/hook_webpatch.c:123`).
- [obs] **No global mapping is ever written.** `np_compat_map_tool` is only called from the dropdown handler (`dylib/feats/compatsvc.c:288`).
- [obs] The dylib already holds Steam's `SetCompatToolMapping` and gives appid 0 priority 75 (`compat.c:28`, `:703-721`). `np_compat_chosen_tool(mgr, 0)` already reads the global choice (`compatsvc.c:181`).
- **Fix (`compat.c`, after the registration loop that ends at `:814`):**
  ```c
  if (g_tool_count && !np_compat_chosen_tool(compat_mgr, 0))
      np_compat_map_tool(compat_mgr, 0, g_tools[0].name);
  ```
  - [unk] Whether Steam saves this the same way it saves a dropdown choice.

## 4. Engine updates force a manual prefix rebuild
- [obs] `refuse_other_build` stops the launch with "rebuild the prefix" whenever the recorded build differs from the current one (`compat_run.sh:187-205`; the record is written at `:207-212`).
- [inf] Every future free-engine bump would show this for each game. Only one free build exists today.
- **Fix (`compat_run.sh:199`):** if both builds match `winehq-*`, log it and `return 0`.
  - [obs] Wine re-runs prefix setup by itself when `wine.inf`'s modification time differs from `.update-timestamp` (`scratch/wine/programs/wineboot/wineboot.c:120-129`, `:1678`).

## 5. Per-game profiles (c)
- **Environment:** load profile values after `app_id` is resolved (`compat_run.sh:102-106`) and before the msync block (`:886-895`). Fill only unset variables, so Steam launch options still win.
- **DLL overrides:** prepend to `WINEDLLOVERRIDES` before `:1096`, because the last entry wins (`:1095`).
- **Registry:** add profile lines in `import_prefix_settings` (`:453-464`).
- [obs] **Allowlist gotcha:** only these names reach the game, through `open` (`:1407`):
  - Names matching `:1383`: `CX_APPLEGPTK_LIBD3DSHARED_PATH`, `Steam*`, `CX_GRAPHICS*`, `D3DM_*`, `DXMT_*`, `DXVK_*`, `MTL_*`, `ROSETTA_*`.
  - The explicit `--env` list (`:1388-1403`).
  - [inf] `WINE_*` and `SDL_*` values from a profile would be dropped. **Fix:** add `WINE_|SDL_` to the pattern at `:1383`.
- **Graphics backend:** the panel's dropdown writes `CX_GRAPHICS_BACKEND` (`webpatch.c:186`, `:211-216`).
  - [obs] Neither shipped archive contains that string (`scratch/downloads/wine-devel-11.15-osx64.tar.xz`, `dxmt-v0.80-builtin.tar.gz`).
  - [obs] DXMT's d3d11, dxgi and d3d10core overwrite Wine's built-in DLLs (`Model/FreeEngine.swift:55-65`, `:90`), so DXMT already is the built-in.
  - [inf] No DLL override can choose D3DMetal, DXVK or WineD3D, because none of them ship. Hide the dropdown for the free tool.
- **Toggles:**
  - [obs] Neither archive contains `WINEMSYNC`, `D3DM_ENABLE_METALFX` or "D3DMetal".
  - [inf] So the D3DMetal "DLSS" toggle (`webpatch.c:218`) and the MSync toggle (`:221`) do nothing.
  - [inf] The DXMT "DLSS" toggle (`:219`) likely does nothing either, because nvapi64 and nvngx are left out (`FreeEngine.swift:53-54`).
  - Keep the AVX2 toggle (`:220`).
  - Gate these on `t.strCompatToolName`, which is already available at `webpatch.c:206-207`.
- **Data source:** ship `profiles.tsv` (appid → env / DLL overrides) in the payload, the same way the `tools` list is shipped. Add automatic rules, e.g. the Maxyme fork forces MSync off for 32-bit `PE32` games (`re/src/fork-maxyme-gptk4/dylib/feats/compat_run.sh:323-330`).

## 6. Shader cache and warm-up (d)
- [obs] Neither `app/` nor `dylib/` handles shaders (grep for "shader" is empty).
- [obs] DXMT 0.80 contains `DXMT_SHADER_CACHE`, `DXMT_SHADER_CACHE_PATH`, `DXMT_CONFIG_FILE`, `WMTSetMetalShaderCachePath` and `MTLBinaryArchive_serialize` (`strings` on the extracted `scratch/downloads/dxmt-v0.80-builtin.tar.gz`).
  - [unk] DXMT's default cache location.
  - [unk] Whether DXMT ties the cache to its own version.
- [obs] The launcher bundle ID `com.notproton.launcher.$app_id` stays the same (`compat_run.sh:1272`), even though the bundle is rebuilt each launch (`:1175`).
  - [unk] Whether Metal's driver cache persists per game as a result.
- **Fix (`compat_run.sh`, before `:1383`):**
  ```sh
  export DXMT_SHADER_CACHE_PATH="${DXMT_SHADER_CACHE_PATH:-$STEAM_COMPAT_DATA_PATH/shadercache}"
  ```
  - `DXMT_` already passes the allowlist. [inf] The folder is outside `pfx`, so it should survive prefix rebuilds.
- **Warm-up:** [inf] true pre-compiling isn't practical. What is achievable:
  - Keep the cache across engine bumps (needs item 4).
  - Warn the user that stutter on first launch is expected.
- [obs] The patched `winemac.so` is hash-checked (`FreeEngine.swift:88-105`). Without it, DXMT gets no swapchain and games abort on their first window (`:94-95`).

## 7. Clear diagnostics
- [obs] `steamclient.dylib` hooks are all-or-nothing (`dylib/core/loader.c:191-198`). `steamui.dylib` hooks install partially when some signatures fail (`loader.c:129-135`).
- [obs] Steam UI patches are dropped when a match count changes (`webpatch.c:451-463`).
- [obs] All of this is logged to `~/Library/Application Support/notproton/notproton.log` (`dylib/util/log.c:77`). That file does not exist on this machine.
- [obs] The Swift app reads neither that log nor each game's `notproton-run.log` (`compat_run.sh:66`).
- **Fix:**
  - `StatusSnapshot.capture` (`SystemStatus.swift:29-52`): read the last `signatures X/Y resolved` (`loader.c:188`) and `left unpatched` (`webpatch.c:460`) lines and show a "Steam integration" row.
  - `Views/PrefixesView.swift:161`: add "Open run log" next to "Reveal in Finder".

## 8. "Block Steam client updates" should stay off by default (e)
- [obs] It defaults to off. Only the toggle writes it (`SystemStatus.swift:468-479`), which matches `spec/steam-contract.md:8`. This machine has it on because it was toggled (`app.log:26`).
- [obs] Native hooks are found by string/call anchors first (`spec/steam-contract.md:11-12`).
- [obs] The Steam UI patches work differently:
  - The legacy UI patches are exact string matches with fixed counts (`webpatch.c:269-306`).
  - The newer ones allow renamed minified identifiers (`webpatch.c:8-15`, `:309-339`) but still need the exact surrounding text.
- [unk] Whether a Steam update is more likely to break the Compatibility panel than game launching.
- **Recommendation:**
  - Keep it off and block reactively instead: when item 7 detects resolved < required, show "Steam updated past NotProton" with Update and Block buttons.
  - Soften the warning text at `StatusView.swift:164-168`, `:509` and `:513`.

## 9. Smaller items
- `installFreeEngine` is guarded by `isIdle` rather than `canInstall` (`SystemStatus.swift:371`; compare `:382`).
- `CX_HOME` is exported to the CrossOver folder for every build, free included (`compat_run.sh:23`, `:1390`). [inf] It's harmless, but clear it for free builds.

Not done: no profile format beyond the TSV outline, and no fix was tested, because the audit was read-only.

## Unverifiable (open)
- Whether Steam persists a global (appid 0) mapping set through SetCompatToolMapping the same way it saves a dropdown choice, with no config.vdf editing (item 3 fix); this cannot be settled from static source
- DXMT 0.80's default shader-cache location
- Whether DXMT keys its shader cache to its own version, which decides whether the cache survives DXMT bumps
- Whether Metal's driver shader cache persists per game because the launcher bundle ID com.notproton.launcher.$app_id stays stable while the bundle is rebuilt
- Whether a Steam client update is more likely to break the Compatibility panel than game launching; steamclient.dylib hooks are all-or-nothing (loader.c:191-198), which argues the other way
