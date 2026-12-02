#!/bin/sh
cd "$(dirname "$0")/.." || exit 1
n=$(powershell -NoProfile -Command "@(Get-Process Osta-Win64-Shipping -ErrorAction SilentlyContinue | Where-Object { \$_.Path -like '*\osta-coop\*' }).Count")
[ "$n" != "0" ] && { echo "game copy running ($n) - close it first (sh stop.sh)"; exit 1; }
S=ue/Osta/Saved/StagedBuilds/Windows/Osta/Content/Paks; D=game/Osta/Content/Paks/LogicMods
for e in pak ucas utoc; do cp "$S/pakchunk100-Windows.$e" "$D/LARPTogetherAssets.$e" || exit 1; done
if [ -f "$S/pakchunk101-Windows.utoc" ]; then
  for e in pak ucas utoc; do cp "$S/pakchunk101-Windows.$e" "$D/ZIS5Assets.$e" || exit 1; done
fi
ls -la "$D" | grep -E "LARP|ZIS5"
