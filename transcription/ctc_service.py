"""Loopback-only CTC companion for an Android tablet connected via adb reverse."""
import argparse
import base64
from http.server import BaseHTTPRequestHandler, HTTPServer
import json
from pathlib import Path

import numpy as np
import onnxruntime as ort

from ctc_align import align


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("model", type=Path)
    parser.add_argument("vocab", type=Path)
    args = parser.parse_args()
    opts = ort.SessionOptions()
    opts.intra_op_num_threads = 4
    model = ort.InferenceSession(str(args.model), sess_options=opts, providers=["CPUExecutionProvider"])
    vocab = json.loads(args.vocab.read_text(encoding="utf-8"))

    class Handler(BaseHTTPRequestHandler):
        def do_POST(self):
            if self.path != "/ctc" or self.headers.get("Content-Type") != "application/json":
                self.send_error(404)
                return
            try:
                size = int(self.headers.get("Content-Length", "0"))
                if not 0 < size <= 1_200_000:
                    raise ValueError("Invalid request size")
                payload = json.loads(self.rfile.read(size))
                ref = payload["reference"]
                origin = float(payload["origin"])
                pcm = base64.b64decode(payload["pcm"], validate=True)
                if not isinstance(ref, str) or not 1 <= len(ref) <= 2000 or not np.isfinite(origin) or origin < 0:
                    raise ValueError("Invalid reference or origin")
                if not 800 <= len(pcm) <= 800000 or len(pcm) % 2:
                    raise ValueError("Invalid PCM window")
                waveform = np.frombuffer(pcm, dtype="<i2").astype(np.float32)
                result = align(model, vocab, waveform, ref, origin)
                data = json.dumps(result, ensure_ascii=False).encode("utf-8")
            except (ValueError, KeyError, TypeError):
                self.send_error(422, "Could not confidently align the reference")
                return
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)

    HTTPServer(("127.0.0.1", 8765), Handler).serve_forever()


if __name__ == "__main__":
    main()
