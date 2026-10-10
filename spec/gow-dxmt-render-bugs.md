# God of War on DXMT: sparkle + dark daytime — research and fix plan (2026-10-10)

Source: workflow wf_53bb0992-f41 (5 investigators, each adversarially verified, then synthesized).

**Fix plan: God of War (DX11) on DXMT 0.80, M3 Pro, ranked 2026-10-10. Read-only; nothing was changed.**

**Day/night correction:** the user said the sparkles are fewer in daytime and worse at night. The task text has this reversed. MacGamingDB ("mostly under low light") agrees with the user. [obs]

**New evidence from this pass**

All `L` line numbers refer to `~/Library/Application Support/notproton/launchers/1593500/notproton-wine.log` (last modified 2026-10-10 00:40).
- **The game is outputting HDR even though forceSDR is on:**
  - L548 shows `dxgi.forceSDR=1` was loaded, and L549 shows the backbuffer is RGB10A2Unorm. [obs]
  - The layer's colour space is set to sRGB at L554, then to **`kCGColorSpaceITUR_2100_PQ` at L560**, and never back. [obs]
  - The NotProton overlay shim only logs this call and passes it on (`src/engine/overlay-shim/overlay_shim.m:379-399`). [obs]
  - The only code in the process that sets PQ is DXMT's `SetColorSpace1(G2084)` path (`d3d11_swapchain.cpp:1024-1030`, `:60-61`). [inf]
- **An unsupported sampler border colour:** L551 and L559 log `CreateSamplerState: Unsupported border color (32, 32, 32, 32)`. [obs]
  - Metal only has three border colours (https://developer.apple.com/documentation/metal/mtlsamplerbordercolor, fetched 2026-10-10). [obs]
  - DXMT falls back to opaque white (`d3d11_state_object.cpp:743-760`). [obs]
  - The runner's MoltenVK 1.4.0 has no `VK_EXT_custom_border_color` in its extension list (log L27+), so DXVK has the same gap. [obs]
- **The game is in AMD mode:** its own log lines say "Selected D3D Adapter is AMD" and "Found gInitialDevice 0 in the SaveGame AMD" [obs]. The game ships `nvngx_dlss.dll` [obs].

---

### 1. Turn the game's HDR off (fixes the darkness)
- **Change:** remove `dxgi.forceSDR=1` from `DXMT_CONFIG` in `~/Library/Application Support/notproton/profiles/1593500.env` for one launch so the game's HDR option shows up. Set HDR to Off, quit, then put `forceSDR` back.
  - Alternative: before launching, set macOS Displays → Preset to "Apple Display (P3-500 nits)". Max potential EDR becomes 1, so DXMT reports SDR (`dxgi_output.cpp:596-601`) and `edr_scale` becomes 1. [inf]
- **Why it should work:**
  - In PQ mode the presenter multiplies every pixel's brightness by `maxEDR/maxPotentialEDR` (`dxmt_presenter.cpp:135-137`; `dxmt_command.metal:353`). [obs]
  - It does this with no HDR metadata: `SetHDRMetaData` returns without using it (`:1035`), and winemetal never sets edrMetadata (grep). [obs]
  - The game's HDR10 output has no tone mapping (PCGamingWiki, refcheck 2024-10-11). [obs]
  - The result is a uniform dimming that makes bright snow look like night but is hard to notice in caves. [inf]
  - `forceSDR` does not affect `CheckColorSpaceSupport` or `SetColorSpace1` (`d3d11_swapchain.cpp:1000-1030`). [obs]
  - The profile's own comment says the picture was dark before forceSDR was added, so the HDR setting the game saved then probably stuck. [inf]
- **Effect:** darkness high; sparkles low.
- **Risk:** none.
- **How we'll know:** no `ITUR_2100_PQ` line in the log, and the snow scene looks like daylight.
- **Effort:** 5 min.

### 2. Clean baseline and in-game settings A/B (finds where the sparkles come from)
- **Change:**
  - Remove `dxgi.customDeviceDesc`, `customVendorId` and `customDeviceId` (the AMD spoof, which the game also saved).
  - Turn `sampleNaNToZero` and `defuseFma` back to default; they had no effect.
  - At one night spot, change one setting at a time: Film Grain, Reflections, Ambient Occlusion, Shadows, and FSR vs native.
- **Effect:** narrows the sparkles to one render pass; no effect on darkness.
- **Risk:** low.
- **How we'll know:** screenshots of the same spot before and after each change.
- **Effort:** 20 min.

### 3. DXMT main build e94c312, in a copy of the runner
- **Download:** `gh run download 37474938195 -R 3Shain/dxmt -n dxmt-e94c312f5c054263acf261cfa109edf13e757587 -D "$SCRATCH/dxmt-e94c312f"` (the artifact expires 2027-01-04).
- **Install:** copy the `crossover-winehq-11.15` runner, then in the copy replace `x86_64-windows/{d3d11,dxgi,d3d10core,winemetal}.dll` and `x86_64-unix/winemetal.so`.
- **What it adds:** eec0b65a (LOD bias on `sample_l`), 3bcaf16b (out-of-range texel-buffer reads), 2ac7d106 (fp16 clear clamp), ae912698 (eval-at-offset) and e40c9d7a (2D→3D copy for LUTs).
- **Effect:** sparkles low–medium; darkness low. No presenter change since v0.80 [obs], and the RGB32 bug (#228) is still open.
- **Risk:** it's a dev build; the shader cache rebuilds (version 18→26).
- **How we'll know:** screenshot A/B.
- **Effort:** 30 min.

### 4. DLSS through DXMT's NVIDIA path (needs the build from step 3)
- **Change:**
  - Set `DXMT_ENABLE_NVEXT=1` (`src/dxgi/dxgi.cpp:34`).
  - Have no `customVendorId`, because it overrides the NVIDIA ID (`dxgi_adapter.cpp:151-157`).
  - Use DXMT's own `nvapi64.dll` and `nvngx.dll`. CI builds them (`ci.yml:327,463`); whether they are in the tarball is [unk].
  - Choose DLSS in-game.
- **Effect:** MetalFX temporal replaces the game's TAA/FSR. Sparkles low: dots were still seen with DLSS under D3DMetal (Truwa, 2025-09-08). No effect on darkness.
- **Risk:** the wiki warns against leaving it on all the time.
- **How we'll know:** the log line `Vendor extension enabled: NVEXT` (`dxgi.cpp:41`).
- **Effort:** 30 min.

### 5. D3DMetal A/B (that runner is already on disk at `runners/d3dmetal-winehq-11.15`)
If the dots also appear there, the cause is shared across Metal or in the game, not DXMT. highball rates D3DMetal 5/5. Effort: 15 min.

### 6. Metal frame capture (needed before step 7)
- **How:** `MTL_CAPTURE_ENABLED=1 DXMT_CAPTURE_EXECUTABLE=GoW DXMT_CAPTURE_FRAME=<n>`, or press F10 (`dxmt_capture.cpp:11-17`). The exe is `GoW.exe`. [obs]
- **Snow frame:** check `fs_present_quad`'s function constant 0x101 and its `edr_scale`, find what texture the border-colour sampler reads, and check the exposure texture for Inf/NaN.
- **Sparkle frame:** use Xcode pixel history on one dot.
- **Effort:** 1–2 h. The capture then goes into a GitHub issue or a Discord #reports thread.

### 7. Custom DXMT build through CI on a fork (no local toolchain needed)
- **(a)** Make `forceSDR` also reject G2084/G10 in `CheckColorSpaceSupport` and treat HDR in `SetColorSpace1` as sRGB (`d3d11_swapchain.cpp:1000-1030`). This fixes the darkness in code and could be sent upstream.
- **(b)** Remove the fast-math flags (`dxbc_converter_base.cpp:2938-2959`) and set `FastVariant=false` (`air_builder.hpp:336,345`).
- **(c)** Clamp `f32tof16` to ±65504 (`air_builder.cpp:1301-1318`), as DXVK 61a07fc9b does.
- **Effect:** (a) darkness high. (b) and (c) sparkles medium if the cause is DXMT-specific, none if it is shared across Metal.
- **Risk:** medium; (b) costs performance.
- **Effort:** 3–6 h.

### 8. Wine Mac driver / registry: low value
`AllowSetGamma` only controls GDI gamma. DXMT's gamma LUT is a separate path used only in exclusive fullscreen (`d3d11_swapchain.cpp:771-774`). [obs] No Mac driver setting is known to affect the colour space [inf]. Leave it alone.

### 9. Alternative backends: not viable
- **DXVK-macOS:** the newest release is v1.10.3-20230507-repack (2024-07-23) [obs gh]. It ran the game under CrossOver 21 (AppleGamingWiki), but MacGamingDB reports white dots on CrossOver 24 with DXVK too, and it has the same border-colour gap.
- **wined3d:** macOS OpenGL stops at 4.1, below what feature level 11 needs. The game asks for FL 11_1 (log L546-547). [inf]

---

### Root-cause verdict
- **Darkness:**
  - **Most probable:** the game's HDR10/PQ output (log L560) goes through DXMT's PQ path, which dims the picture by `maxEDR/maxPotentialEDR` with no metadata, and `forceSDR` does not stop it.
  - **Second:** the `(32,32,32,32)` sampler falls back to white and may darken outdoor lighting. [inf]
  - **Unknown:** the EDR values at runtime, whether PQ was active when the snow screenshot was taken (the log has no timestamps), and what that sampler reads.
- **Sparkles:**
  - **Most probable:** stray Inf or huge values in character shading that all Metal backends share; dots are reported under DXVK/MoltenVK, D3DMetal and DXMT.
  - No existing DXMT toggle reaches them. `sampleNaNToZero` only cleans texture coordinates, and Metal can re-fuse the multiply-add that `defuseFma` splits.
  - **Unknown:** which shader and instruction cause them, and whether DXMT's fast math contributes. Only steps 6 and 7(b) can settle it.


---
# Verified investigations


## (verified 38 claims, 3 corrected)

**Conclusion (verified 2026-10-10): DXMT's GitHub has no God of War rendering-bug report and no fix.** Two earlier claims were wrong:
- God of War *is* named in DXMT's GitHub. PR #114 adds NvAPI stubs for it.
- A Mac report of the sparkle symptom under DXMT *does* exist, in a third-party database (highball-db#46).

The DXMT Discord, where the maintainer sends game reports, was not searched [unk].

### What was searched (2026-10-10)
- **Issues** [obs]: 69 in total (the GraphQL count matches `gh issue list --state all`). These terms had no hits: "God of War", "GoW", "Santa Monica", "sparkle", "white dots", "speckle", "fireflies", "bright pixels", "NaN", "exposure", "tonemap", "skin".
  - With `gh issue list --search`, "white pixels" and "too dark" match only #141, and "dark" matches #141 and #35.
  - #141 (open, 2026-03-30) is an ANGLE / Steam CEF black window. #35 (Multisampling) closed 2025-04-28. Neither is relevant.
- **Pull requests** [obs]: 137 in total. **PR #114**, "feat(nvapi): added few NvAPI_GPU_* stub functions", was merged 2026-01-12. Its body lists NvAPI_DRS_CreateSession and NvAPI_DRS_LoadSettings as "used by God of War and Steam". Both are in v0.80 (`src/nvapi/nvapi.cpp:718,726`). No PR is about God of War rendering.
- **Discussions** [obs]: 20 in total. A GraphQL search for "God of War", "GoW.exe", "sparkle", "white dots", "NaN", "too dark" and "dark" returned 0 hits each.
- **Wiki** [obs]: HEAD is 512ed1e (2025-12-11), matching `git ls-remote`. It has 5 pages: Home, DXMT-Installation-Guide-for-Geeks, Device-System-Runtime-Specifications, HDR, Vendor-Extensions. There is no compatibility list and no God of War entry.
- **dxmt.report** [obs]: returns HTTP 301 to discord.gg/zh4tKrs6K4. The Discord invite API shows the "DXMT" server with 835 members. The maintainer asked reporters to "create a thread in https://dxmt.report #reports channel" on #115 (2025-12-10) and #116 (2025-12-16). That channel was not searched [unk].
- **Per-game profiles** [obs]: v0.80 `src/util/config/config.cpp:43-62` covers Genshin/YuanShen/ZZZ (AMD spoof), Sonic X Shadow, OMORI, Outcast (`sampleNaNToZero`) and SotTR (`defuseFma`). `main` adds only `helldivers2.exe` (`maxFeatureLevel 12_1`). There is no God of War profile.
- **Other GitHub sources**:
  - **gauthierpiarrette/highball-db#46** (2026-09-14) [obs]: God of War (Epic copy) on DXMT, M4 Pro, macOS 26.6.2. It reports "Noise artifacts on Kratos and Atreus depending on lighting and depth", and the reporter recommends turning AMD FSR off "after experiencing inconsistent game lighting". The database's `db/games/god-of-war.json` lists it under knownIssues with cause "not measured" and fix "none verified".
  - The same database rates D3DMetal 5/5 (#79, 1 minute, M5; #254, 36 minutes, M5, macOS 27.2).
  - Proton#5511 has **27** comments (not 39). None report white dots or darkness. Its only graphics note is atmospherics stuck on low (2024-04-04, issuecomment-2038461146).
- **Web (wigolo cache)** [obs]: a YouTube video, "God Of War, Mac Mini M4, CrossOver, DLSS: Performance test" (Truwa MacGameTest, 2025-09-08), tested D3DMetal with GPTK 3. It says snowfall "is rendered as white dots on characters" with "no fix", and that DLSS looked and ran better than FSR.
  - [inf] White dots on characters may therefore not be specific to DXMT. That conflicts with highball's 5/5 D3DMetal ratings [unk].

### Related DXMT records (none mention God of War)
| Ref | Facts [obs] | In v0.80? | Relevance |
|---|---|---|---|
| **#228** (open, 2026-10-08) | A Buffer<float3> over an R32G32B32_FLOAT view returns (f[i],0,0). Prey "renders with no scene lighting at all". The maintainer (2026-10-08): "rgb32 formats are known to be broken". v0.80 maps R32G32B32_* to single-channel R32* (`src/dxmt/dxmt_format.cpp:474-490`). The issue says the code is unchanged in main e94c312. | bug present | Could explain the dark daytime scene **if** God of War uses such buffers [unk] |
| **#220 / PR #221** | 2D→3D CopySubresourceRegion was dropped, turning Unity's LUT black. Closed 2026-10-06; fix e40c9d7ae. | no (e40c9d7ae is 261 ahead of v0.80) | Weak [inf] |
| **3bcaf16b9** (2026-06-01) | "honor texel buffer out-of-bounds addressing". Before it, the view offset was added with no bounds check, so out-of-range reads returned neighbouring data from the backing buffer instead of 0. | no | [inf] A possible source of garbage values, NaNs and sparkles |
| **eec0b65a5** (authored 2026-05-29, committed 2026-06-01) | "honor sampler bias when sampling with specific lod" | no | [inf] Low relevance |
| **2ac7d1062** (2026-06-17) | Clamps RTV clear colours for 16-bit float formats to ±65504 (±inf kept); integer formats get NaN→0 and are clamped to range. | no | Only if the game clears with out-of-range values [unk] |
| **ae9126982** (2026-10-05) | Changes the `air.interpolate_offset_*` offset parameter from int2 to float2. | no | [inf] Affects EvaluateAttributeAtOffset; whether God of War uses it is [unk] |
| **PR #147** (merged 2026-04-16, 4ab5983) | The `d3d11.sampleNaNToZero` option. | yes (18 commits behind v0.80) | Already tried; no effect |
| **PR #143** (closed unmerged 2026-04-14) | The maintainer rejected it and pointed to `TODO(airconv): provides option to allow NaN/INF` (`src/airconv/nt/dxbc_converter_base.cpp:2945`). In `UseFastMath` (2938-2960), pixel and compute shaders get AllowContract, Reassoc and Reciprocal. **All** stages get ApproxFunc and NoSignedZeros. Instructions with `precise_mask` opt out (call sites at lines 894-1199). There is no config switch. `defuseFma` only splits `CreateFMA` into mul+add (`src/airconv/nt/air_builder.cpp:1186-1187`). | n/a | [inf] The remaining fast-math flags are an untested sparkle lever; testing them needs a rebuild |
| **PR #117** (merged 2026-02-19, fe9be53; written for Titanfall 2 / Quantum Break) | `SetGammaControl` (`src/dxgi/dxgi_output.cpp:310`) stores the game's ramp. The presenter turns it into a LUT (`src/dxmt/dxmt_presenter.cpp:81-97`). It is applied only when the swapchain has a fullscreen target (`src/d3d11/d3d11_swapchain.cpp:771-774`) and cleared on leaving fullscreen (:366). | yes | [inf] Wine's `AllowSetGamma` does not touch this path; whether God of War uses it is [unk] |

### Vendor extension (new lead)
- [obs] The wiki's Vendor-Extensions page:
  - With `DXMT_ENABLE_NVEXT=1` plus DXMT's nvapi64/nvngx DLLs, DLSS Super Resolution runs through MetalFX's temporal scaler.
  - The page warns against leaving it on all the time.
- [obs] The adapter reports vendor 0x106B (Apple), or 0x10DE (NVIDIA) with NVEXT. `dxgi.customVendorId` overrides both (`src/dxgi/dxgi_adapter.cpp:151-157`).
- [inf] Your `customVendorId=1002` (AMD spoof) would hide the NVIDIA path.
- [inf] The YouTube tester found DLSS looked better than FSR on D3DMetal.

### Version facts [obs]
- **v0.80** is the latest release: published 2026-04-23, commit 589adb7, matching the local clone.
- **main** is at e94c312 (2026-10-06), 262 commits ahead of v0.80. About 151 of the 250 listed commits mention D3D12.
- **CI** run 37474938195 ("CI Build", e94c312) succeeded. Its artifacts, including `dxmt-e94c312f…`, expire 2027-01-04. Downloading them needs a GitHub login.

### Verdict
- **Known?** Partly.
  - DXMT's GitHub has no God of War rendering report or fix [obs].
  - The sparkle symptom is reported on Mac under DXMT (highball-db#46), with no cause found [obs].
  - Similar "white dots on characters" are reported under D3DMetal (YouTube, 2025-09-08) [obs].
  - The Discord is [unk].
- **Leads to try** [inf]:
  1. Retest the dark snow scene with FSR off. The highball reporter says turning FSR off fixed "inconsistent lighting".
  2. Try a CI build of main e94c312. It includes 3bcaf16b9, eec0b65a5, 2ac7d1062, ae9126982 and e40c9d7ae.
  3. Try `DXMT_ENABLE_NVEXT=1` with `customVendorId` removed, and use DLSS instead of FSR.
  4. #228 (RGB32 buffers) is still open and is the strongest open candidate for the darkness.
  5. For the sparkles, the fast-math flags need a rebuild to test.
- **If none of these help:** file a GitHub issue or a Discord #reports thread with an apitrace capture, the way #220 was resolved.

### Files
- `/private/tmp/claude-501/-Users-parthsingh/54265fde-afed-4e3e-9a2e-3324e9627dd4/scratchpad/gh/` (all_issues.txt, all_prs.txt is titles only, compare.txt, config_main.cpp, discussions.txt, proton5511.txt)
- `/private/tmp/claude-501/-Users-parthsingh/54265fde-afed-4e3e-9a2e-3324e9627dd4/scratchpad/wiki/w/`


## (verified 41 claims, 7 corrected)

**DXMT changes after v0.80 (2026-04-23 → 2026-10-10), checked for the GoW sparkle and dark-snow bugs. Verified 2026-10-10.**

**Scope** [obs]
- `main` is 262 commits ahead of v0.80, 0 behind, with 146 files changed (`gh api repos/3Shain/dxmt/compare/v0.80...main`, 2026-10-10). The newest commit is e94c312f (2026-10-06).
- 153 of those commits touch only `src/d3d12/` (counted in a git clone of main). God of War is D3D11-only, so they don't matter here.
- v0.80 is still the newest release. Its asset is `dxmt-v0.80-builtin.tar.gz`, published 2026-04-23 (`gh api repos/3Shain/dxmt/releases`).
- No commit message since v0.80 mentions GoW, sparkles, dark, NaN, gamma, HDR, sRGB, black or white (checked with `git log v0.80..main | grep`).
- No God of War, sparkle or 1593500 issue exists on GitHub (`gh search issues`). The only GoW mention is PR #114 (NvAPI DRS stubs), merged 2026-01-12; its merge commit a60483b is an ancestor of v0.80.
- [unk] The release notes send end-user reports to dxmt.report, which redirects to the DXMT Discord. Discord was not searched.

**Presenter / swapchain** [obs]
- `dxmt_presenter.cpp` has one commit, df536717 (2026-06-25). It only moves the `kPresentFCIndex_*` constants into `dxmt_command_constants.hpp`.
- `d3d11_swapchain.cpp` has two commits: 20af9fcc (hot-patchable DXGI functions) and e94c312f (`ResizeTarget` deadlock). Neither touches colour.
- [inf] Upstream changes nothing in gamma, colourspace or tonemapping.

**Game profiles** [obs]
- `config.cpp` has only ed9ceb7c (2026-04-28): a Helldivers 2 profile plus `d3d11.maxFeatureLevel`. There is no GoW profile.
- `d3d11.maxTessFactor` (ef116534, 2026-09-14) is a new option, set in `dxmt.conf` and `d3d11_pipeline_ts.cpp`.

**Shader translation (airconv)** [obs], with relevance tagged [inf]

| Commit | Date | Change | Relevance |
|---|---|---|---|
| eec0b65a | 05-29 | `sample_l` now adds the sampler's MipLODBias. In v0.80 it is ignored (`dxbc_converter_base.cpp:1673-1676`), while `sample` (:1609) and `sample_b` (:1744) apply it. | [inf] Mip choice; could affect shimmer |
| 3bcaf16b | 06-01 | Out-of-bounds texel-buffer addresses in `ld`, typed UAV loads and atomic ops are redirected out of range. Addressing is emulated with an offset. | [inf] Possible stray values |
| 46b1146d | 05-11 | `udiv` by zero returns all-ones; v0.80 emits a plain LLVM udiv/urem. | [inf] |
| ffd907fc, d1c926cf | 05-11, 09-10 | `firstbit_shi` fixed for negative numbers and vector inputs | Low |
| ae912698 | 10-05 | `interpolate_at_offset` took an int2 offset (`nt/air_builder.cpp:1486`); now float2. Adds the missing `mul_hi` name, a GS passthrough fix, and turns unknown opcodes into Nop. It does **not** bump `AIRCONV_VERSION`. | [inf] Affects `EvaluateAttributeAtOffset` |
| 64ee6f59 | 09-09 | Texture queries on a null descriptor | Low |
| 58d2eec3, 92438a3d, 767d4627, aa9df0b8 | 06-01/02 | `SV_StencilRef`; HS/GS signature fixes | Low |

- The shader cache version now follows `AIRCONV_VERSION` (f17d1fe0). v0.80 uses 18 (`dxmt_shader_cache.hpp:7`); main uses 26 (`airconv_public.h:8`). A new build therefore rebuilds the cache.

**D3D11 core, resources and formats** [obs], with relevance tagged [inf]

| Commit | Date | Change | Relevance |
|---|---|---|---|
| e40c9d7a (PR #221, fixes #220) | 10-05 (merged 10-06) | In v0.80, a 2D↔3D `CopySubresourceRegion` returns at `d3d11_context_impl.cpp:322-323`, and `CopyTexture` drops it silently (:3850-3851). In #220 (opened 10-03, closed 10-06), Unity's LUT stayed zero and the whole scene rendered **black**. | [inf] A weak fit. An all-zero LUT darkens every scene, but here caves look plausible. It only fits if GoW blends per-area LUTs [unk]. |
| 2ac7d106 | 06-17 | Finite RTV clear colours are clamped to ±65504 for R/RG/RGBA16F. Inf and NaN pass through unchanged. Integer formats are clamped too. | [inf] Over-range clears could become inf. A clear is uniform, so per-pixel speckles would need later maths on those texels [unk]. |
| aadf0fb | 04-27 | The TS/GS dispatch marshal loop was missing `index++` (v0.80 `dxmt_command.metal:379-398`) | [inf] Tessellation/GS; more likely a hang than speckles |
| cde48cb | 04-27 | The stencil blit kernel read `.y` instead of `.x` | Low |
| f9beaea | 10-02 | Clear encoder width/height now come from the mip level, not the base level (v0.80 `dxmt_context.cpp:411-436`; affects DSV clears) | Low |
| 6251cffd, 46911d73, c7da5a58, ab984cfd | 04-27 | Anisotropy clamp, invalid-draw sanitising, depth-stencil initial data, mesh pipeline without PS | Low |
| a22700c7 | 10-02 | Duplicate R32Uint replaced by R32Sint in the non-Apple table (v0.80 `dxmt_format.cpp:199-200`; Apple table has R32Sint at :62). Also null-`pOffsets` vertex buffer handling. | Doesn't affect M3 |
| 830eb419 | 10-02 | Vertex buffer slots 16→32 | Low |
| ce79ad0a, 542ca170 | 10-05, 10-02 | MetalFX/nvngx motion-vector and PreExposure fixes | DLSS→MetalFX path only |

**Still broken in main: issue #228 (open, 2026-10-08)** [obs]
- `Buffer<float3>` over `R32G32B32_FLOAT` returns `(f[i],0,0)`, because RGB32 maps to R32 (v0.80 `dxmt_format.cpp:468-490`, main `:470-492`). Prey loses its scene lighting because of it.
- Maintainer 3Shain replied 2026-10-08: "rgb32 formats are known to be broken".
- [inf]/[unk] This would darken GoW only if GoW uses RGB32 typed buffers. A newer build doesn't fix it.

**Dev builds** [obs]
- README.md:7 points to Actions. The `package` job tars gcc-release-x86_64, gcc-release-x86 and clang-release-arm64ec into `dxmt-<sha>.tar.gz` (`ci.yml:644-681`).
- [inf] The x86_64 cross build compiles `src/winemetal/unix` (`src/winemetal/meson.build:60-62`) into `x86_64-unix` (`meson.build:185`), so the package probably contains `winemetal.so`. Not opened [unk].
- CI builds the unix side against Wine `v8.16-3shain` (`ci.yml:22-23`).
- A CI run ran on the v0.80 tag (24830610683, 2026-04-23T10:37Z, success), 8 minutes before the `-builtin` asset was uploaded. Whether that asset is the CI output is [unk].
- `gh run list --limit 10`: all 10 succeeded. Nine are PR runs; the only push to `main` is run 37474938195.

Newest `main` build: run 37474938195, "CI Build", push at e94c312f, 2026-10-06T13:57Z, success (https://github.com/3Shain/dxmt/actions/runs/37474938195). All artifacts have `expired=false` and expire 2027-01-04:

| Artifact id | Name | Bytes |
|---|---|---|
| **11418752978** | **dxmt-e94c312f5c054263acf261cfa109edf13e757587** | 34,753,174 |
| 11419550324 | gcc-release-x86_64-windows-cross | 16,400,849 |
| 11418293189 | gcc-release-x86-windows-cross | 2,870,638 |
| 11419046896 | clang-release-arm64ec-windows-cross | 16,527,921 |
| 11418882102 | clang-release-arm64-macos | 644,489 |
| 11418922104 | clang-release-x86_64-windows-cross | 16,073,023 |
| 11418648090 | clang-debugoptimized-x86_64-windows-cross | 30,497,173 |
| 11418253560 | clang-debugoptimized-arm64ec-windows-cross | 32,897,478 |
| 11417774891 | clang-release-x86-windows-cross | 2,211,328 |

The repo holds 826 artifacts. Newer ones come from PR runs, for example 11506981595 (2026-10-07, branch fix/handle-map-unmap-null-arg). Nothing was downloaded.
```
gh run download 37474938195 -R 3Shain/dxmt -n dxmt-e94c312f5c054263acf261cfa109edf13e757587 -D "$SCRATCH/dxmt-e94c312f"
gh api repos/3Shain/dxmt/actions/artifacts/11418752978/zip > "$SCRATCH/dxmt-e94c312f.zip"
```

**Bottom line** [inf]
- No upstream commit targets God of War or these symptoms.
- Worth an A/B test in a main build: eec0b65a (LOD bias), 3bcaf16b (out-of-bounds texel buffers), 46b1146d (udiv), 2ac7d106 (fp16 clear clamp) and e40c9d7a (2D→3D copy). None is shown to apply to GoW [unk].
- e40c9d7a fits the scene-dependent darkness poorly; see the table.
- #228 (RGB32) is unfixed in main.
- [obs] New evidence: a test video of GoW on CrossOver with **D3DMetal** reports "snowfall is rendered as white dots on characters… no fix" (https://www.youtube.com/watch?v=QlFfx2u0ioc, posted 2025-09-08). [inf] The sparkles may be a game-on-Metal or Wine issue, not DXMT-specific, which lowers the odds that a DXMT update alone fixes them.
- No trace of GoW's calls exists yet [unk].

Scratch: `/private/tmp/claude-501/-Users-parthsingh/54265fde-afed-4e3e-9a2e-3324e9627dd4/scratchpad/` (main clone at `dxmt-main/`, plus `v_commits.tsv`).


## (verified 30 claims, 8 corrected)

DXMT v0.80 present and color pipeline: why daytime looks too dark (code read 2026-10-10, verified 2026-10-10; no game or system changes)

**Verdict.** I found no SDR-path bug in the presenter. When no DXGI gamma ramp is active, 8-bit and 10-bit SDR backbuffers reach the screen byte-for-byte. A presenter cause is only possible with an FP16 backbuffer or HDR (PQ) output, and v0.80 never logs which one the game uses. A Metal frame capture settles it.

**(a) What happens to each backbuffer format**
- **R8G8B8A8_UNORM:** goes to a BGRA8Unorm layer tagged sRGB (default colorspace_ is G22). Bytes are sampled raw and written unchanged. [obs] d3d11_swapchain.cpp:37-52, :56-57, :1073; dxmt_presenter.cpp:46; dxmt_command.metal:318-334
- **\*_UNORM_SRGB:** sampling decodes to linear, `to_srgb` re-encodes (FC 0x103 from `Is_sRGBVariant`), and the layer drops the sRGB flag. Net effect is passthrough. [obs] dxmt_presenter.cpp:46, :212; dxmt_command.metal:302-304, :333-334
  - Quirk: the DXGI gamma LUT is applied to the linear values before re-encoding. [obs] dxmt_command.metal:326-334
- **R10G10B10A2_UNORM:** goes to an RGB10A2Unorm layer. The color space is sRGB by default, or PQ after SetColorSpace1(G2084). [obs] d3d11_swapchain.cpp:46, :576-586, :1073
- **R16G16B16A16_FLOAT:** forced to G10 on creation and on every ResizeBuffers, until a later SetColorSpace1 overrides it. [obs] :202, :500, :576-581, :1024-1028
  - If the display's potential EDR is above 1, this becomes scRGB: extended-linear sRGB with `wantsExtendedDynamicRangeContent`. [obs] :1050-1054; winemetal_unix.c:2107-2109, :2148
  - Every pixel is then multiplied by `edr_scale = 0.8 × maxEDR / maxPotentialEDR`. [obs] dxmt_presenter.cpp:131-148; dxmt_command.metal:353
  - So scRGB 1.0 lands at about 80 nits instead of the Mac's SDR white, several times dimmer at normal XDR brightness. [inf]
  - maxEDR is re-queried on every Present. [obs] d3d11_swapchain.cpp:795; dxmt_presenter.cpp:108-110; winemetal_unix.c:2374-2377

**(b) What `forceSDR` changes**
- It only changes `GetDesc1`: 8 bits per color and G22_P709. It has no other reference in the source. [obs] dxgi_output.cpp:592-595; grep
- Unchanged:
  - MaxLuminance = potentialEDR×100 [obs] :608 (about 1600 nits on XDR [inf]).
  - CheckColorSpaceSupport reports G2084 as supported regardless of format. [obs] d3d11_swapchain.cpp:1000-1006; winemetal_unix.c:2119-2131
  - SetColorSpace1(G2084) still maps to PQ [obs] :60-61, and the FP16 override still applies [obs] :576-581.

**(c) If the game outputs PQ**
- SetColorSpace1(G2084) sets an ITU-R 2100 PQ layer with EDR on. [obs] :1024-1030; winemetal_unix.c:2112-2113, :2147-2148
- The shader decodes PQ to nits, multiplies by maxEDR/maxPotentialEDR (≤1) and re-encodes. [obs] dxmt_command.metal:335-336, :353-355; dxmt_presenter.cpp:135-137
- `SetHDRMetaData` returns S_OK before doing anything, in v0.80 and on main. [obs] d3d11_swapchain.cpp:1035; gh api contents ref=main line 1043, 2026-10-10
- The only other metadata source is nvapi. [obs] WMTUpdateDisplaySetting callers: nvapi.cpp:434, :436
  - The crossover-winehq-11.15 runner has no nvapi64.dll; only the d3dmetal runner does. [obs] find, 2026-10-10
  - Whether the prefix has one: [unk]. With an AMD vendor spoof the game is unlikely to load it. [inf]
- So the tone-mapping branch is off. [inf]
- If the game writes PQ without calling SetColorSpace1, SDR white would show at about 22%. [inf]

**(d) sRGB encoding applied twice or not at all**
- No case in 8-bit or 10-bit SDR. [obs]
- One case: FP16 followed by SetColorSpace1(G22) gives an sRGB-tagged layer holding linear data. [obs] :1024-1028 → dxmt_presenter.cpp:117, :126; winemetal_unix.c:2105-2106
  - Mid-grey 0.18 would then show at about 2.7%. [inf]
- The next ResizeBuffers re-forces G10, so this depends on call order. [obs] :500, :576-581

**Ranked hypotheses for the dark snow scene**

1. **Game auto-exposure skewed by the same bad pixels that cause the sparkles; not a presenter bug.** [inf]
   - The presenter does not depend on scene content: a fixed per-frame scale, a LUT and monotonic per-pixel curves. [obs] dxmt_command.metal:306-359
   - `sampleNaNToZero` zeroes only NaN sample coordinates and gradients (air_builder.cpp:365-369, :469-473, :557-561, :570-572, :797-801), not Inf/NaN produced by shader math. [obs]
   - **Confirm:** in a capture, check the exposure/luminance texture for Inf, NaN or huge values, and watch whether the darkness fades in over time.
2. **FP16 swapchain plus scRGB EDR scale.**
   - **Confirm:** if this is the cause, the game's absolute brightness should barely change when you move the Mac brightness slider. [inf]
   - Or set an SDR reference preset *before launching* (or force a resolution change). That should make LayerSupportEDR() false and give edr_scale = 1. A preset changed mid-game leaves edr_scale ≈ 0.8 (dxmt_presenter.cpp:136-148). [inf]
   - **Capture:** RGBA16Float source, FC 0x101 = 0, buffer(0) edr_scale < 1.
3. **FP16 plus SetColorSpace1(G22).**
   - **Capture:** RGBA16Float source with edr_scale = 1.0.
   - Brightness may flip after a resolution or window-mode change. [inf]
4. **HDR still on (PQ), dimmed by edr_scale.**
   - Without forceSDR, DXMT reports G2084 at 10 bits per color when potential EDR > 1 [obs] dxgi_output.cpp:596-601. That applies to this XDR panel by default [inf].
   - **Confirm:** check the in-game HDR toggle; in the capture FC 0x101 = 1.
   - A Windows Steam thread on the game being too dark got a "try disabling HDR" reply. No fix was confirmed. [obs] https://steamcommunity.com/app/1593500/discussions/0/4292566649771183597/ (fetched 2026-10-10)
5. **Gamma ramp / brightness slider (low).**
   - DXMT applies the DXGI ramp only in exclusive fullscreen. [obs] :330, :771-774; cleared at :355, :366
   - DXMT never calls GDI gamma. [obs] grep SetDeviceGammaRamp/AllowSetGamma in src: none
   - Wine's AllowSetGamma gates GDI SetDeviceGammaRamp (upstream macdrv_main.c:316-317, display.c:992, gh api 2026-10-10). [obs]
     - The literal string is absent from the runner's winemac.so, but so are other Mac Driver option names; `allow_set_gamma` and `macdrv_SetDeviceGammaRamp` symbols are present. [obs]
     - So AllowSetGamma=N should not affect DXMT's LUT. [inf]
   - Why the slider darkened the image: [unk].

**How to confirm.** v0.80 logs nothing about format or color space; the swapchain and factory log almost only at WARN/ERR. [obs] grep of d3d11_swapchain.cpp, dxgi_factory.cpp
- Capture per docs/DEVELOPMENT.md:112-114:
  - Set `MTL_CAPTURE_ENABLED=1` and `DXMT_CAPTURE_EXECUTABLE=<exe base name>`. It is compared to the exe base name at dxmt_capture.cpp:14; "GoW" is [unk].
  - Press F10, or set `DXMT_CAPTURE_FRAME=n`.
  - The trace is written next to the exe.
- Inspect `fs_present_quad`: the source format, FC 0x101/0x103/0x105, and buffer(0) edr_scale. [obs] dxmt_presenter.cpp:188-193
- Whether MTL_HUD shows the layer color space: [unk].

**Upstream and other reports**
- No commit since v0.80 (2026-04-23) changes the present path. [obs] gh api commits/compare and a diff against main, 2026-10-10
  - The present shader is identical.
  - dxmt_presenter.cpp has only df536717 (function-constant indices moved).
  - Swapchain commits e94c312f and 20af9fcc are a deadlock fix and hotpatch markers.
  - dxgi_output.cpp and the winemetal color functions are unchanged.
- DXMT issues: the searches return #35 (MSAA resolve "dark", closed 2024), #141 (CEF black window) and #194 (DX12 HDR sample). None is relevant. [obs] gh issue list --search, 2026-10-10
- The Steam thread "weird white noise and pixelated edges" reports white noise in dark areas at ultra settings. No platform is stated, and the replies were not captured. [obs] https://steamcommunity.com/app/1593500/discussions/0/3809533595070634519/ (cached 2026-10-10)
- No Mac-specific report of dark scenes found. [obs] wigolo search, 2026-10-10

Paths are relative to /Users/parthsingh/Developer/mac-win-gaming/scratch/dxmt-src (winemetal_unix.c = src/winemetal/unix/winemetal_unix.c).


## (verified 38 claims, 8 corrected)

## DXMT v0.80 shader translation vs. the white sparkles on God of War characters

**Bottom line:** I found no DXMT translation bug that explains the sparkles, and none of the existing config toggles can fix them. Users report similar white dots with DXVK, D3DMetal and DXMT on Apple Silicon, so the cause is probably shared across those backends or in the game itself [inf]. I found one real way DXMT differs from the D3D rules (`f32tof16`, in hypothesis 2), but it fits the symptom less well.

**Day/night may be flipped in the task text [inf].** The user wrote: "those sparkles become less on in the daytime and those were in the nighttime". That means more sparkles at night, while the task text says "fewer at night". A DXMT user report agrees with the user: "mostly under low light conditions" (CrossOver 26.0, https://macgamingdb.app/games/god-of-war, fetched 2026-10-10).

### What airconv does [obs]
- **Fast math:** `UseFastMath` sets the "approximate functions" and "no signed zeros" flags in every shader stage. Pixel and compute shaders also get contract, reassociate and reciprocal. It never sets the no-NaN or no-Inf flags (`src/airconv/nt/dxbc_converter_base.cpp:2938-2959`).
  - The flags are applied only in the mov, movc, dot, unary, binary, deriv, cmp, mad and sincos handlers (lines 894-1199).
  - A `precise` instruction, or any shader without REFACTORING_ALLOWED, opts out (`dxbc_instructions.cpp:557`, `dxbc_converter_cfg.cpp:546`).
- **Every math call uses the fast Metal variant.** `CreateFPUnOp` and `CreateFPBinOp` default to `FastVariant=true` (`nt/air_builder.hpp:336,345`), so the calls become `air.fast_*` (`air_builder.cpp:1679-1700,1721-1743`). This happens even for `precise` instructions. None of the **23** call sites passes `false`. Rcp is emitted as `1.0/x` (`dxbc_converter_base.cpp:963-965`).
- **What `d3d11.sampleNaNToZero` really does:** it only cleans NaN in texture coordinates and gradients (`air_builder.cpp:365,469,557,570,797,885,1010`). It never touches colours or math results.
- **What `d3d11.defuseFma` really does:** it splits `mad` into a multiply plus an add (`air_builder.cpp:1186-1187`). In pixel and compute shaders those ops still carry the contract flag (`dxbc_converter_base.cpp:2950-2954`), so Metal can fuse them back [inf].
- **Only two shader flags exist:** sample-NaN-to-zero and defuse-FMA (`airconv_public.h:226-227`, `d3d11_shader.cpp:17-20`). No config toggle reaches the `fast_*` variants or `f32tof16`.
- **min16float:** airconv never reads MinPrecision (grep finds only commented-out lines at `dxbc_signature.cpp:70,619,1043`), so everything is computed in fp32. DXMT still tells the game it supports 16-bit min precision (`src/d3d11/d3d11_inspection.cpp:74-77`).
- **Derivatives:** `air.dfdx`/`air.dfdy` carry no Convergent attribute and no ReadNone attribute (`air_builder.cpp:1094-1098`). Sample calls do carry Convergent (`air_builder.cpp:343`). The `coarse` field is ignored (`dxbc_converter_base.cpp:1116-1121`).
- **f32tof16:** emitted as a plain `air.convert` to half with no clamping (`dxbc_instructions.cpp:1570-1575`, `dxbc_converter_base.cpp:1135-1136`, `air_builder.cpp:1301-1318`). This is the only caller of `CreateConvertToHalf`.
- **ubfe/ibfe and bfi** match the D3D definitions (`dxbc_converter_base.cpp:1325-1367`).
- **Compile options:** `air.compile_options` is stripped from linked modules (`airconv_context.cpp:178`). Libraries are built with `newLibraryWithData` (`winemetal_unix.c:361`). The IR verifier is disabled (`airconv_context.cpp:152`).
- **Upstream main** is unchanged here: `UseFastMath` and `FastVariant=true` are the same (gh api contents `?ref=main`, 2026-10-10).

### Tests on this M3 Pro [obs]
I re-ran these on 2026-10-10. They are standalone Metal programs in the scratchpad; nothing in the game, prefix, Steam or runner was touched.
- **Fast vs. safe math (single ops only):** both modes give identical results.
  - saturate(NaN)=0, max(NaN,0)=0, min(NaN,1)=1.
  - rsqrt(0)=+Inf, rsqrt(-0)=-Inf, log2(0)=-Inf, pow(0,0) through log/exp = NaN, 0·Inf=NaN.
  - fp32 denormals are flushed.

  This matches D3D: §3.1.3.1 for min/max and §22.19.1 for _sat(NaN)=0 (https://microsoft.github.io/DirectX-Specs/d3d/archive/D3D11_3_FunctionalSpec.htm; https://learn.microsoft.com/en-us/windows/win32/direct3dhlsl/saturate). **NaN behaviour of single ops is ruled out.** Precision changes and contract/reassoc/arcp rewrites across whole expressions were not tested [inf].
- **Float-to-int** saturates and turns NaN into 0, as D3D requires (§22.13.3).
- **Render-target and UAV writes** clamp large values: 1e6 becomes 65504 in RGBA16F and 65024 in R11G11B10F. Denormals are kept on write, read and sample. This matches D3D §3.1.5, §3.1.6 and §3.2.2.
- **The one mismatch:** MSL `half()` gives 65504 for 65519 but **Inf** for 65520, 70000 and 1e6.
  - D3D §22.13.2 says f32tof16 "follows D3D rules for floating point conversion".
  - §3.2.2 requires round-to-zero and "the maximum representable … NOT including signed infinity".
  - That `air.convert` lowers the same way as MSL `half()` is [unk]: `xcrun metal` is missing its toolchain here, so I could not check.

### Hypotheses, ranked

**1. The same problem on every Apple Silicon backend, made visible in low light (most likely) [inf].**
- **Evidence from MacGamingDB:**
  - CrossOver 24.0 with DXVK: "white dots in certain dark scenes".
  - CrossOver 25.0 with D3DMetal: "white dots in character models in low light".
  - CrossOver 26.0 with DXMT: "White pixels … on the characters".
- **Evidence from AppleGamingWiki:** a Heroic with "GPTK wine-7.7" report (GPTK implies D3DMetal) of "white dot noise on characters in low light scenes" (https://applegamingwiki.com/wiki/God_of_War, last revision 2026-06-28 per the MediaWiki API).
- **Why low light [inf]:** auto-exposure may amplify small per-pixel errors in dark scenes.
- **How to confirm:** take a Metal frame capture with `MTL_CAPTURE_ENABLED=1 DXMT_CAPTURE_EXECUTABLE=<exe base name without .exe> DXMT_CAPTURE_FRAME=<n>` (`src/dxmt/dxmt_capture.cpp:11-17`, `dxmt_command_queue.cpp:45-51`, `util_env.cpp:66-75`). Then use Xcode pixel history on one sparkle.

**2. `f32tof16` gives Inf where D3D gives 65504 (DXMT-specific, medium-low) [inf].**
- **Precedent:** DXVK commit 61a07fc9b (2020-11-21) fixed exactly this for Trine 4 artifacts "in areas with glowing objects" (DXVK #1826). The fix was unconditional at first. DXVK master now enables it for every driver except RADV (`src/dxvk/dxvk_device.cpp:788-793`).
- **Against it:** overflow comes from bright values, yet the dots are worst in low light. CrossOver 24's DXVK, which likely includes the fix, also shows dots.
- **Fix if confirmed:** in `CreateConvertToHalf`, if the result is ±Inf and the input was not, return ±0x7BFF (the DXVK approach).

**3. Derivatives in divergent control flow (low) [inf].**
airconv runs SimplifyCFG and InstCombine (`airconv_context.cpp:126-144`). Because the dfdx calls lack ReadNone, those passes treat them conservatively. Check the compiled shader in the capture.

**4. New: v0.80 has a mistyped `eval_snapped` call [unk].** `air.interpolate_offset_*` is declared with an int2 offset but called with a float2 (`air_builder.cpp:1486`, `dxbc_converter_base.cpp:2610-2612`). Upstream fixed this in ae9126982. What it does at runtime, and whether God of War uses it, are unknown.

### Diagnostics
- **`DXMT_LOG_LEVEL`** does not dump shaders. Dumps happen only when DXMT is built with the `dxmt_debug` meson option (`meson.build:134-137`), and only after MTLLibrary or MTLFunction creation fails (`d3d11_shader.cpp:86,97`, `d3d11_pipeline_cache.cpp:129-145`).
- **Metal shader validation** does not flag NaN or Inf. It does flag out-of-bounds access, non-resident resources and undefined behaviour (Apple docs, 2026-10-10). Those can produce garbage pixels, so it is worth one run [inf].

### Fixes in DXMT after v0.80 (262 commits, gh compare 2026-10-10)
- **2ac7d1062 (2026-06-17):** clamps finite clear colours on R/RG/RGBA16F targets to ±65504. Inf passes through. It also clamps integer formats. What v0.80 does with a huge clear value is [unk].
- **46b1146de (2026-05-11):** `udiv` by zero now gives all ones for both the quotient and the remainder.
- **ae9126982 (2026-10-05):**
  - Adds `mul_hi`. In v0.80, `CreateIntBinOp(mul_hi)` returns nullptr into StoreOperand (`dxbc_converter_base.cpp:1283`), so it probably crashes rather than causing silent sparkles [inf].
  - Fixes the eval_snapped type mismatch above.
  - Fixes GS passthrough detection.

### Dark snow [inf]
If Inf or NaN reaches the auto-exposure luminance pass, exposure could collapse and bright scenes would go dark. Check that compute pass in the same capture.

Test sources: `/private/tmp/claude-501/-Users-parthsingh/54265fde-afed-4e3e-9a2e-3324e9627dd4/scratchpad/nantest/` (`k.metal`, `run.swift`, `rt.swift`, `ftoi.swift`, `dn.swift`).


## (verified 38 claims, 5 corrected)

**God of War (2018) on Apple silicon: community reports on speckles and darkness (research 2026-10-10, adversarially re-verified 2026-10-10)**

Nobody reports a fix for the white speckles. The verified reports (2024-02 to 2026-04) cover CrossOver with the backend not stated, Whisky/GPTK, and D3DMetal, on M1, M3 Max and M4 Macs. The only community report that names DXMT is an unverifiable CodeWeavers excerpt [unk]. The user's own DXMT 0.80 setup is the solid DXMT data point. I found no Mac report of dark daytime or snow scenes.

**What I could and couldn't reach**
- **CodeWeavers forum:** Cloudflare challenge (wigolo `blocked_by_challenge`, 2026-10-10), and searching again did not bring back the excerpts [unk].
- **Reddit:** direct fetches get a block page. The pullpush API returned the submission and both comments when re-queried on 2026-10-10.
- **YouTube:** descriptions are readable; caption transcripts came back empty.
- **dxmt.report:** this is DXMT's end-user tracker, linked from the v0.60 and v0.70 notes. It redirects to a Discord invite and can't be searched [unk].

**1. Which backend renders it correctly**
- [unk] **CodeWeavers thread** https://www.codeweavers.com/support/forums/general/?t=27&msg=289498. Its claimed content could not be re-verified:
  - M3 Pro on CrossOver 23.5 showed white dots; ESync on/off made no difference.
  - CrossOver 25 with D3DMetal and with DXMT were both affected; DXVK would not launch.
  - Replies mention "snow-like" artifacts and call it a known issue.
- [obs] **Truwa MacGameTest** (https://www.youtube.com/watch?v=QlFfx2u0ioc, 2025-09-08):
  - Setup: Mac mini M4, CrossOver 26 Preview, GPTK 3 Beta 4, D3DMetal, MSync, DLSS.
  - Description: "snowfall is rendered as white dots on characters", no fix.
  - DXMT v0.60 or later also runs the game and enables HDR, but D3DMetal with DLSS is faster.
- [obs] **AppleGamingWiki** (https://www.applegamingwiki.com/wiki/God_of_War, revised 2026-06-28):
  - The CrossOver row is rated "Perfect", citing two tests:
    - CrossOver 21.1 on an M1 Air (2022-02-08), linking Tsai's DXVK video.
    - CrossOver 24.0.4 on an M3 Pro (2024-09-06): "runs stable", no backend named, no artifacts mentioned.
  - The Wine row is rated "Playable" (Heroic with GPTK wine-7.7, undated): white-dot noise on characters in low-light scenes.
- [inf] **The DXVK + MoltenVK route may not have had the speckles.**
  - The Reddit OP (2a) said Andrew Tsai's videos didn't show the spots.
  - Tsai's tutorial (https://www.youtube.com/watch?v=VD3v9NYllHo, 2022-01-20) includes the chapter "Enable DXVK and launch God of War".
  - This rests on one anecdote.
- [obs] **Linux:**
  - Proton #5511 (https://github.com/ValveSoftware/Proton/issues/5511): none of its 27 comments match white, dots, sparkle, speckle, dark or artifact (gh api, 2026-10-10).
  - DXVK issues mentioning God of War are crashes, launch failures and performance problems. The exception is #2443 (2022-01-17): a checkerboard rendering bug on Windows with an RDNA1 card, closed 2022-07-06. None report speckles.

**2. Speckle reports (paraphrased)**
- a. r/macgaming "God of war" (https://www.reddit.com/r/macgaming/comments/1avnm96/god_of_war/), nik-thegamer101, image post, 2024-02-20 [obs]:
  - M1 Air 16 GB on CrossOver.
  - White or transparent spots on the characters, which get worse when they move.
  - Tsai's videos didn't show them.
  - Also mentions input delay.
- b. seanman236, 2024-02-20: M3 Max 48 GB on CrossOver about a month earlier. Spots, speckles or sheen on character textures while they move. [obs]
- c. Select_Profit8723, 2024-02-21: saw it on Whisky too; YouTubers say it can't be fixed until a future update. [obs]
- d. The AppleGamingWiki Wine/GPTK row (above). [obs]
- e. The CodeWeavers thread. [unk]
- f. Truwa, 2025-09-08: D3DMetal on an M4. [obs]
- g. MacPlanet (https://www.youtube.com/watch?v=K6mR3lllvPM, 2025-04-25) [obs]:
  - M3 Air 24 GB, CrossOver 25.0.1, D3DMetal, ESync.
  - The description says the textures are slightly buggy.
  - Suggests the launch option `SteamDeck=1 %command%` for more fps.
- h. MacSHIFT (https://www.youtube.com/watch?v=g7Rt0fAfihg, 2026-04-16): M4 Max on CrossOver 26. Minor visual quirks that settings improve "to a fair extent"; no settings named. [obs]
- i. r/GodofWar 8i41bh (2018-05-09, before the PC release, so PS4 [inf]): white artifacts at the screen corners in the mountain region, per the search snippet. [obs; relevance unk]

**3. Dark daytime and brightness**
- [unk] No Mac report of dark daytime or snow scenes on any backend.
- [obs] **Official patch notes** (Steam news API, app 1593500):
  - v1.0.1 (2022-01-14) fixed an HDR issue that could make scenes too dark.
  - v1.0.5 (2022-02-04): HDR brightness is no longer affected by the SDR brightness setting.
- [obs] **PCGamingWiki** (https://www.pcgamingwiki.com/wiki/God_of_War, refcheck dated 2024-10-11):
  - In HDR mode, the Brightness setting is peak brightness.
  - The game outputs HDR10 at 10,000 nits with no tone mapping.
  - It recommends the RenoDX mod.
- [obs] **DXMT releases:**
  - v0.60 (2025-06-15) added HDR and proper colour-space support.
  - v0.70 (2025-10-17) fixed OMORI's "dark color due to unintended HDR colorspace". That fix is the app profile `dxgi.forceSDR=True` (src/util/config/config.cpp:52-54).
- [obs] **Whisky #875** (https://github.com/Whisky-App/Whisky/issues/875, 2024-03-19, open): a feature request saying God of War can't detect an HDR-capable card under D3DMetal.
- [obs] **Steam thread "Brightness"** (https://steamcommunity.com/app/1593500/discussions/0/3815158655074050393, 2023-06-12, PC [inf]): brightness is set through the blank "Screen Calibration" bar under Film Grain.
- [obs] **Steam thread "The Game is really Dark!!!"** (https://steamcommunity.com/app/1593500/discussions/0/4292566649771183597/, 2024-03-26, platform not stated):
  - Too dark even outdoors, with brightness and contrast at maximum.
  - Replies suggest disabling HDR.
  - No confirmed fix.

**4. Settings that fixed it**
- [obs] Nobody reports a verified fix.
- [unk] "ESync on/off and switching D3DMetal ↔ DXMT didn't help" comes only from the CodeWeavers thread.
- [obs] Workarounds mentioned, none tied to the speckles:
  - `SteamDeck=1` (MacPlanet), for fps.
  - DLSS rather than FSR (Truwa), for performance and image quality.
- [unk] No source tests HDR, Reflections, SSR, AO, Shadows or texture quality against the speckles.
- [obs] Setup guides:
  - macgameguide.com/game/god-of-war recommends D3DMetal with ESync.
  - CodeWeavers "Advanced Settings in CrossOver Mac 26" (modified 2026-02-10): Auto uses a per-game backend from a private database and falls back to wined3d.
- [unk] Which backend Auto picks for this game, and the CodeWeavers "Runs Great" rating.

**5. DXMT trackers and source (tag v0.80, 589adb7)**
- [obs] `gh issue list -R 3Shain/dxmt --search "God of War"` returns no issues.
  - GitHub search does find PR #114, merged 2026-01-12. It adds the NvAPI_DRS_CreateSession and NvAPI_DRS_LoadSettings stubs, "used by God of War and Steam".
- [obs] The DXMT wiki (HEAD 512ed1e, 5 pages) has no God of War entry.
- [obs] DXMT v0.40 (2025-03-13) fixed a God of War flicker caused by reading undefined components of shader atomic instructions.
- [obs] **FMA precision fixes:**
  - v0.30 (2025-03-13) fixed an FMA precision bug in Rise of the Tomb Raider.
  - `d3d11.defuseFma` is a separate, later option: commit 59bf42f3 (2026-04-22), auto-enabled only for Shadow of the Tomb Raider (config.cpp:59-62).
  - Since 3d8d2aa1 (2025-12-11), DXMT already uses mul+add for non-precise mad.

**6. Leads for the fix team [inf]**
- The speckles appear under D3DMetal (verified) and DXMT (the user's setup), and possibly not under DXVK + MoltenVK or Linux. That points at something common to Metal on Apple GPUs rather than a DXMT-only bug.
- Two descriptions say "snow": Truwa (verified) and the CodeWeavers thread [unk]. Possible causes:
  - **Depth testing:** snow particles or decals showing through characters.
  - **Depth bias:** a mismatch from how D24 depth is emulated.
- **Depth details in the source** [obs code]:
  - D24_UNORM_S8_UINT is emulated as Depth32Float_Stencil8 (`src/dxmt/dxmt_format.cpp:711-714`).
  - DepthBias is passed to Metal unchanged (`src/d3d11/d3d11_state_object.cpp:439-441` → `src/winemetal/unix/winemetal_unix.c:930`).
  - `MTL_DXGI_FORMAT_EMULATED_D24` is only checked in copy paths (`src/d3d11/d3d11_context_impl.cpp:3904,3943`).
  - D3D scales float-depth bias by 2^(exponent−23). Below depth 0.5 the bias therefore shrinks compared with D24's fixed 2^-24.
- [unk] Whether God of War uses D24 or depth bias in those passes. A GPU frame capture would settle it.
- **Darkness: `dxgi.forceSDR` covers less than its name suggests** [obs code]:
  - It only changes `IDXGIOutput6::GetDesc1` (`src/dxgi/dxgi_output.cpp:592-595`).
  - `CheckColorSpaceSupport` (`src/d3d11/d3d11_swapchain.cpp:1000-1008`) and `SetColorSpace1` (`:1024-1030`) ignore it.
  - `ConvertColorSpace` maps G2084/P2020 to HDR_PQ no matter what (`:54-66`).
  - `SetHDRMetaData` returns S_OK before using the metadata (`:1035`).
  - So a game that still calls SetColorSpace1(G2084), for example from a saved HDR setting, gets a PQ layer with no metadata. That would fit "dark with a tint".
  - [unk] Whether God of War does this. Check the game's HDR option and settings file, and a DXMT log.
- Calibrate with "Screen Calibration" before you judge the image.

Local scratch: `/private/tmp/claude-501/-Users-parthsingh/54265fde-afed-4e3e-9a2e-3324e9627dd4/scratchpad/gow/`:
- `pp.json` holds the Reddit comments.
- `r1.json` is a Reddit block page.
- Also there: DXMT release notes, a DXMT wiki clone, the PCGamingWiki and Steam news JSON, and the Whisky game list.

