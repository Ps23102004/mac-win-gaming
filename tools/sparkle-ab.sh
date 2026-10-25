#!/bin/bash
# A/B kit for the God of War white-sparkle bug on CodeWeavers Wine + D3DMetal.
# Usage: sparkle-ab.sh <status|base|all|d3dm|game|toggle NAME on|off|restore>
# Quit the game before running. Originals are saved once to backups/sparkle-ab/.
# Experiments come from workflow wf_4fb2b349-7cb (disassembly of D3DMetal 4.0b2).
set -euo pipefail

APPID=1593500
SUP="$HOME/Library/Application Support"
PROFILE="$SUP/notproton/profiles/$APPID.env"
INI="$SUP/Steam/steamapps/common/GodOfWar/settings.ini"
BK="$HOME/Developer/mac-win-gaming/backups/sparkle-ab"
mkdir -p "$BK"

[ -f "$BK/profile.orig" ] || cp "$PROFILE" "$BK/profile.orig"
[ -f "$BK/settings.ini.orig" ] || cp "$INI" "$BK/settings.ini.orig"

if pgrep -qf 'S:.*GoW.exe'; then echo "God of War is running; quit it first (it rewrites settings.ini on exit)." >&2; exit 1; fi

# profile: set KEY=VAL, or drop the key when VAL is empty
prof() {
  local key=$1 val=${2-}
  grep -v "^$key=" "$PROFILE" > "$PROFILE.tmp" || true
  [ -n "$val" ] && echo "$key=$val" >> "$PROFILE.tmp"
  mv "$PROFILE.tmp" "$PROFILE"
}
# settings.ini: replace the value, keep the trailing comment
ini() { sed -i '' -E "s/^($1=)[^ ;]*/\\1$2/" "$INI"; }

lean_log() { prof WINEDEBUG; }   # the +seh/+loaddll trace is for debugging only

case "${1:-status}" in
  status)
    echo "--- profile"; grep -E '^(D3DM_|NOTPROTON_ENGINE|WINEDEBUG)' "$PROFILE" || true
    echo "--- settings.ini"; grep -E '^(MotionBlur|FilmGrain|RenderScale|FSRQuality|DLSSQuality|HDR|ReflectionQuality|OcclusionQuality|ShadowQuality|AtmosphereQuality)=' "$INI"
    ;;
  base)    # known-good state from before the experiments
    cp "$BK/profile.orig" "$PROFILE"; cp "$BK/settings.ini.orig" "$INI"; lean_log; echo "restored baseline" ;;
  d3dm)    # D3DMetal-side knobs only (no visible quality cost)
    lean_log
    prof D3DM_IGNORE_D3D11_RENDER_BARRIERS 0   # honour render-to-render UAV barriers
    prof D3DM_FORCE_RTZ_TEXWRITE 1             # fp16 render-target writes round toward zero (no Inf)
    prof D3DM_EXE_OVERRIDE SWORN.exe           # enables fragment-colour NaN->0 flush (new shader cache)
    ;;
  game)    # every optional game pass off (G0 bisect)
    ini MotionBlur 0; ini FilmGrain 0; ini ReflectionQuality Disable; ini OcclusionQuality Disable
    ini RenderScale Off; ini FSRQuality Off
    ;;
  all) "$0" d3dm; "$0" game ;;
  toggle)
    name=${2:?name}; st=${3:?on|off}
    case "$name:$st" in
      barriers:on) prof D3DM_IGNORE_D3D11_RENDER_BARRIERS 0 ;; barriers:off) prof D3DM_IGNORE_D3D11_RENDER_BARRIERS ;;
      rtz:on) prof D3DM_FORCE_RTZ_TEXWRITE 1 ;;               rtz:off) prof D3DM_FORCE_RTZ_TEXWRITE ;;
      nanflush:on) prof D3DM_EXE_OVERRIDE SWORN.exe ;;        nanflush:off) prof D3DM_EXE_OVERRIDE ;;
      metalfx:on) prof D3DM_ENABLE_METALFX 1 ;;               metalfx:off) prof D3DM_ENABLE_METALFX ;;
      mtl4:off) prof D3DM_MTL4 0 ;;                           mtl4:on) prof D3DM_MTL4 1 ;;
      reflect:off) ini ReflectionQuality Disable ;;           reflect:on) ini ReflectionQuality Original ;;
      ao:off) ini OcclusionQuality Disable ;;                 ao:on) ini OcclusionQuality Original ;;
      motion:off) ini MotionBlur 0 ;;                         motion:on) ini MotionBlur 10 ;;
      grain:off) ini FilmGrain 0 ;;                           grain:on) ini FilmGrain 3 ;;
      scale:off) ini RenderScale Off ;;                       scale:on) ini RenderScale 85 ;;
      hdr:off) ini HDR Off ;;                                 hdr:on) ini HDR On ;;
      *) echo "unknown toggle $name:$st" >&2; exit 2 ;;
    esac ;;
  restore) "$0" base ;;
  *) sed -n 2,5p "$0"; exit 2 ;;
esac
