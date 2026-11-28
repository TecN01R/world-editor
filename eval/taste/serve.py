"""Serves one blind-reading page to another device on the same network, and keeps the picks it sends back.

    python serve.py PAGE.html --picks PICKS.json

For a reader on a phone: the page (made with `taste.py --send-picks`) is served at one address with a
random token in it, printed when the server starts, and nothing else is: any other path is not found. The
page posts its picks back at each pick (which reply was picked each time, never the replies), and they
are kept ready for `picks.py`, one file a reading: PICKS-<mark>.json, the mark made from when the reading
was started. A reading begun again, or the page opened on a second device, is another reading with a file
of its own, and a reading's file is never replaced by a record with fewer picks, so nothing a reader does
on the page can lose picks already made. The page quotes the test set, so this listens only on the local
network's own address, speaks to nothing outside it, and is meant to run only while it is being read: stop
it afterwards. Plain HTTP: for a home network, not a shared one.
"""
import argparse
import hashlib
import json
import os
import secrets
import socket
import sys
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

MOST = 2_000_000   # bytes of picks accepted: a few hundred picks are a few tens of kilobytes


def local_address() -> str:
    """This computer's address on its local network. Nothing is sent: connecting a datagram socket only
    asks the system which of its addresses it would send from."""
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
        probe.connect(("10.255.255.255", 9))
        return probe.getsockname()[0]


def valid(picks: object) -> bool:
    """Whether a posted body is a page's record of picks: nothing else is written to disk."""
    return (isinstance(picks, dict) and isinstance(picks.get("set"), str) and isinstance(picks.get("picks"), list)
            and all(isinstance(pick, dict) for pick in picks["picks"]))


def kept_in(picks: Path, record: dict) -> Path:
    """The file a reading's picks are kept in: `picks` with the reading's mark before its suffix."""
    mark = hashlib.sha256(str(record.get("started")).encode()).hexdigest()[:8]
    return picks.with_name(f"{picks.stem}-{mark}{picks.suffix}")


def server(page: bytes, picks: Path, host: str, port: int, token: str) -> ThreadingHTTPServer:
    """A server, not yet serving, that gives `page` at /TOKEN/ and keeps what is posted to
    /TOKEN/picks in `picks`, if it is a record of picks; anything else is not found."""
    lock = threading.Lock()

    class Reading(BaseHTTPRequestHandler):
        server_version, sys_version = "reading", ""

        def answer(self, status: int, body: bytes = b"", kind: str = "text/plain; charset=utf-8") -> None:
            self.send_response(status)
            self.send_header("Content-Type", kind)
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Cache-Control", "no-store")
            self.send_header("Referrer-Policy", "no-referrer")
            self.end_headers()
            self.wfile.write(body)

        def do_GET(self) -> None:
            if self.path == f"/{token}/":
                self.answer(200, page, "text/html; charset=utf-8")
            else:
                self.answer(404, b"Not found\n")

        def do_POST(self) -> None:
            if self.path != f"/{token}/picks":
                return self.answer(404, b"Not found\n")
            try:
                length = int(self.headers.get("Content-Length", ""))
            except ValueError:
                return self.answer(411)
            if not 0 < length <= MOST:
                return self.answer(413)
            try:
                record = json.loads(self.rfile.read(length))
            except ValueError:
                return self.answer(400)
            if not valid(record):
                return self.answer(400)
            with lock:
                file = kept_in(picks, record)
                try:
                    have = len(json.loads(file.read_text(encoding="utf-8"))["picks"])
                except (OSError, ValueError, KeyError, TypeError):
                    have = 0
                # The reading's next pick replaces its file, whole or not at all; a record with fewer picks
                # (one taken back, or the page reloaded where the browser keeps nothing) leaves it as it is.
                if len(record["picks"]) >= have:
                    partial = file.with_name(file.name + ".part")
                    partial.write_text(json.dumps(record, indent=1), encoding="utf-8")
                    os.replace(partial, file)
            self.answer(204)

        def log_message(self, format: str, *args: object) -> None:   # the path holds the token: say only what happened
            print(f"{self.log_date_time_string()} {self.command} {'page' if self.command == 'GET' else 'picks'} "
                  f"{args[1] if len(args) > 1 else ''}", flush=True)

    return ThreadingHTTPServer((host, port), Reading)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("page", type=Path)
    parser.add_argument("--picks", type=Path, required=True, help="where the picks sent back are kept: each reading beside it, as PICKS-<mark>.json")
    parser.add_argument("--host", help="the address to listen on (default: this computer's on its local network)")
    parser.add_argument("--port", type=int, default=0, help="default: any free one")
    args = parser.parse_args()
    if "private" not in args.picks.resolve().parts or "private" not in args.page.resolve().parts:
        sys.exit("the page quotes the test set and the picks are the reader's: keep both inside a folder named private")
    args.picks.parent.mkdir(parents=True, exist_ok=True)
    token = secrets.token_urlsafe(16)
    reading = server(args.page.read_bytes(), args.picks, args.host or local_address(), args.port, token)
    host, port = reading.server_address[:2]
    print(f"Open on the phone, on the same network:  http://{host}:{port}/{token}/", flush=True)
    print(f"Picks are kept beside {args.picks} as they are made, one file a reading ({args.picks.stem}-<mark>{args.picks.suffix}). "
          "Stop this (Ctrl-C) when the reading is done.", flush=True)
    try:
        reading.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
