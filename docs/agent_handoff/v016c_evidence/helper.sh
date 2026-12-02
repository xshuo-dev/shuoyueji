#!/usr/bin/env bash
# Helpers for V016-C device verification
set -e
ADB="$LOCALAPPDATA/Android/Sdk/platform-tools/adb.exe"
EVDIR="F:/Between-Us/docs/agent_handoff/v016c_evidence"

# Center of a uiautomator node matching content-desc substring
center_of() {
  local s=$1 desc=$2
  "$ADB" -s "$s" shell uiautomator dump /sdcard/window_dump.xml >/dev/null 2>&1
  local node
  node=$("$ADB" -s "$s" shell cat /sdcard/window_dump.xml 2>/dev/null | tr -d '\r' | grep -oE "<node [^>]*content-desc=\"[^\"]*${desc}[^\"]*\"[^>]*/>" | head -1)
  if [ -z "$node" ]; then echo ""; return; fi
  local bounds
  bounds=$(echo "$node" | grep -oE "bounds=\"\[[0-9]+,[0-9]+\]\[[0-9]+,[0-9]+\]\"")
  local x1 y1 x2 y2 cx cy
  x1=$(echo "$bounds" | grep -oE "\[[0-9]+," | tr -d '[' | tr -d ',')
  y1=$(echo "$bounds" | grep -oE ",[0-9]+\]" | head -1 | tr -d ',' | tr -d ']')
  x2=$(echo "$bounds" | grep -oE "\[[0-9]+," | tail -1 | tr -d '[' | tr -d ',')
  y2=$(echo "$bounds" | grep -oE ",[0-9]+\]" | tail -1 | tr -d ',' | tr -d ']')
  cx=$(( (x1 + x2) / 2 ))
  cy=$(( (y1 + y2) / 2 ))
  echo "$cx $cy"
}

tap_desc() {
  local s=$1 desc=$2
  local xy
  xy=$(center_of "$s" "$desc")
  if [ -z "$xy" ]; then echo "NOT FOUND: $desc"; return 1; fi
  "$ADB" -s "$s" shell input tap ${xy% *} ${xy#* }
}

screenshot() {
  local s=$1 name=$2
  "$ADB" -s "$s" exec-out screencap -p > "$EVDIR/${s}_${name}.png"
  ls -l "$EVDIR/${s}_${name}.png"
}

wait_for_desc() {
  local s=$1 desc=$2 timeout=${3:-20}
  for i in $(seq 1 "$timeout"); do
    if center_of "$s" "$desc" >/dev/null && [ -n "$(center_of "$s" "$desc")" ]; then
      return 0
    fi
    sleep 1
  done
  return 1
}

launch_home() {
  local s=$1
  "$ADB" -s "$s" shell am force-stop com.peakvision.between_us
  "$ADB" -s "$s" shell am start -n com.peakvision.between_us/.MainActivity
  sleep 4
}
