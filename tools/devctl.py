#!/usr/bin/env python3
"""devctl — send DevTools commands to a running game (docs/devtools.md).

The game must be running with the bridge armed: `make dev-run`.

Usage:
  tools/devctl.py help
  tools/devctl.py enemy.spawn type=blob rel='[3,0]' count=2
  tools/devctl.py paint.splat pos='[2,2]' color=green radius=2.5
  tools/devctl.py --json '{"cmd": "state.wave"}'

Values parse as JSON when they can (numbers, bools, arrays), else as strings.
Exit codes: 0 command ok, 1 command error, 2 cannot reach the game.
"""
import argparse
import json
import socket
import sys


def parse_value(text):
    try:
        return json.loads(text)
    except json.JSONDecodeError:
        return text


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("cmd", nargs="?", help="command name, e.g. state.player")
    parser.add_argument("kv", nargs="*", help="args as key=value")
    parser.add_argument("--port", type=int, default=8642)
    parser.add_argument("--json", dest="raw", help="raw request JSON, overrides cmd/kv")
    args = parser.parse_args()

    if args.raw:
        request = json.loads(args.raw)
    elif args.cmd:
        request = {"cmd": args.cmd, "args": {k: parse_value(v) for k, v in (item.split("=", 1) for item in args.kv)}}
    else:
        parser.error("need a command or --json")
    request.setdefault("id", 1)

    try:
        with socket.create_connection(("127.0.0.1", args.port), timeout=10) as sock:
            sock.sendall((json.dumps(request) + "\n").encode())
            line = sock.makefile().readline()
    except OSError as err:
        print(f"Cannot reach the game on 127.0.0.1:{args.port} ({err}) — start it with 'make dev-run'", file=sys.stderr)
        sys.exit(2)

    if not line:
        print("Connection closed before a response arrived — check godot.log", file=sys.stderr)
        sys.exit(2)
    response = json.loads(line)
    print(json.dumps(response, indent=2))
    sys.exit(0 if response.get("ok") else 1)


if __name__ == "__main__":
    main()
