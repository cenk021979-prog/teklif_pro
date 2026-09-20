import argparse
import http.server
import mimetypes
import os
import socketserver
import sys

class SpaHandler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *args, directory=None, **kwargs):
        if directory is None:
            directory = os.path.abspath("build/web")
        super().__init__(*args, directory=directory, **kwargs)

    def end_headers(self):
        # Prevent caching issues during preview
        if self.path == "/" or self.path.endswith(".html") or self.path.endswith(".js"):
            self.send_header("Cache-Control", "no-cache, no-store, must-revalidate")
            self.send_header("Pragma", "no-cache")
            self.send_header("Expires", "0")
        self.send_header("Access-Control-Allow-Origin", "*")
        super().end_headers()

    def do_GET(self):
        # Map requested path to local filesystem
        path = self.translate_path(self.path)
        if not os.path.exists(path):
            # SPA fallback: if not a static file with an extension, serve index.html
            ext = os.path.splitext(self.path)[1]
            if not ext or ext in [".html"]:
                self.path = "/index.html"
        return super().do_GET()

    def guess_type(self, path):
        ctype = super().guess_type(path)
        if path.endswith(".js"):
            return "application/javascript"
        if path.endswith(".wasm"):
            return "application/wasm"
        if path.endswith(".json"):
            return "application/json"
        return ctype

    def log_message(self, format, *args):
        # Concise logging
        sys.stdout.write(f"[WEB {self.address_string()}] {args[0]} {args[1]}\n")
        sys.stdout.flush()

def run(port=5055, directory="build/web"):
    mimetypes.add_type("application/javascript", ".js")
    mimetypes.add_type("application/wasm", ".wasm")
    mimetypes.add_type("application/json", ".json")

    web_dir = os.path.abspath(directory)
    if not os.path.isdir(web_dir):
        print(f"Error: Directory not found: {web_dir}")
        sys.exit(1)

    index_path = os.path.join(web_dir, "index.html")
    if not os.path.isfile(index_path):
        print(f"Error: index.html not found in {web_dir}")
        sys.exit(1)

    handler = lambda *args, **kwargs: SpaHandler(*args, directory=web_dir, **kwargs)
    
    class ReusableTCPServer(socketserver.TCPServer):
        allow_reuse_address = True

    with ReusableTCPServer(("127.0.0.1", port), handler) as httpd:
        print(f"[PREVIEW SERVER] Serving {web_dir} at http://127.0.0.1:{port}/")
        sys.stdout.flush()
        try:
            httpd.serve_forever()
        except KeyboardInterrupt:
            print("\nShutting down preview server...")

if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--port", type=int, default=5055)
    parser.add_argument("--dir", type=str, default="build/web")
    args = parser.parse_args()
    run(port=args.port, directory=args.dir)
