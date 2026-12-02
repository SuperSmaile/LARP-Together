#!/bin/sh
# 쿡 + pak. -VersionCookedContent 꼭 필요
cd "$(dirname "$0")/Osta" || exit 1
mkdir -p ../.cook_park
cp Osta.uproject ../.cook_park/Osta.uproject.bak
[ -d Plugins/LarpTools ] && mv Plugins/LarpTools ../.cook_park/
python -c "
import json; j=json.load(open('Osta.uproject')); j['Plugins']=[p for p in j['Plugins'] if p['Name'] not in ('LarpTools','GeometryScripting')]; json.dump(j,open('Osta.uproject','w'),indent='\t')"
restore() { mv ../.cook_park/LarpTools Plugins/ 2>/dev/null; cp ../.cook_park/Osta.uproject.bak Osta.uproject; }
trap restore EXIT
"/z/games/UE_5.5/Engine/Build/BatchFiles/RunUAT.bat" BuildCookRun -project="$(cygpath -wa Osta.uproject)" -noP4 -platform=Win64 \
  -clientconfig=Development -cook -stage -pak -iostore -compressed -VersionCookedContent -nocompileeditor -nocompile -unattended -utf8output \
  > ../../build/ue_cook.log 2>&1
e=$?; tail -3 ../../build/ue_cook.log; ls -la Saved/StagedBuilds/Windows/Osta/Content/Paks/ | grep -E "pakchunk10[01]"; echo "exit $e"
exit $e
