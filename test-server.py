#!/usr/bin/env python3
"""Tiny line-based test server for the ssh-terminal plugin.

Connect with the Raw protocol (proto=3) or plain `nc`:
    ssh open localdemo          (saved session, port 2323)
    nc localhost 2323

Commands are one per line; `help` lists them.
"""
__version__ = "1.0"

import random
import socket
import socketserver
import subprocess
import time

MOTD = "May your connections be swift and your packets unfragmented."

HELP = """Commands:
  help            show this list
  echo TEXT       echo TEXT back
  time            current time
  date            current date
  uptime          system uptime
  uname           system info
  whoami          your username
  motd            message of the day
  rand            random number 1-100
  about           what this server is
  quit / exit     disconnect"""


def run_cmd(cmd):
    c = cmd.strip()
    low = c.lower()
    if not low:
        return None
    if low in ("help", "?"):
        return HELP
    if low.startswith("echo"):
        return c[4:].strip() or ""
    if low == "time":
        return time.strftime("%H:%M:%S")
    if low == "date":
        return time.strftime("%A, %B %d %Y")
    if low == "uptime":
        return subprocess.getoutput("uptime").strip()
    if low == "uname":
        return subprocess.getoutput("uname -a").strip()
    if low == "whoami":
        return subprocess.getoutput("whoami").strip()
    if low == "motd":
        return MOTD
    if low == "rand":
        return str(random.randint(1, 100))
    if low == "about":
        return "ssh-terminal test server — a Raw/TCP echo of basic commands."
    if low in ("quit", "exit", "bye"):
        return "QUIT"
    return f"unknown command: {c}  (try `help`)"


class Handler(socketserver.StreamRequestHandler):
    def handle(self):
        self.wfile.write(
            b"\r\nWelcome to the ssh-terminal test server!\r\n"
            b"Type 'help' for commands.\r\n\r\ntest> ")
        while True:
            line = self.rfile.readline()
            if not line:
                return
            try:
                cmd = line.decode("utf-8", "replace").strip()
            except Exception:
                return
            resp = run_cmd(cmd)
            if resp == "QUIT":
                self.wfile.write(b"bye!\r\n")
                return
            if resp is None:
                self.wfile.write(b"test> ")
                continue
            self.wfile.write(resp.replace("\n", "\r\n").encode() +
                             b"\r\ntest> ")


class Server(socketserver.ThreadingTCPServer):
    allow_reuse_address = True
    daemon_threads = True


if __name__ == "__main__":
    port = int(__import__("sys").argv[1]) if len(
        __import__("sys").argv) > 1 else 2323
    with Server(("127.0.0.1", port), Handler) as srv:
        print(f"test server on 127.0.0.1:{port}")
        srv.serve_forever()
