#!/usr/bin/env python3
"""Mac-side fixture for hardware tests on the iPad.

Flashes a Calliope connected to this Mac with pyocd and reads its serial
output, so a test can check which program actually runs.

    python3 tools/hardware-fixture/server.py --bind "$(ipconfig getifaddr en1)"

Endpoints:
    GET  /health
    POST /flash?hex=HardwareBuildA             flashes "<hex dir>/HardwareBuildA.hex", clears the serial buffer
    POST /pairing-mode                         restarts the Calliope in pairing mode (triple reset)
    GET  /serial/wait?pattern=BUILD=A&timeout=30   200 once a line contains pattern, 408 on timeout

Needs pyocd on the PATH and intelhex (installed with pyocd); everything else is the standard library.
"""

import argparse
import glob
import os
import re
import subprocess
import sys
import tempfile
import termios
import threading
import time
import tty
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

from intelhex import IntelHex

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
DEFAULT_HEX_DIR = os.path.join(REPO_ROOT, "Calliope AppTests", "Hardware", "Hex")
HEX_NAME = re.compile(r"^[A-Za-z0-9_-]+$")
# The nRF52833 MBR takes the first flash page (FICR.CODEPAGESIZE = 0x1000).
MBR_PAGE_END = 0x1000


class SerialLog:
    """Collects lines from the Calliope's serial port, reopening it when DAPLink drops it."""

    def __init__(self, device, baud=termios.B115200):
        self.device = device
        self.baud = baud
        self.lines = []
        self.changed = threading.Condition()

    def start(self):
        threading.Thread(target=self._run, daemon=True).start()

    def clear(self):
        with self.changed:
            self.lines.clear()

    def wait_for(self, pattern, timeout):
        deadline = time.monotonic() + timeout
        with self.changed:
            while True:
                for line in self.lines:
                    if pattern in line:
                        return line
                remaining = deadline - time.monotonic()
                if remaining <= 0:
                    return None
                self.changed.wait(remaining)

    def _run(self):
        while True:
            try:
                fd = os.open(self.device, os.O_RDONLY | os.O_NOCTTY)
            except OSError:
                time.sleep(0.5)
                continue
            try:
                self._configure(fd)
                self._read_lines(fd)
            except OSError as error:
                log(f"serial: {error}, reopening")
            finally:
                os.close(fd)
            time.sleep(0.5)

    def _configure(self, fd):
        tty.setraw(fd)
        attrs = termios.tcgetattr(fd)
        attrs[2] |= termios.CLOCAL | termios.CREAD
        attrs[4] = attrs[5] = self.baud
        termios.tcsetattr(fd, termios.TCSANOW, attrs)

    def _read_lines(self, fd):
        pending = b""
        while True:
            chunk = os.read(fd, 1024)
            if not chunk:
                raise OSError("serial port closed")
            pending += chunk
            *complete, pending = pending.split(b"\n")
            for raw in complete:
                line = raw.decode("utf-8", errors="replace").strip()
                log(f"serial: {line}")
                with self.changed:
                    self.lines.append(line)
                    self.changed.notify_all()


class PyOCDFlasher:
    """Flashes through the Calliope's debug interface.

    Copying onto the MINI drive fails now and then: macOS writes Spotlight and
    fseventsd files to it right after each remount, and DAPLink times out.
    """

    def __init__(self, target, probe=None):
        self.target = target
        self.probe = probe
        self.lock = threading.Lock()

    def flash(self, hex_path):
        with self.lock, tempfile.TemporaryDirectory() as directory:
            app_hex = os.path.join(directory, "app.hex")
            without_mbr(hex_path).write_hex_file(app_hex)
            self._run("flash", app_hex)

    def enter_pairing_mode(self):
        """Resets three times in a row, which the Calliope treats like A+B+reset."""
        with self.lock:
            self._run("cmd", "-c", "reset", "-c", "reset", "-c", "reset")

    def _run(self, subcommand, *args):
        command = ["pyocd", subcommand, "--target", self.target, *args]
        if self.probe:
            command += ["--uid", self.probe]
        try:
            subprocess.run(command, check=True, capture_output=True, text=True, timeout=120)
        except subprocess.CalledProcessError as error:
            raise RuntimeError(f"pyocd failed: {error.stderr.strip()}")


def without_mbr(hex_path):
    """The hex without the MBR page, which the chip refuses to erase once it is flashed.

    The MBR is the same in every MakeCode hex, so the one on the Calliope stays valid.
    """
    return IntelHex(hex_path)[MBR_PAGE_END:]


def make_handler(serial, flasher, hex_dir):
    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            url = urlparse(self.path)
            query = parse_qs(url.query)
            if url.path == "/health":
                self._reply(200, "ok")
            elif url.path == "/serial/wait":
                pattern = query.get("pattern", [""])[0]
                timeout = float(query.get("timeout", ["30"])[0])
                if not pattern:
                    self._reply(400, "pattern missing")
                    return
                line = serial.wait_for(pattern, timeout)
                if line is None:
                    self._reply(408, f"'{pattern}' not seen within {timeout:g}s")
                else:
                    self._reply(200, line)
            else:
                self._reply(404, "not found")

        def do_POST(self):
            url = urlparse(self.path)
            if url.path == "/flash":
                self._flash(parse_qs(url.query).get("hex", [""])[0])
            elif url.path == "/pairing-mode":
                try:
                    flasher.enter_pairing_mode()
                except Exception as error:
                    self._reply(500, str(error))
                    return
                self._reply(200, "pairing mode")
            else:
                self._reply(404, "not found")

        def _flash(self, name):
            if not HEX_NAME.match(name):
                self._reply(400, "hex must be a plain name like HardwareBuildA")
                return
            hex_path = os.path.join(hex_dir, f"{name}.hex")
            if not os.path.isfile(hex_path):
                self._reply(404, f"no {name}.hex in {hex_dir}")
                return
            serial.clear()
            try:
                flasher.flash(hex_path)
            except Exception as error:
                self._reply(500, str(error))
                return
            self._reply(200, f"flashed {name}")

        def _reply(self, status, text):
            body = (text + "\n").encode()
            self.send_response(status)
            self.send_header("Content-Type", "text/plain; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def log_message(self, format, *args):
            log(f"http: {self.address_string()} {format % args}")

    return Handler


def log(message):
    print(f"{time.strftime('%H:%M:%S')} {message}", flush=True)


def find_serial_device():
    devices = glob.glob("/dev/cu.usbmodem*")
    if len(devices) != 1:
        sys.exit(f"expected exactly one /dev/cu.usbmodem* device, found {devices}; pass --serial")
    return devices[0]


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--bind", required=True, help="address to listen on, e.g. the Wi-Fi address")
    parser.add_argument("--port", type=int, default=8765)
    parser.add_argument("--serial", help="serial device, found automatically if only one is connected")
    parser.add_argument("--target", default="nrf52833", help="pyocd target, nrf52833 for the Calliope mini 3")
    parser.add_argument("--probe", help="unique ID from 'pyocd list', needed when several boards are connected")
    parser.add_argument("--hex-dir", default=DEFAULT_HEX_DIR)
    args = parser.parse_args()

    serial = SerialLog(args.serial or find_serial_device())
    serial.start()
    flasher = PyOCDFlasher(args.target, args.probe)

    server = ThreadingHTTPServer((args.bind, args.port), make_handler(serial, flasher, args.hex_dir))
    log(f"listening on http://{args.bind}:{args.port}, serial {serial.device}, target {args.target}")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
