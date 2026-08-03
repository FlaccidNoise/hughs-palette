#!/usr/bin/env python3
"""Agent-driven full run of Hugh's Palette through the DevTools bridge.

Launches the windowed game, then drives menu -> spend -> loadout -> 9 waves
-> Megablob -> summary -> menu using only bridge commands (input injection +
dev cheats), screenshotting each phase. Writes evidence JSON + screenshots to
production/devtools-verification/.
"""
import json
import os
import shutil
import socket
import subprocess
import sys
import time

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GODOT = os.path.expanduser("~/Downloads/Godot.app/Contents/MacOS/Godot")
OUT = os.path.join(REPO, "production", "devtools-verification")
LOG = os.path.join(OUT, "e2e_game.log")

evidence = []


def note(step, ok, detail=""):
    evidence.append({"step": step, "ok": bool(ok), "detail": detail})
    print(("PASS  " if ok else "FAIL  ") + step + (" — " + detail if detail else ""), flush=True)


class Bridge:
    def __init__(self, port=8642):
        self.port = port
        self.sock = None
        self.file = None
        self.next_id = 0

    def connect(self, timeout=40):
        deadline = time.time() + timeout
        while time.time() < deadline:
            try:
                self.sock = socket.create_connection(("127.0.0.1", self.port), timeout=10)
                self.file = self.sock.makefile()
                return True
            except OSError:
                time.sleep(0.5)
        return False

    def cmd(self, name, /, **args):
        self.next_id += 1
        payload = {"id": self.next_id, "cmd": name, "args": args}
        self.sock.sendall((json.dumps(payload) + "\n").encode())
        line = self.file.readline()
        if not line:
            raise RuntimeError(f"bridge closed during {name}")
        return json.loads(line)

    def shot(self, label):
        result = self.cmd("screenshot")
        if not result.get("ok"):
            note(f"screenshot {label}", False, result.get("error", ""))
            return None
        src = result["data"]["path"]
        dst = os.path.join(OUT, label + ".png")
        shutil.copyfile(src, dst)
        note(f"screenshot {label}", True, dst)
        return dst

    def ui(self):
        return self.cmd("state.ui")["data"]

    def wave(self):
        result = self.cmd("state.wave")
        return result["data"] if result.get("ok") else {}

    def button(self, suffix):
        for b in self.ui()["buttons"]:
            if b["path"].endswith(suffix):
                return b
        return None

    def click(self, suffix):
        b = self.button(suffix)
        if b is None:
            return False
        return self.cmd("input.click", node=b["path"]).get("ok", False)

    def wait(self, pred, timeout, interval=0.4):
        deadline = time.time() + timeout
        while time.time() < deadline:
            if pred():
                return True
            time.sleep(interval)
        return False


def main():
    os.makedirs(OUT, exist_ok=True)
    game = subprocess.Popen(
        [GODOT, "--path", REPO],
        env={**os.environ, "HUGH_DEVTOOLS": "1"},
        stdout=open(LOG, "w"), stderr=subprocess.STDOUT,
    )
    br = Bridge()
    try:
        note("bridge connects to launched game", br.connect())

        # --- Menu ---
        app = br.cmd("state.app")["data"]
        note("boots to App scene, not in run", app["scene"] == "App" and not app["in_run"])
        ok = br.wait(lambda: "MainMenu" in br.ui()["screens"], 10)
        focused = br.ui()["focused"]
        note("main menu visible with focus", ok and focused != "", f"focused={focused}")
        br.shot("01_main_menu")

        # --- Spend -> Loadout ---
        note("click Play", br.click("PlayButton"))
        note("spend screen appears", br.wait(lambda: "SpendScreen" in br.ui()["screens"], 10))
        br.shot("02_spend")
        note("click Back (to loadout)", br.click("BackButton"))
        note("loadout picker appears", br.wait(lambda: "LoadoutPicker" in br.ui()["screens"], 10))
        br.shot("03_loadout")
        confirm = br.button("ConfirmButton")
        note("confirm enabled (last loadout preselected)", confirm and not confirm["disabled"])
        note("click Confirm", br.click("ConfirmButton"))
        note("run starts", br.wait(lambda: br.cmd("state.app")["data"]["in_run"], 15))

        # --- Wave 1 combat proof at 1x ---
        br.cmd("player.god", on=True)
        wave = br.wave()
        note("wave 1 spawning", wave.get("wave") == 1, json.dumps(wave))
        br.shot("04_wave1")
        br.cmd("enemy.spawn", type="blob", rel=[3, 0])
        before = br.cmd("state.paint")["data"]["painted_cells"]
        for _ in range(4):
            br.cmd("input.action", name="skill_1")
            time.sleep(0.5)
        time.sleep(1.5)
        after = br.cmd("state.paint")["data"]["painted_cells"]
        note("casting skill_1 paints the grid", after > before, f"{before} -> {after} cells")
        feel = br.cmd("state.feel")["data"]
        note("state.feel readable mid-combat", "trauma" in feel, json.dumps(feel))
        br.shot("05_combat")

        # --- Fast-forward waves 2-8 ---
        deadline = time.time() + 480
        cards_taken = 0
        last_wave = 1
        while time.time() < deadline:
            ui = br.ui()
            if "CardSelect" in ui["screens"]:
                card = next((b for b in ui["buttons"]
                             if "CardSelect" in b["path"] and not b["disabled"]
                             and not b["path"].endswith(("RerollButton", "BanishButton"))), None)
                if card:
                    br.cmd("input.click", node=card["path"])
                    cards_taken += 1
                time.sleep(0.6)
                continue
            wave = br.wave()
            if wave.get("state") == "BOSS":
                break
            if wave.get("wave", 0) != last_wave:
                last_wave = wave["wave"]
                print(f"  ... wave {last_wave} ({wave.get('state')})", flush=True)
            br.cmd("enemy.kill", all=True)
            # Hit-stop from those kills restores Engine.time_scale to 1.0 —
            # re-assert the fast-forward every sweep.
            br.cmd("time.scale", value=8.0)
            time.sleep(1.0)
        note("reached the boss wave", br.wave().get("state") == "BOSS",
             f"cards clicked along the way: {cards_taken}")

        # --- Megablob ---
        br.cmd("time.scale", value=1.0)
        time.sleep(1.0)
        boss = next((e for e in br.cmd("state.enemies")["data"]["enemies"]
                     if e["type"] == "megablob"), None)
        note("megablob alive", boss is not None,
             f"hp {boss['hp']:.0f}/{boss['max_hp']:.0f}" if boss else "")
        br.shot("06_boss")
        for _ in range(3):
            br.cmd("input.action", name="skill_1")
            time.sleep(0.4)
        if boss:
            br.cmd("enemy.kill", id=boss["id"])

        # --- Summary ---
        note("run ends in victory summary",
             br.wait(lambda: "RunSummary" in br.ui()["screens"], 30))
        note("app back out of run", not br.cmd("state.app")["data"]["in_run"])
        br.shot("07_summary")

        # --- Back to menu, restore profile ---
        # The reveal animation keeps the summary buttons disabled at first.
        note("summary buttons enable after reveal",
             br.wait(lambda: (lambda b: b and not b["disabled"])(br.button("TertiaryButton")), 20))
        note("click Main Menu", br.click("TertiaryButton"))
        note("menu again (loop closed)", br.wait(lambda: "MainMenu" in br.ui()["screens"], 10))
        br.shot("08_menu_after")
        restore = br.cmd("profile.restore")
        note("owner profile restored", restore.get("ok", False))
        br.click("QuitButton")
    finally:
        time.sleep(2)
        if game.poll() is None:
            game.terminate()
        with open(os.path.join(OUT, "evidence.json"), "w") as f:
            json.dump(evidence, f, indent=2)

    failures = [e for e in evidence if not e["ok"]]
    print(f"\n{len(evidence)} steps, {len(failures)} failures", flush=True)
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
