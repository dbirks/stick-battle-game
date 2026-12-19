"""Serve a Godot web export on loopback, either as a CLI or a context manager."""

from __future__ import annotations

import argparse
import random
import threading
from contextlib import contextmanager
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Iterator


class _Handler(SimpleHTTPRequestHandler):
    extensions_map = {
        **SimpleHTTPRequestHandler.extensions_map,
        ".wasm": "application/wasm",
        ".pck": "application/octet-stream",
    }

    def __init__(self, *args: object, directory: str, **kwargs: object) -> None:
        super().__init__(*args, directory=directory, **kwargs)  # type: ignore[arg-type]

    def log_message(self, format: str, *args: object) -> None:
        """Keep test output concise; request failures still appear in pytest logs."""


def _server(directory: Path, port: int | None) -> ThreadingHTTPServer:
    if port is not None:
        if not 9000 <= port <= 9999:
            raise ValueError("port must be in 9000-9999")
        return ThreadingHTTPServer(("127.0.0.1", port), lambda *a, **kw: _Handler(*a, directory=str(directory), **kw))
    for _ in range(100):
        candidate = random.randint(9000, 9999)
        try:
            return ThreadingHTTPServer(("127.0.0.1", candidate), lambda *a, **kw: _Handler(*a, directory=str(directory), **kw))
        except OSError:
            continue
    raise OSError("no free port in 9000-9999")


@contextmanager
def serve_dir(path: str | Path, port: int | None = None) -> Iterator[str]:
    """Serve *path* in a daemon thread and yield its loopback URL."""
    directory = Path(path).resolve()
    if not directory.is_dir():
        raise NotADirectoryError(directory)
    httpd = _server(directory, port)
    thread = threading.Thread(target=httpd.serve_forever, name="web-export-server", daemon=True)
    thread.start()
    url = f"http://127.0.0.1:{httpd.server_address[1]}/"
    print(f"SERVING {url}", flush=True)
    try:
        yield url
    finally:
        httpd.shutdown()
        httpd.server_close()
        thread.join(timeout=5)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, metavar="DIR")
    parser.add_argument("--port", type=int)
    args = parser.parse_args()
    with serve_dir(args.directory, args.port):
        threading.Event().wait()


if __name__ == "__main__":
    main()
