#!/usr/bin/env python3
"""Test launch/stop/relaunch without activating windows or editing user preferences."""

import socket
import statistics
import subprocess
import sys
import time
from pathlib import Path

app = Path("dist/ToolBar.app/Contents/MacOS/ToolBar").resolve()


def listening():
    try:
        with socket.create_connection(("127.0.0.1", 17897), 0.25):
            return True
    except OSError:
        return False


def wait_for(state):
    for _ in range(50):
        if listening() == state:
            return
        time.sleep(0.1)
    raise RuntimeError("listener timed out")


assert not listening(), "stop the running app before testing"
for loop in range(2):
    p = subprocess.Popen([app, "--background"])
    print("launched", p.pid, flush=True)
    try:
        wait_for(True)
        time.sleep(0.35)
        if loop == 0:
            twin = subprocess.run([app, "--background"], check=True, timeout=5)
            assert p.poll() is None and twin.returncode == 0
            print("duplicate exited; first instance still active", flush=True)
            mem = []
            cpu = []
            for i in range(int(sys.argv[1]) if len(sys.argv) > 1 else 15):
                time.sleep(1)
                fields = subprocess.check_output(
                    ["/bin/ps", "-p", str(p.pid), "-o", "%cpu=,rss="], text=True
                ).split()
                cpu.append(float(fields[0]))
                mem.append(int(fields[1]) / 1024)
            print(
                "Idle CPU mean %",
                round(statistics.mean(cpu[3:]), 3),
                "RSS mean MiB",
                round(statistics.mean(mem[3:]), 2),
                flush=True,
            )
            subprocess.run(
                [
                    "/usr/bin/curl",
                    "-q",
                    "-fsS",
                    "--noproxy",
                    "",
                    "-x",
                    "http://127.0.0.1:17897",
                    "-m",
                    "10",
                    "-o",
                    "/dev/null",
                    "-w",
                    "HTTPS %{http_code} size=%{size_download}\n",
                    "https://speed.cloudflare.com/__down?bytes=65536",
                ],
                check=True,
            )
    finally:
        if p.poll() is None:
            if loop == 0:
                p.kill()
            else:
                p.terminate()
            p.wait(timeout=5)
        wait_for(False)
print("release and relaunch passed")
