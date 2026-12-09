#!/usr/bin/env bash
# Runs the Wiistero interoperability scenarios on a running Android emulator or device (adb must see exactly one), against
# unmodified Trystero 0.27.0 on this machine. This is what .github/workflows/emulator.yml runs; docs/platform-development/testing.md in the core repository
# describes the same procedure by hand.
#
#   scripts/android_interop.sh <core checkout> <directory with wiistero_hwtest_android> [extra run-hardware.mjs options]
#
# The core checkout needs `npm install` done in tests/interop. The orchestrator (tests/hardware/run-hardware.mjs) listens on this
# machine's LAN address; the emulator reaches it through its NAT.
set -euo pipefail

core="$(cd "$1" && pwd)"
bin="$(cd "$2" && pwd)"
shift 2

lan_ip="${WIISTERO_LAN_IP:-$(hostname -I | awk '{print $1}')}"
log_dir="$(mktemp -d)"
echo "orchestrator on $lan_ip, logs in $log_dir"

adb push "$bin/wiistero_hwtest_android" /data/local/tmp/ > /dev/null
adb shell chmod +x /data/local/tmp/wiistero_hwtest_android

(cd "$core/tests/hardware" && exec node run-hardware.mjs --lan-ip "$lan_ip" --timeout-scale 3 "$@") > "$log_dir/orchestrator.log" 2>&1 &
orchestrator=$!
adb shell /data/local/tmp/wiistero_hwtest_android --host "$lan_ip" --port 7777 > "$log_dir/agent.log" 2>&1 &
agent=$!

status=0
wait "$orchestrator" || status=$?
kill "$agent" 2> /dev/null || true

echo "=== orchestrator"
cat "$log_dir/orchestrator.log"
if [ "$status" -ne 0 ]; then
  echo "=== agent (the device side)"
  tail -n 200 "$log_dir/agent.log"
fi
exit "$status"
