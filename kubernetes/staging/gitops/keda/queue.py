"""Synthetic JetStream queue for the staging KEDA test."""
import itertools
import json
import os
import socket
import sys
import time

phase, host, port = sys.argv[1:]
stream, consumer, subject = "KEDA_STAGING", "KEDA_WORKER", "staging.keda.probe"
counter = itertools.count(1)


class Nats:
    def __init__(self):
        self.conn = socket.create_connection((host, int(port)), timeout=8)
        self.wire = self.conn.makefile("rb")
        assert self.wire.readline().startswith(b"INFO ")
        self.send(b"CONNECT " + json.dumps({"verbose": False, "auth_token": os.environ["NATS_TOKEN"]}).encode() + b"\r\n")

    def send(self, data):
        self.conn.sendall(data)

    def request(self, target, payload=b""):
        idx = next(counter)
        inbox = f"_INBOX.keda.{os.getpid()}.{idx}"
        self.send(f"SUB {inbox} {idx}\r\nUNSUB {idx} 1\r\nPUB {target} {inbox} {len(payload)}\r\n".encode() + payload + b"\r\n")
        while True:
            line = self.wire.readline()
            if not line or line.startswith(b"-ERR"):
                raise RuntimeError(f"NATS request failed: {line!r}")
            if line == b"PING\r\n":
                self.send(b"PONG\r\n")
            if line.startswith(b"MSG "):
                fields = line.split()
                body = self.wire.read(int(fields[-1]))
                assert self.wire.read(2) == b"\r\n"
                return body, fields[3].decode() if len(fields) == 5 else None

    def api(self, action, data=None):
        reply, _ = self.request("$JS.API." + action, json.dumps(data or {}).encode())
        obj = json.loads(reply)
        assert not obj.get("error"), obj.get("error")
        return obj


if phase == "worker":
    while True:
        n = None
        try:
            n = Nats()
            while True:
                body, ack = n.request(f"$JS.API.CONSUMER.MSG.NEXT.{stream}.{consumer}", b"1")
                assert body.startswith(b"keda-fixture-") and ack and ack.startswith("$JS.ACK.")
                result, _ = n.request(ack, b"+ACK")
                assert not result
                print(body.decode(), flush=True)
                time.sleep(0.4)
        except (OSError, RuntimeError):
            time.sleep(1)
        finally:
            if n is not None:
                n.wire.close()
                n.conn.close()
else:
    n = Nats()
    if phase == "setup":
        n.api(f"STREAM.CREATE.{stream}", {"name": stream, "subjects": [subject], "storage": "memory", "num_replicas": 1, "max_msgs": 64})
        n.api(f"CONSUMER.DURABLE.CREATE.{stream}.{consumer}", {"stream_name": stream, "config": {"durable_name": consumer, "ack_policy": "explicit", "deliver_policy": "all"}})
    elif phase == "publish":
        for i in range(1, 31):
            body, _ = n.request(subject, f"keda-fixture-{i:02d}".encode())
            ack = json.loads(body)
            assert ack.get("stream") == stream and ack.get("seq") == i, ack
    elif phase == "status":
        state = n.api(f"CONSUMER.INFO.{stream}.{consumer}")
        print(json.dumps({k: state[k] for k in ("num_pending", "num_ack_pending", "ack_floor")}))
    else:
        raise ValueError(phase)
