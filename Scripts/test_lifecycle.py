#!/usr/bin/env python3
"""Verify background launch, duplicate suppression, exit and restart with the installed service."""

import statistics
import subprocess
import sys
import time
from pathlib import Path

app = Path("dist/ToolBar.app/Contents/MacOS/ToolBar").resolve()


def check_service():
    state = subprocess.check_output([app, "--service-status"], timeout=5, text=True).strip()
    assert state == "ready 0 0", state


def instances():
    return subprocess.run(["/usr/bin/pgrep", "-x", "ToolBar"], capture_output=True, text=True).stdout.split()


assert not instances(), "stop ToolBar before running this check"
check_service()
for loop in range(2):
    p = subprocess.Popen([app, "--background"])
    try:
        time.sleep(1)
        assert instances() == [str(p.pid)]
        assert subprocess.run(["/usr/sbin/lsof", "-nP", "-a", "-p", str(p.pid), "-iTCP", "-sTCP:LISTEN"], capture_output=True).returncode == 1
        if not loop:
            subprocess.run([app, "--background"], check=True, timeout=5)
            assert instances() == [str(p.pid)]
            print("duplicate exited, no listener", flush=True)
            cpu, mem = [], []
            for _ in range(max(5, int(sys.argv[1]) if len(sys.argv) > 1 else 15)):
                time.sleep(1)
                fields = subprocess.check_output(["/bin/ps", "-p", str(p.pid), "-o", "%cpu=,rss="], text=True).split()
                cpu.append(float(fields[0]))
                mem.append(int(fields[1]) / 1024)
            print("Idle CPU mean %", round(statistics.mean(cpu[3:]), 3), "RSS mean MiB", round(statistics.mean(mem[3:]), 2), flush=True)
        check_service()
    finally:
        if p.poll() is None:
            if not loop:
                p.kill()
            else:
                subprocess.run(["/usr/bin/osascript", "-e", 'tell application id "cc.b1mango.toolbar" to quit'], check=True, timeout=5)
            p.wait(timeout=6)
        assert not instances()
        check_service()
print("release and relaunch passed")
