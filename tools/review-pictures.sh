#!/usr/bin/env python3
"""Goes through the players' uploaded pictures that wait for review (card art
and company logos): opens each one and asks whether others may see it.

  tools/review-pictures.sh [--server https://...] [--env .env.fly] [--list]

The server address comes from client/scripts/net/app_info.gd and the key
(NAKAMA_HTTP_KEY) from the env file. --list only prints what is waiting.
See docs/deploy.md "Designer" for the rules behind it.
"""
import argparse
import base64
import json
import pathlib
import re
import subprocess
import sys
import tempfile
import urllib.parse

ROOT = pathlib.Path(__file__).resolve().parent.parent
PARTS = {"back": "card back", "logo": "company logo"}
CHOICES = {"a": "approve", "r": "refuse, with a strike", "n": "refuse, no strike", "s": "skip", "q": "quit"}


def read_key(path):
    if path.exists():
        for line in path.read_text(encoding="utf-8").splitlines():
            name, _, value = line.partition("=")
            if name.strip() == "NAKAMA_HTTP_KEY":
                return value.strip().strip("\"'")
    sys.exit(f"No NAKAMA_HTTP_KEY in {path}")


def default_server():
    text = next(ROOT.glob("client/scripts/**/app_info.gd")).read_text(encoding="utf-8")
    found = re.search(r'SERVER_ADDRESS\b[^"\n]*"([^"]+)"', text)
    return found.group(1) if found else sys.exit("No SERVER_ADDRESS in app_info.gd: pass --server")


def call(server, key, rpc, body):
    url = f"{server.rstrip('/')}/v2/rpc/{rpc}?unwrap&http_key={urllib.parse.quote(key, safe='')}"
    # WHY curl with its settings on stdin: it uses the Mac's own certificates,
    # and the key stays out of the process list.
    quoted = json.dumps(json.dumps(body))
    config = f'url = "{url}"\nrequest = "POST"\ndata = {quoted}\nsilent\nshow-error\nmax-time = 30\nwrite-out = "\\n%{{http_code}}"\n'
    done = subprocess.run(["curl", "-K", "-"], input=config, capture_output=True, text=True)
    answer, _, code = done.stdout.rpartition("\n")
    if done.returncode != 0 or code != "200":
        sys.exit(f"{rpc} failed ({code or 'no answer'}): {(answer or done.stderr).strip()[:300]}")
    return json.loads(answer)


def waiting(server, key):
    items, cursor = [], ""
    while True:
        page = call(server, key, "moderation_queue", {"limit": 20, "cursor": cursor})
        items += page["items"]
        cursor = page.get("cursor", "")
        if not cursor:
            return items


def show(item, folder):
    path = pathlib.Path(folder) / f"{item['hash'][:12]}.webp"
    path.write_bytes(base64.b64decode(item["data"]))
    opener = "open" if sys.platform == "darwin" else "xdg-open"
    try:
        subprocess.run([opener, str(path)], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except (OSError, subprocess.CalledProcessError):
        print(f"  Open it yourself: {path}")


def ask():
    print("  " + "   ".join(f"[{k}] {v}" for k, v in CHOICES.items()))
    while True:
        try:
            answer = input("  > ").strip().lower()
        except EOFError:
            return "q"
        if answer in CHOICES:
            return answer


def main():
    args = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    args.add_argument("--server")
    args.add_argument("--env", default=str(ROOT / ".env.fly"))
    args.add_argument("--list", action="store_true")
    opts = args.parse_args()
    server = opts.server or default_server()
    key = read_key(pathlib.Path(opts.env))
    items = waiting(server, key)
    print(f"{len(items)} to review on {server}")
    with tempfile.TemporaryDirectory() as folder:
        for i, item in enumerate(items, 1):
            part = item.get("part", "")
            what = PARTS.get(part, f"company {int(part[1:]) + 1} card art" if re.fullmatch(r"c\d", part) else "picture")
            print(f"\n{i}. {what}, player {item.get('owner')}, {item.get('reports', 0)} reports")
            print("  " + ("Reported, still showing to everyone." if item.get("status") == "approved" else "Hidden from others until you decide."))
            if opts.list:
                continue
            if not item.get("data"):
                print("  Skipped: the picture itself is gone.")
                continue
            show(item, folder)
            answer = ask()
            if answer == "q":
                break
            if answer == "s":
                continue
            body = {"hash": item["hash"], "verdict": "approve" if answer == "a" else "reject"}
            if answer == "n":
                body["strike"] = False
            print("  " + call(server, key, "moderate_card_art", body)["status"])


if __name__ == "__main__":
    main()
