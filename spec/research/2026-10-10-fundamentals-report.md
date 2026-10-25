# Mac Windows-gaming fundamentals: CrossOver, D3DMetal, sparkles, performance, options (2026-10-10)

Produced by workflow wf_b927c6fd-0e0: 7 research angles (public docs, LGPL source, issue trackers, community), each
fact-checked by a skeptic, then synthesized. No game launches; no disassembly of CrossOver or Apple binaries.
Full per-claim dossier (300 findings with sources and verdicts): `spec/research/2026-10-10-fundamentals-dossier.md`.

Main-thread spot checks after the run (2026-10-10):
- `metalperftrace` exists on this Mac; the FPS/GPU numbers in section 4 come from macOS 27's always-on Metal metrics of
  the owner's OWN past sessions (not new launches).
- Our CodeWeavers 25.1 build does contain msync (`strings wineserver` → 37 hits; ntdll.so has WINEMSYNC/WINEESYNC) and
  every God of War run so far used WINEMSYNC=0.
- LG external display: 6016x3384, UI 3008x1692 @ 144 Hz. Built-in: 3456x2234 (2x).
- Dormison (kageroumado): Wine 11.16 + wine-staging + msync+ + GPTK 3.0/4.0 host-callback table + DXMT + DXVK +
  MetalFX-spatial presenter + frame limiter + arm64 wineserver; LGPL; created 2026-09-27, release r5 2026-10-10.
  Sevoflurane (MIT, 22 stars) is its app: Windows Steam hidden in a bottle, native Mac UI. Its README says it applies a
  "byte-exact fix" to known-bad D3DMetal builds — that part would conflict with Apple's licence §2D; Dormison's Wine
  patches do not.
- CrossOver 26.3 source release (Wine 11.0 base) is what Dormison, dappermint/winecx-gptk and highball-engine build on.

---

# God of War on Mac: CrossOver internals, sparkles, performance (2026-10-10)

**Key.** Tags: **obs** = seen, **inf** = inferred, **unk** = unknown. Source prefixes: CF = crossover-fundamentals, AG = apple-gptk-docs, GC = gow-community, SR = sparkle-root-cause, AL = alternatives-landscape, PF = performance, FP = future-path; `-sk` = skeptic note. Status: V = VERIFIED, u = unverified, R = REFUTED (the corrected text is what's used here).

## 1. How CrossOver works, and what our engine lacks

**What CrossOver is**
- obs: CodeWeavers Wine, plus 177 CW/CX hack markers covering 65 bugs, plus closed parts: the ARM64 GUI, the Python bottle tools, the `bin/wine` wrapper and `cxcompatdb.so` (a per-game database) [CF-F18 u, CF-F8 V, CF-F10 u].
- obs (community): a bottle is environment variables in `cxbottle.conf`. `CX_GRAPHICS_BACKEND` is never read by Wine; cxcompatdb applies it per process. Defaults are Auto backend, MSync off, DLSS off. The wrapper exports `ROSETTA_ADVERTISE_AVX=1` [CF-F9 u].
- obs: Wine, wineserver and D3DMetal all run x86_64 under Rosetta [PF-F7 u, AL-F13 V]. CW Wine has Rosetta fixes that WineHQ lacks, such as the M3 MXCSR restore and cross-process retranslation [CF-F17 u].

**The D3DMetal glue** (obs; all LGPL)
- CW HACK 22434: loads libd3dshared and registers PE modules as non-native code regions [CF-F3 V].
- CX Hack 23015: nine Nt* syscalls get both a sysv and an ms_abi body, chosen by caller address [CF-F4 u].
- CW HACK 22435: exports `__wine_unix_call` [CF-F5 u].
- `d3dmetal.c`: the `macdrv_functions` table [CF-F5 u].
- CW Hack 24067: hooks used by cxcompatdb [CF-F8 V].

**How it came about**
- obs: Apple's 2023 GPTK Wine was CrossOver 22.1.1 plus Apple's glue, shipped as an LGPL Homebrew formula. CodeWeavers says it "did not work with Apple" on it, and later rebuilt the glue itself [CF-F6 u, AG-F8 u, CF-F7 u].
- obs: since GPTK 3, Apple ships no Wine of its own [AG-F9 u, AG-F11 R].
- obs (community): D3DMetal runs only on CrossOver-derived Wine [AL-F25 u].
- unk: CrossOver may have a special agreement with Apple to bundle D3DMetal [AL-sk].
- **obs: stock CrossOver 26, with D3DMetal, DLSS and MSync, shows the same white dots. Paying for it would not fix them** [CF-F1 V, AL-F40 V].

**What our engine lacks, ranked by impact on games** (inf)
1. cxcompatdb. A free stand-in can use the exported hooks [CF-F8 V].
2. The CX 26.3 / Wine 11.0 base. Its source is public [CF-F16 u, GC-F36 u]. It adds:
   - XGETBV emulation
   - `WINE_HEAP_ZERO_MEMORY`
   - new DXMT/D3DMetal client surfaces
3. Libraries: FreeType, GnuTLS, Vulkan/MoltenVK (so no DXVK), GStreamer and SDL2 [CF-F15 u].
4. DLSS through MetalFX is not wired up [CF-F14 u].
5. Apple's one-image libd3dshared layout. We have three images; the effect is unknown [CF-F11 V, CF-F12 R].
6. Per-bottle backend switching.

Also:
- inf: the D3DMetal 4.0 host-callback table is missing, and Dormison says CX 26.3 lacks it too [AL-F22 u].
- obs: built but unused:
  - msync: `WINEMSYNC=0` on every run [AL-F37 V, PF-F1 V]
  - `WINENCPU`: never forwarded to the game [PF-F21 u]

## 2. The sparkle

**What the reports have in common**
- obs: it appears under D3DMetal (GPTK 1 to 4b2), DXMT and DXVK/MoltenVK, on M1 through M4. One report is on an M3 Pro with 36 GB, the same as yours. It shows in low light, on Kratos and Atreus [GC-F1 V, GC-F3 V, GC-F4 V, GC-F5 u, GC-F7 u].
- inf: there are no reports on Windows or Linux; ProtonDB rates it Platinum [GC-F19 V, SR-F29 u].
- unk: the M5 "5/5" reports come from one user and never check low-light scenes [GC-F6 u, GC-sk].

**Ruled out**

| Candidate | Why | Tag |
|---|---|---|
| Our engine | stock CrossOver shows the dots [CF-F1 V] | obs |
| Rosetta FP / AVX | every probe matched x86; dots were reported on macOS 14, before Rosetta could advertise AVX [SR-F16 u, SR-F17 u, GC-sk] | obs/inf |
| Vendor ID alone | dots under both 0x1002 and 0x106B [GC-F14 V] | inf |
| Single-op NaN/Inf idioms, `sin` | both layers match D3D [SR-F9 V] | obs |
| DXMT-only bugs (f32tof16, OOB reads) | D3DMetal is correct here [SR-F7 V, SR-F15 u] | obs |
| Overlay shim | CrossOver has no shim and still shows dots [CF-F26 u] | inf |
| ESync, DLSS, FSR | little or no change [GC-F1 V, CF-F1 V, GC-F4 V] | obs |
| Everything already tried (task brief): HDR, AO, reflections, blur, grain, render scale, the D3DM and DXMT knobs | no effect | obs |

**Ranking of likely causes** (inf; each would affect every Metal backend; none tested yet)
1. **Inf or NaN produced in shading, then smeared by the always-on TAA.**
   - a) Overflow in fp16 or R11G11B10 render targets. D3D requires the largest finite value; Metal probably produces Inf. Low light means auto-exposure pushes values up [SR-sk]. Test: write 70000 and 1e6 into those formats with mprobe, on both layers.
   - b) Inf or NaN in vertex interpolants. Apple says this "incurs undefined GPU behavior" (obs) [AG-F15 V]. Test: run with `MTL_SHADER_VALIDATION=1 MTL_SHADER_VALIDATION_REPORT_TO_STDERR=1`.
2. **Undefined values.**
   - a) obs: DXMT never zero-initialises registers. vkd3d-proton#3339 traced dots after TAA to the same cause. Whether D3DMetal does is unknown [SR-F11 u, SR-F12 u].
   - b) "DontCare" tile-memory loads and stores [AG-sk]. Test: `MTL_DEBUG_LAYER=1` with `..._VALIDATE_LOAD_ACTIONS=1` and `..._STORE_ACTIONS=1`. If the dots change colour, it is tile memory.
3. **Fast-math rewrites.** Metal Shader Converter 4.0 turns its NaN/Inf optimisation on by default; whether D3DMetal uses it is unknown. DXMT has no switch to turn fast math off [AG-F13 V, AG-F14 u, SR-F19 u]. Test: a DXMT build with fast math off.
4. **Border colour (32,32,32,32) returned as white** by both layers [SR-F1 V, SR-F2 V]. Ranked lower: DXVK-macOS returns black and still shows dots, and a wrong border would change whole regions, not single pixels [SR-F4 R, SR-sk, SR-F3 R]. Test: log the sampler details, then switch the fallback colour.
5. **Inside the game itself.** One PS5 report mentions similar dots; Linux shows none, so this is weak [GC-sk]. Test: the GoW.NoTAA patch [GC-A2].

**The decisive test**
- A Metal frame capture, with pixel history on one dot.
- DXMT can capture in-process with SIP left on: `MTL_CAPTURE_ENABLED=1 DXMT_CAPTURE_EXECUTABLE=GoW DXMT_CAPTURE_FRAME=<n>` (obs) [SR-F27 u].
- For D3DMetal, gpucapture may work with SIP on; this is untested (inf) [AG-F19 u].

**Fix path**
- inf, **DXMT**: build a fork in CI with switches for border colour, zero-init, fast math and fp16 clamping, find the culprit (3-6 h), then upstream the fix (1-2 days). Upstream fixes also reach CrossOver users [SR-A4, SR-A5, SR-sk].
- obs, **D3DMetal: cannot be fixed without modifying Apple's binary.** It has no documented knob for any of these causes, and the licence (§2D) forbids modifying it [AG-F1 V, AG-F10 V]. The only route is Feedback Assistant [SR-A6].
- unk: an interception shim would not patch the binary, but its licence status is unclear [AL-sk].
- obs: some earlier D3DMetal facts came from disassembly, which the licence forbids. Quarantine them [AG-F12 u].

## 3. Options

| Option | Cost | Stack / notes |
|---|---|---|
| CrossOver 26.3 | paid | Wine 11.0, closed database; same dots [AL-F20 u] |
| CrossOver ARM64 Preview | paid | FEX + ARM64 DXMT; no D3DMetal [AL-F4 V] |
| Our fork, CW 25.1 | free | Wine 10.0 + D3DMetal 4b2. DXMT runs on WineHQ 11.15, whose DXMT interface broke [AL-F17 u] |
| CX 26.3 source / dappermint winecx-gptk | free | Wine 11.0 / 11.19 [CF-F16 u, AL-F25 u] |
| Highball | free GPL-3 | CX 26.3 engine, renderer overlays, CC0 database [GC-F35 u, AL-F28 u] |
| Dormison / Sevoflurane | free | has the D3DMetal 4 host table; 2 weeks old; Sevoflurane patches D3DMetal, which §2D forbids [AL-F23 u, AL-F24 u] |
| Sikarugir, frankea/Whisky | free | Wine 11 + D3DMetal/DXMT [AL-F27 u, AL-F26 u] |
| Heroic + Gcenx GPTK | free | Wine 7.7; dots reported [AL-F31 u] |
| DXVK 3 on KosmicKrisp | free, experimental | Vulkan on Metal 4 [FP-F27 u] |
| Not fit | — | Whisky, Mythic, Lutris, Parallels, VMware, GeForce NOW free tier [AL-F26, F30, F32, F38, F39 u] |

**Best free stack today** (inf)
- One CodeWeavers-source Wine, with msync on and a frame cap matched to the display's refresh rate.
- Two renderers, chosen per game by measurement:
  - DXMT: we can fix it, it has an ARM path, and it paced frames better in our metrics [AG-F20 u].
  - D3DMetal (unmodified, user-imported): needed for DX12, and fastest for GoW with DLSS in one community test [CF-F1 V, AL-sk].

**The 2027 bet** (inf)
- ARM64 Wine + FEX + ARM64EC DXMT [AL-F10 u, FP-F21 R].
- It needs Apple's cross-architecture entitlement. The free-account variant was reported blocked [FP-F6 V, FP-F8 u].
- obs: D3DMetal is x86_64 only [FP-F15 V].

**Rosetta deadline** (obs)
- macOS 27 is the last release with general Rosetta. From macOS 28 it covers only "certain older, unmaintained games" [FP-F1 V, FP-F2 V].
- unk: whether Wine counts [FP-F3 u].
- Recommendation: stay on macOS 27 for gaming until an ARM stack works [FP-A8].

**Licence** (obs)
- Non-commercial redistribution is allowed.
- Modification is forbidden.
- Use is limited to developing, testing or evaluating games [AG-F10 V, AG-F11 R].

## 4. Performance, heat, consistency

**Where the time goes**
- inf: **The GPU is the limit.** At 3008x1692, both renderers take about 41.5 ms of GPU time per frame, a ceiling of roughly 24 fps [AG-F20 u, AG-sk]. obs: that resolution has 2.4x the pixels of the public M3 Pro reference (60-80 fps) [PF-F10 V, PF-F11 u].
- inf: CPU cost per frame is about the same on both renderers. Translation roughly doubles CPU use in general, so 230-290% may simply be normal [AG-F20 u, PF-F8 u].
- obs: all synchronisation goes through the wineserver [PF-F1 V].
- inf: **"DXMT felt faster" is about pacing.**
  - Frame-interval spread: 18.6 ms on D3DMetal vs 5.5 ms on DXMT.
  - Frame rate: 22.9 vs 28.9 fps [AG-F20 u].
  - Confounds: a 60 fps cap on the 144 Hz LG does not divide evenly, and the two runs used different Wine builds [PF-F13 V, PF-F17 R, PF-F16 u].
- obs: the data has gaps.
  - The one CPU figure was taken with the screen locked.
  - The hour-long run was mostly off-screen.
  - Profiles are never logged [PF-F17 R, AG-F21 u, PF-F30 u].
- inf: Game Mode probably never turns on [PF-F15 u].

**Levers, ranked**

| # | Lever | Effect | Evidence |
|---|---|---|---|
| 1 | Fewer pixels: DLSS via MetalFX, FSR2, or RenderScale 70-75 | largest | inf; AG-F20 u, CF-F1 V |
| 2 | Cap that divides the refresh rate: turn on VRR, or use 48/72 fps | steady frame times | inf; PF-F13 V, AG-F22 u |
| 3 | `WINEMSYNC=1` | less CPU; more fps only if CPU-bound (one game went 93 to 219 fps) | obs elsewhere; PF-F3 V, PF-F4 u |
| 4 | Both renderers on the same Wine | a fair comparison | inf; PF-F29 u |
| 5 | Thread-priority (QoS) backport | less heat | inf; PF-F16 u |
| 6 | `WINENCPU`, AVX=0, Steam overlay off | ±5-10% | inf; PF-F21 u, SR-F18 u |
| — | `D3DM_MTL4` | probably no effect (DX12 only), though a Metal 4 queue appears | unk; AG-F2 u, PF-F33 u |

**Measurement protocol** [PF-A1, AG-A3]
1. Log the profile in every run.
2. Use one save, AC power, a 10-minute idle cold start, and three 120 s runs [PF-F9 u].
3. Turn on the Metal HUD and its log.
4. Record with `powermetrics` and `sample`.
5. Then compare with `metalperftrace` [AG-F20 u].
6. Keep a change only if the median beats the run-to-run spread. Discard the first run after a D3DM knob change (shader-cache rebuild) [PF-F22 u].

## 5. Visual quality

- obs: **MetalFX through D3DMetal.** Rename `nvngx-on-metalfx` to `nvngx`, copy `nvngx.dll` and `nvapi64.dll` into system32, and set `D3DM_ENABLE_METALFX=1` [AG-F3 u, CF-F14 u].
- obs: **MetalFX through DXMT.** Set `DXMT_ENABLE_NVEXT=1`. No Apple licence is involved [PF-sk].
- unk: whether the game offers DLSS while the GPU reports as AMD. obs (community): DLSS beats FSR [CF-F1 V].
- obs: DXMT spatial MetalFX: `DXMT_METALFX_SPATIAL_SWAPCHAIN=1` [AL-F34 u]. Community: FSR worsens the image [GC-F25 u].
- obs: Retina mode is off, so the game is upscaled with a nearest-neighbour filter [AG-F23 u]. inf: use Retina only on the built-in display, never the 6K LG [PF-A3].
- obs: the game's HDR is 10,000-nit HDR10 with no tone mapping [GC-F20 u]. Keep HDR off. TAA is always on; GoW.NoTAA for diagnosis [GC-F21 u].

## 6. Plan

**Do now**

| # | Step | Effort | Proves |
|---|---|---|---|
| 1 | Logging + baseline | 1 h | GPU- vs CPU-bound |
| 2 | `WINEMSYNC=1` | 5 min | CPU share of sync |
| 3 | Refresh-matched cap / VRR | 20 min | pacing |
| 4 | Apple's GPTK file layout; drop `D3DM_WINE_UNIX_CALL=1`; check `vmmap` | 15 min | one D3DMetal image |
| 5 | DLSS via MetalFX; fix engine-path overrides in compat_run.sh | 30-60 min | biggest lever |
| 6 | Same-Wine A/B of the two renderers | 1-2 h | which renderer |
| 7 | Sparkle triage (validation layers, settings) | 2 h | causes 1b and 2b |
| 8 | mprobe fp16 overflow test | unk | cause 1a |
| 9 | Frame capture | 1-2 h | which shader |
| 10 | DXMT fork, then upstream fix | 3-6 h, then 1-2 days | root cause, fixed |
| 11 | Feedback Assistant report to Apple | 30 min | D3DMetal route |
| 12 | Drop `D3DM_MTL4`; forward `WINENCPU`; fix licence text | 1 h | no placebo knobs |

**Next**
- Rebase onto CX 26.3 and add the missing libraries (1-2 days).
- Open-source cxcompatdb stand-in.
- QoS backport.
- Proton's lsteamclient source redirect in place of the ntdll detour [FP-A4].

**Wait for**
- CrossOver 27 source [AL-F4 V]
- Shanks' arm64 Wine MRs [FP-F9 u]
- DXMT 1.0 [FP-F19 V]
- arm64 D3DMetal; free entitlement (unk)

**Stop**
- Tweaking D3DMetal knobs [FP-A9, CF-A1].

## 7. Open questions (unk)

- Which pass draws the dots, and what D3DMetal does internally.
- Whether DLSS is offered on the AMD adapter.
- What `D3DM_WINE_UNIX_CALL` does.
- How CPU time actually splits.
- Whether gpucapture works with SIP on.
- Whether macOS 28's Rosetta covers Wine.
- Whether the licence covers recreational play.
