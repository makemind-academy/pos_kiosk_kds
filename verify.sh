#!/bin/bash
# pos-kiosk-kds — one server, three screens, verified in AppPlayer through its tabs.
set -euo pipefail
cd "$(dirname "$0")"
echo "   [build] terminal_sim (C)"
( cd terminal_sim && cc -O2 -o terminal_sim terminal_sim.c )
echo "   [analyze] store_server"
( cd store_server && dart pub get >/dev/null && dart analyze | tail -1 )
echo "   [player] order at the kiosk, finish in the kitchen, charge at the till"
rm -f captures/*.png
python3 verify.py
COUNT=$(ls captures/*.png | wc -l | tr -d ' ')
[ "$COUNT" -eq 6 ] || { echo "   expected 6 captures, got $COUNT"; exit 1; }
