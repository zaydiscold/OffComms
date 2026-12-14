#!/bin/bash
# Passive process CPU measurement. Keep the mic route and capture state alike across runs.
set -euo pipefail
python3 - "${1:-$(pgrep -x OffComms)}" "${2:-15}" <<'PY'
import subprocess, sys, time
pid, seconds = int(sys.argv[1]), float(sys.argv[2])
def read():
    cpu, rss = subprocess.check_output(["ps", "-p", str(pid), "-o", "time=,rss="], text=True).split()
    ticks = 0
    for part in cpu.split(":"):
        ticks = ticks * 60 + float(part)
    return time.monotonic(), ticks, int(rss)
start, cpu, _ = read()
time.sleep(seconds)
end, final, resident = read()
print(f"{end-start:.2f}s elapsed, {final-cpu:.2f}s CPU, {(final-cpu)*100/(end-start):.2f}% of one core, {resident/1024:.1f} MiB final RSS")
PY
