#!/usr/bin/env python3
"""Exercise JetStream with synthetic messages using a localhost-only port forward."""
from pathlib import Path
import json
import re
import socket
import sys

phase, port, stream = sys.argv[1:]
assert phase in {"write", "verify", "cleanup", "reject", "leader", "failover"} and re.fullmatch(r"STAGING_[A-F0-9]+", stream)
subject = "staging.probe." + stream
payload = ("synthetic:" + stream).encode()

with socket.create_connection(("127.0.0.1", int(port)), timeout=8) as conn:
    wire = conn.makefile("rb")

    def send(line):
        conn.sendall(line)

    assert wire.readline().startswith(b"INFO ")
    opts = {"verbose": False, "pedantic": True, "lang": "python", "version": "staging"}
    if phase != "reject":
        opts["auth_token"] = (Path.home() / "Projects/Infrastructure/.local/staging-nats/token").read_text()
    send(b"CONNECT " + json.dumps(opts).encode() + b"\r\n")
    if phase == "reject":
        send(b"PING\r\n")
        assert b"Authorization Violation" in wire.readline()
        sys.exit(0)

    def request(target, body=b""):
        send(f"SUB _INBOX.{stream} 1\r\nUNSUB 1 1\r\nPUB {target} _INBOX.{stream} {len(body)}\r\n".encode() + body + b"\r\n")
        while True:
            line = wire.readline()
            if not line or line.startswith(b"-ERR"):
                raise RuntimeError(f"NATS protocol error: {line!r}")
            if line == b"PING\r\n":
                send(b"PONG\r\n")
            if line.startswith(b"MSG "):
                size = int(line.split()[-1])
                data = wire.read(size)
                assert wire.read(2) == b"\r\n"
                return data

    def api(action, config=None):
        resp = json.loads(request("$JS.API." + action, json.dumps(config or {}).encode()))
        assert not resp.get("error"), resp.get("error")
        return resp

    if phase == "write":
        api("STREAM.CREATE." + stream, {"name": stream, "subjects": [subject], "storage": "file",
                                       "num_replicas": 3, "max_msgs": 1, "max_age": 600_000_000_000})
        ack = json.loads(request(subject, payload))
        assert ack.get("stream") == stream and ack.get("seq") == 1, ack
    elif phase in {"leader", "failover"}:
        info = api("STREAM.INFO." + stream)
        peers = info["cluster"].get("replicas", [])
        assert info["config"]["num_replicas"] == 3 and len(peers) == 2
        if phase == "leader":
            assert all(peer["current"] for peer in peers), peers
        print(info["cluster"]["leader"])
    elif phase == "verify":
        info = api("STREAM.INFO." + stream)
        assert info["config"]["storage"] == "file" and info["state"]["messages"] == 1
        consumer = "STAGING_READER"
        api(f"CONSUMER.DURABLE.CREATE.{stream}.{consumer}", {
            "stream_name": stream, "config": {
                "durable_name": consumer, "ack_policy": "none", "deliver_policy": "all"}})
        assert request(f"$JS.API.CONSUMER.MSG.NEXT.{stream}.{consumer}", b"1") == payload
    else:
        assert api("STREAM.DELETE." + stream)["success"]
