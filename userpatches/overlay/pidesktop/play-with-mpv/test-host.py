#!/usr/bin/python3 -I
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 defcom5-rockchip (Plaid Pi). See LICENSE in the recipe repository.
"""Tests play-with-mpv-host the way a browser runs it: one message on stdin, the reply on stdout.

A stand-in "mpv" first on PATH records how it was started (working folder, own session, where its
input and output go, arguments); nothing is played. The host itself is started in a scratch folder,
so a "/" in the record is the host's doing. A last run with no mpv on PATH checks that the reply
then says mpv did not start.
Usage: python3 -I test-host.py [path to play-with-mpv-host]   (default: the one next to this file)
"""
import json
import os
import struct
import subprocess
import sys
import tempfile
import time

HOST = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else
                       os.path.join(os.path.dirname(os.path.abspath(__file__)), "play-with-mpv-host"))
FAKE_MPV = "#!/usr/bin/python3 -I\nimport json, os, sys\n" \
           "how = [os.getcwd(), os.getsid(0) == os.getpid(), [os.readlink('/proc/self/fd/%d' % i) for i in range(3)]]\n" \
           "open(os.path.join(os.environ['HOME'], 'calls'), 'a').write(json.dumps(how + sys.argv[1:]) + '\\n')\n"
MAX = 64 * 1024


def msg(obj):
    b = json.dumps(obj).encode()
    return struct.pack("=I", len(b)) + b


def sized(n):
    """A message of exactly n bytes with an address the host accepts, and that address."""
    url = "https://a.example/" + "a" * (n - len(json.dumps({"url": "https://a.example/"})))
    assert len(msg({"url": url})) == 4 + n
    return msg({"url": url}), url


YT = "https://www.youtube.com/watch?v=aqz-KE-bpKQ"
LIST = YT + "&list=PL0123456789&index=2"
CASES = [  # (name, bytes sent, URL mpv must get, or None = refused and nothing started)
    ("https",                msg({"url": YT}), YT),
    ("plain http",           msg({"url": "http://example.com/a.mp4"}), "http://example.com/a.mp4"),
    ("playlist address",     msg({"url": LIST}), LIST),
    ("space and non-ASCII",  msg({"url": "https://a.example/vid\u00e9o a.mp4"}), "https://a.example/vid\u00e9o a.mp4"),
    ("largest message",      *sized(MAX)),
    ("one byte too big",     sized(MAX + 1)[0], None),
    ("too big",              struct.pack("=I", 70000) + b"x" * 70000, None),
    ("second message",       msg({"url": YT}) + msg({"url": "http://example.com/a.mp4"}), YT),
    ("file url",             msg({"url": "file:///etc/passwd"}), None),
    ("javascript url",       msg({"url": "javascript:alert(1)"}), None),
    ("option-looking text",  msg({"url": "--script=/x.lua"}), None),
    ("ytdl scheme",          msg({"url": "ytdl://ytsearch:foo"}), None),
    ("http without host",    msg({"url": "http:///nohost"}), None),
    ("scheme only",          msg({"url": "https://"}), None),
    ("port without host",    msg({"url": "http://:80/"}), None),
    ("user without host",    msg({"url": "http://user@/"}), None),
    ("bad ipv6",             msg({"url": "http://[::1/"}), None),
    ("leading space",        msg({"url": " https://a.example/a.mp4"}), None),
    ("upper-case scheme",    msg({"url": "HTTPS://a.example/a.mp4"}), None),
    ("newline inside",       msg({"url": "https://a.example/\n--script=x"}), None),
    ("NUL inside",           msg({"url": "https://a.example/\x00a"}), None),
    ("zero-width space",     msg({"url": "https://a.example/\u200ba"}), None),
    ("no-break space",       msg({"url": "https://a.example/\u00a0a"}), None),
    ("url not a string",     msg({"url": ["https://a.example/"]}), None),
    ("no url key",           msg({"link": "https://a.example/"}), None),
    ("not JSON",             struct.pack("=I", 5) + b"hello", None),
    ("JSON list",            msg(["https://a.example/"]), None),
    ("deeply nested JSON",   struct.pack("=I", 20001) + b"[" * 10000 + b"1" + b"]" * 10000, None),
    ("empty message",        struct.pack("=I", 0), None),
    ("cut-off message",      msg({"url": YT})[:-5], None),
    ("cut-off header",       b"\x10\x00", None),
    ("empty input",          b"", None),
]
FLAGS = ["--player-operation-mode=pseudo-gui", "--tls-verify=yes",
         "--demuxer-lavf-o-add=protocol_whitelist=[http,https,tls,tcp,crypto,data,httpproxy]",
         "--ytdl-raw-options-append=yes-playlist=", "--"]

with tempfile.TemporaryDirectory() as home:
    os.mkdir(os.path.join(home, "bin"))
    with open(os.path.join(home, "bin", "mpv"), "w") as f:
        f.write(FAKE_MPV)
    os.chmod(os.path.join(home, "bin", "mpv"), 0o755)
    calls = os.path.join(home, "calls")
    env = {"PATH": os.path.join(home, "bin") + ":/usr/bin:/bin", "HOME": home}

    def recorded():
        try:
            with open(calls) as f:
                return [json.loads(line) for line in f]
        except FileNotFoundError:
            return []

    def reply_of(out):
        """The host's reply, or None unless stdout is exactly one length-prefixed JSON message."""
        if len(out) < 4 or len(out) != 4 + struct.unpack("=I", out[:4])[0]:
            return None
        return json.loads(out[4:])

    bad = 0
    for name, raw, url in CASES:
        before = len(recorded())
        p = subprocess.run([HOST, "chrome-extension://test/"], input=raw, capture_output=True, env=env, cwd=home, timeout=10)
        deadline = time.monotonic() + (5 if url else 0.5)   # mpv starts detached: wait for its record, or long enough to see none
        while time.monotonic() < deadline and not (url and len(recorded()) > before):
            time.sleep(0.05)
        new = recorded()[before:]
        want = [["/", True, ["/dev/null"] * 3] + FLAGS + [url]] if url else []
        good = p.returncode == 0 and reply_of(p.stdout) == {"ok": url is not None} and new == want
        bad += not good
        shown = [c[:3] + ["..."] + [c[-1][:60]] for c in new]
        print(f"{'PASS' if good else 'FAIL'}  {name:20s} reply={reply_of(p.stdout)} mpv={shown}")
    p = subprocess.run([HOST, "chrome-extension://test/"], input=CASES[0][1], capture_output=True,
                       env={"PATH": "/nonexistent", "HOME": home}, cwd=home, timeout=10)
    good = p.returncode == 0 and reply_of(p.stdout) == {"ok": False}
    bad += not good
    print(f"{'PASS' if good else 'FAIL'}  {'no mpv on PATH':20s} reply={reply_of(p.stdout)}")
    print(f"{len(CASES) + 1 - bad} of {len(CASES) + 1} passed")
    sys.exit(1 if bad else 0)
