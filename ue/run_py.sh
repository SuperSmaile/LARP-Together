#!/bin/sh
cd "$(dirname "$0")/Osta" || exit 1
n=$(basename "$1" .py); L="../../build/ue_$n.log"
"/z/games/UE_5.5/Engine/Binaries/Win64/UnrealEditor-Cmd.exe" "$(cygpath -wa Osta.uproject)" -run=pythonscript -script="$(cygpath -wa "$1")" -unattended -nopause -nosplash -nullrhi -stdout -FullStdOutLogOutput > "$L" 2>&1
e=$?; grep -E "LARP_|LogPython: Error|Traceback|Error: " "$L" | grep -v -E "aqProf|Vtune" | head -40; echo "exit $e (log $L)"
