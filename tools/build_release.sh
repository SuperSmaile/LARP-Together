#!/bin/sh
set -e
VER="${1:-1.0}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/game/Osta/Binaries/Win64"
MOD="$SRC/ue4ss/Mods/CoopProbe"
NAME="Osta_LARP-Together-$VER"
OUT="$ROOT/dist/$NAME"
W="$OUT/Osta/Binaries/Win64"
rm -rf "$OUT" "$ROOT/dist/$NAME.zip"
mkdir -p "$W/ue4ss/Mods/LARPTogether/Scripts" "$W/ue4ss/Mods/LARPTogether/tex"

cp "$SRC/dwmapi.dll" "$W/"
cp "$SRC/ue4ss/UE4SS.dll" "$SRC/ue4ss/LICENSE" "$W/ue4ss/"
cp -r "$SRC/ue4ss/UE4SS_SDK_Backends" "$W/ue4ss/" 2>/dev/null || true
sed -e 's/^ConsoleEnabled = 1/ConsoleEnabled = 0/' -e 's/^GuiConsoleEnabled = 1/GuiConsoleEnabled = 0/' \
    -e 's/^GuiConsoleVisible = 1/GuiConsoleVisible = 0/' "$SRC/ue4ss/UE4SS-settings.ini" > "$W/ue4ss/UE4SS-settings.ini"
for m in shared BPModLoaderMod BPML_GenericFunctions Keybinds; do cp -r "$SRC/ue4ss/Mods/$m" "$W/ue4ss/Mods/"; done
cat > "$W/ue4ss/Mods/mods.txt" <<'EOF'
BPML_GenericFunctions : 1
BPModLoaderMod : 1
LARPTogether : 1

; Built-in keybinds, do not move up!
Keybinds : 1
EOF

cp "$MOD/Scripts/main.lua" "$W/ue4ss/Mods/LARPTogether/Scripts/"
cp "$MOD"/coop_*.lua "$MOD/puppet.lua" "$W/ue4ss/Mods/LARPTogether/"
cp "$MOD/tex/white.png" "$W/ue4ss/Mods/LARPTogether/tex/"
for p in miku teto neru euro50 bank; do
  mkdir -p "$W/ue4ss/Mods/LARPTogether/puppets/$p"
  cp "$MOD/puppets/$p/model.lua" "$W/ue4ss/Mods/LARPTogether/puppets/$p/"
  cp "$MOD/puppets/$p/"*.png "$W/ue4ss/Mods/LARPTogether/puppets/$p/" 2>/dev/null || true
done
grep -q 'slot="' "$W/ue4ss/Mods/LARPTogether/puppets/bank/model.lua" && rm -f "$W/ue4ss/Mods/LARPTogether/puppets/bank/"*.png
echo "$VER" > "$W/ue4ss/Mods/LARPTogether/VERSION.txt"
if [ -f "$MOD/bridge/LARPBridge.exe" ]; then
  mkdir -p "$W/ue4ss/Mods/LARPTogether/bridge"
  cp "$MOD/bridge/LARPBridge.exe" "$MOD/bridge/steam_api64.dll" "$W/ue4ss/Mods/LARPTogether/bridge/"
else
  echo "WARNING: no bridge/LARPBridge.exe - Steam buttons will say the bridge is missing"
fi

PAKS="$ROOT/game/Osta/Content/Paks/LogicMods"
if [ -f "$PAKS/LARPTogetherAssets.utoc" ]; then
  mkdir -p "$OUT/Osta/Content/Paks/LogicMods"
  for e in pak ucas utoc; do cp "$PAKS/LARPTogetherAssets.$e" "$OUT/Osta/Content/Paks/LogicMods/"; done
else
  echo "WARNING: no LARPTogetherAssets pak - mod items (shlemofon) will be missing"
fi

cp "$ROOT/release/README_RU.md" "$OUT/README_RU.md"
cp "$ROOT/release/README_EN.md" "$OUT/README_EN.md"
cp "$ROOT/CREDITS.md" "$OUT/CREDITS.md"
[ -f "$ROOT/release/INSTALL_STEAM_RU.md" ] && cp "$ROOT/release/INSTALL_STEAM_RU.md" "$OUT/INSTALL_STEAM_RU.md"
[ -f "$ROOT/release/INSTALL_STEAM_EN.md" ] && cp "$ROOT/release/INSTALL_STEAM_EN.md" "$OUT/INSTALL_STEAM_EN.md"

WOUT=$(cygpath -w "$OUT" 2>/dev/null || echo "$OUT")
WZIP=$(cygpath -w "$ROOT/dist/$NAME.zip" 2>/dev/null || echo "$ROOT/dist/$NAME.zip")
powershell -NoProfile -Command "Compress-Archive -Path '$WOUT\\*' -DestinationPath '$WZIP' -Force"
echo "built $ROOT/dist/$NAME.zip"
