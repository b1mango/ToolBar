#!/usr/bin/env python3
"""Verify aggregate cap and rate changes on the same concurrent streams, locally."""

import concurrent.futures
import http.server
import socket
import subprocess
import sys
import threading
import time

long_run = "--long" in sys.argv
size = 60_000_000 if long_run else 16_000_000


class Source(http.server.BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def do_GET(self):
        self.send_response(200)
        self.send_header("Content-Length", str(size))
        self.end_headers()
        for _ in range(size // 100000):
            self.wfile.write(b"a" * 100000)


server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Source)
threading.Thread(target=server.serve_forever, daemon=True).start()
with socket.socket() as s:
    s.bind(("127.0.0.1", 0))
    port = s.getsockname()[1]
p = subprocess.Popen(
    [
        sys.argv[1] if len(sys.argv) > 1 and sys.argv[1] != "--long" else ".build/debug/ToolBarChecks",
        "relay",
        str(port),
        str(server.server_port),
    ],
    stdin=subprocess.PIPE,
    stdout=subprocess.PIPE,
    text=True,
)


def request(value="s"):
    p.stdin.write(str(value) + "\n")
    p.stdin.flush()
    r = p.stdout.readline().strip()
    print(r, flush=True)
    return r


def fetch(i):
    return subprocess.check_output(
        [
            "/usr/bin/curl",
            "-q",
            "--max-time",
            "110",
            "-fsS",
            "--noproxy",
            "",
            "-x",
            f"http://127.0.0.1:{port}",
            "-o",
            "/dev/null",
            "-w",
            "%{size_download}",
            f"http://file{i}.test/get",
        ]
    )


try:
    for _ in range(20):
        time.sleep(0.1)
        if request(2).startswith("true"):
            break
    else:
        raise RuntimeError("listener did not start")
    with concurrent.futures.ThreadPoolExecutor(3) as pool:
        futures = [pool.submit(fetch, i) for i in range(3)]
        time.sleep(1)
        for rate, delay in [(2, 60 if long_run else 5), (1, 4), (0.5, 3)]:
            start = int(request(rate).split()[1])
            t = time.monotonic()
            time.sleep(delay)
            measured = (int(request().split()[1]) - start) / 1e6 / (time.monotonic() - t)
            print(f"{rate} MB/s target -> {measured:.3f} MB/s", flush=True)
            assert abs(measured - rate) < rate * 0.10
        request(0)
        assert [f.result() for f in futures] == [str(size).encode()] * 3
        print("3/3 completed via original sockets")
finally:
    p.stdin.close()
    p.wait(timeout=3)
    server.shutdown()
