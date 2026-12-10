#!/usr/bin/env bash
# Drives the emulator: ui.sh shot NAME | ui.sh list | ui.sh tap "label" | ui.sh type "text" | ui.sh key CODE
E="adb -s ${DEVICE:-192.168.100.2:5557}"
OUT="$(dirname "$0")/out"; mkdir -p "$OUT"
case "$1" in
  shot) $E exec-out screencap -p > "$OUT/$2.png"; echo "$OUT/$2.png" ;;
  list) $E shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; $E exec-out cat /sdcard/ui.xml | python -c "
import sys,re
x=sys.stdin.read()
for m in re.finditer(r'<node [^>]*>', x):
    n=m.group(0); d=lambda k:(re.search(k+r'=\"([^\"]*)\"',n) or [None,''])[1]
    t=(d('text') or d('content-desc')).replace('&#10;',' / ')
    if t: print(t[:70],'@',d('bounds'))" ;;
  tap) $E shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; xy=$($E exec-out cat /sdcard/ui.xml | python -c "
import sys,re
want=sys.argv[1].lower(); best=None
for m in re.finditer(r'<node [^>]*>', sys.stdin.read()):
    n=m.group(0); d=lambda k:(re.search(k+r'=\"([^\"]*)\"',n) or [None,''])[1]
    t=(d('text')+' '+d('content-desc')).lower()
    if want in t:
        a=list(map(int,re.findall(r'\d+',d('bounds')))); area=(a[2]-a[0])*(a[3]-a[1])
        if area>0 and (best is None or area<best[0]): best=(area,(a[0]+a[2])//2,(a[1]+a[3])//2)
print('' if best is None else f'{best[1]} {best[2]}')" "$2"); [ -z "$xy" ] && { echo "not found: $2"; exit 1; }; $E shell input tap $xy; echo "tapped $2 at $xy" ;;
  type) $E shell input text "$(printf '%s' "$2" | sed 's/ /%s/g')" ;;
  key) $E shell input keyevent "$2" ;;
esac
