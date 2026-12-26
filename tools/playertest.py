"""A small web server for tools/playertest.sh: serves a folder, and fails when it is told to.
/ctl/off hangs up on everybody and answers nobody, /ctl/on is as before. /slow/… sends three
seconds at once and then little more than is played, so that hardly any reserve builds up."""
import http.server, os, re, socketserver, sys, time

ROOT = sys.argv[1]
RATE = 192000  # bytes per second of a WAV file
up = True


class Handler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):
        pass

    def hang_up(self):
        self.close_connection = True
        self.connection.close()

    def do_GET(self):
        global up
        parts = self.path.split("?")[0].strip("/").split("/")
        if parts[0] == "ctl":
            up = parts[1] == "on"
            self.send_response(204)
            self.end_headers()
            return
        if not up:
            self.hang_up()
            return
        path = os.path.join(ROOT, parts[-1])
        if not os.path.isfile(path):
            self.send_response(404)
            self.send_header("Content-Length", "0")
            self.end_headers()
            return
        size = os.path.getsize(path)
        wish = re.match(r"bytes=(\d+)-", self.headers.get("Range", ""))
        start = min(int(wish.group(1)), size) if wish else 0
        self.send_response(206 if wish else 200)
        self.send_header("Content-Type", "audio/wav")
        self.send_header("Accept-Ranges", "bytes")
        if wish:
            self.send_header("Content-Range", "bytes %d-%d/%d" % (start, size - 1, size))
        self.send_header("Content-Length", str(size - start))
        self.end_headers()
        began, sent = time.time(), 0
        with open(path, "rb") as f:
            f.seek(start)
            while part := f.read(16384):
                while parts[0] == "slow" and up and sent > RATE * (3 + 1.15 * (time.time() - began)):
                    time.sleep(0.02)
                if not up:
                    self.hang_up()
                    return
                try:
                    self.wfile.write(part)
                except OSError:
                    return
                sent += len(part)


class Server(socketserver.ThreadingMixIn, http.server.HTTPServer):
    daemon_threads = True


server = Server(("127.0.0.1", 0), Handler)
print(server.server_port, flush=True)
server.serve_forever()
