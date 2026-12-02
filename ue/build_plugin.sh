#!/bin/sh
cd "$(dirname "$0")" || exit 1
H=../build/LarpToolsHost
mkdir -p "$H/Plugins"
rm -rf "$H/Plugins/LarpTools"; cp -r LarpTools "$H/Plugins/LarpTools"
[ -f "$H/HostProject.uproject" ] || printf '{\n\t"FileVersion": 3,\n\t"Plugins": [ { "Name": "LarpTools", "Enabled": true } ]\n}\n' > "$H/HostProject.uproject"
E=/z/games/UE_5.5/Engine
"$E/Binaries/ThirdParty/DotNet/8.0.300/win-x64/dotnet.exe" "$(cygpath -w $E/Binaries/DotNET/UnrealBuildTool/UnrealBuildTool.dll)" \
  UnrealEditor Win64 Development -Project="$(cygpath -wa $H/HostProject.uproject)" -plugin="$(cygpath -wa $H/Plugins/LarpTools/LarpTools.uplugin)" \
  -NoUBA -NoUBALocal -noubtmakefiles -nohotreload > ../build/ue_buildplugin.log 2>&1
e=$?; grep -E "error|Result:|Total execution" ../build/ue_buildplugin.log | tail -6
if [ $e -eq 0 ]; then
  rm -rf Osta/Plugins/LarpTools; mkdir -p Osta/Plugins/LarpTools
  cp LarpTools/LarpTools.uplugin Osta/Plugins/LarpTools/
  cp -r "$H/Plugins/LarpTools/Binaries" Osta/Plugins/LarpTools/
  ls Osta/Plugins/LarpTools/Binaries/Win64
fi
echo "exit $e"
exit $e
