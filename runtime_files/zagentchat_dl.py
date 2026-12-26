#!/usr/bin/env python3
"""Z-AgentChat model downloader runtime helper.

Downloads one file with progress on stdout so the Pascal desktop client can
show a native progress bar. Output protocol (ASCII only, line based):

    PROGRESS <received_bytes> <total_bytes>
    DONE <absolute_path>
    ERROR <message>

Usage:
    python -X utf8 zagentchat_dl.py --out <file> --expected <bytes> \
        --url <primary> --url <fallback>

The script only uses the Python standard library and exits with code 0 on
success and 1 on failure.
"""

import argparse
import os
import sys
import time
import urllib.error
import urllib.request


def emit(line: str) -> None:
    sys.stdout.write(line + "\n")
    sys.stdout.flush()


def download(url: str, out_path: str, expected: int, timeout: float) -> None:
    part_path = out_path + ".part"
    req = urllib.request.Request(
        url,
        headers={
            "User-Agent": "Z-AgentChat/2.0 (Windows; model downloader)",
            "Accept": "*/*",
        },
    )
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        header_size = resp.headers.get("Content-Length")
        header_total = 0
        try:
            header_total = int(header_size) if header_size else 0
        except (TypeError, ValueError):
            header_total = 0
        total = header_total if header_total > 0 else expected
        received = 0
        last_emit = 0.0
        with open(part_path, "wb") as fp:
            while True:
                chunk = resp.read(262144)
                if not chunk:
                    break
                fp.write(chunk)
                received += len(chunk)
                now = time.monotonic()
                if now - last_emit >= 0.25:
                    last_emit = now
                    emit("PROGRESS %d %d" % (received, total))
        if header_total > 0 and received < header_total:
            raise IOError(
                "incomplete download: %d of %d bytes" % (received, header_total)
            )
    os.replace(part_path, out_path)
    emit("PROGRESS %d %d" % (received, total if total > 0 else received))


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", required=True)
    parser.add_argument("--expected", type=int, default=0)
    parser.add_argument("--url", action="append", default=[])
    parser.add_argument("--timeout", type=float, default=120.0)
    args = parser.parse_args()

    if not args.url:
        emit("ERROR no download url")
        return 1
    out_path = os.path.abspath(args.out)
    parent = os.path.dirname(out_path)
    if parent:
        os.makedirs(parent, exist_ok=True)

    last_error = "unknown error"
    for url in args.url:
        try:
            emit("START %s" % url)
            download(url, out_path, args.expected, args.timeout)
            emit("DONE %s" % out_path)
            return 0
        except Exception as exc:  # noqa: BLE001 - report every failure mode
            last_error = "%s: %s" % (type(exc).__name__, exc)
            part = out_path + ".part"
            try:
                if os.path.exists(part):
                    os.remove(part)
            except OSError:
                pass
            continue
    emit("ERROR %s" % last_error)
    return 1


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(130)