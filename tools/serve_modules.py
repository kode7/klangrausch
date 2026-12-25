#!/usr/bin/env python3
"""Hands out modules to the app on the same computer: serve_modules.py [folder] [port].

Reachable from this computer only, and only for the catalog, packages and their pictures.
"""
import functools
import http.server
import pathlib
import re
import sys

FILES = re.compile(r"/(catalog\.json|[a-z][a-z0-9-]*-\d+\.\d+\.\d+\.(pck|png))")


class Shelf(http.server.SimpleHTTPRequestHandler):
    def send_head(self):
        if not FILES.fullmatch(self.path):
            self.send_error(404)
            return None
        return super().send_head()

    def end_headers(self):
        self.send_header("Cache-Control", "no-cache")
        super().end_headers()

    def log_message(self, *_):
        pass


if __name__ == "__main__":
    folder = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else pathlib.Path(__file__).parent.parent / "build/modules").resolve()
    port = int(sys.argv[2]) if len(sys.argv) > 2 else 8750
    with http.server.ThreadingHTTPServer(("127.0.0.1", port), functools.partial(Shelf, directory=str(folder))) as server:
        server.serve_forever()
