"""Talks to a test copy of ASMO the way check.py and stability.py need: commands, the asmo command, start and quit.

Always on the throwaway store (ASMO_TEST_STORE) and a pretend calendar, opened behind the other windows.
"""
import os, re, shutil, subprocess, sys, time

caches = os.path.expanduser("~/Library/Caches/com.realallensong.asmo/")
app = cli = out = notes = ""
lang, events = "zh-Hans", "busy"


class NotAnswering(Exception): pass


def use(app_path, cli_path, out_path, language="zh-Hans", calendar="busy", say=print):
    global app, cli, out, notes, lang, events, log
    app, cli, out = (os.path.abspath(p) for p in (app_path, cli_path, out_path))
    lang, events, log = language, calendar, say
    notes = os.path.join(out, "notes"); os.makedirs(notes, exist_ok=True)


def nav(command, settle=0.12):
    part = caches + "nav.tmp"
    with open(part, "w") as f: f.write(command)
    os.rename(part, caches + "asmo-nav.txt")
    started = time.time()
    while os.path.exists(caches + "asmo-nav.txt"):
        time.sleep(0.01)
        if time.time() - started > 20: raise NotAnswering(command)
    time.sleep(settle)


def ask(command):
    path = caches + "asmo-ed.txt"
    if os.path.exists(path): os.remove(path)
    nav("ed:" + command, 0)
    for _ in range(200):
        if os.path.exists(path): time.sleep(0.02); return open(path).read()
        time.sleep(0.01)
    return ""


def place():
    found = dict(re.findall(r"(\w+)=(\S+)", ask("place")))
    return {k: (int(v) if re.fullmatch(r"-?\d+", v) else v) for k, v in found.items()}


def asmo(*args, text=None):
    done = subprocess.run([cli, "--test", *args], capture_output=True, text=True, input=text)
    if done.returncode: log("asmo", args, done.stdout, done.stderr)
    return done.stdout


def picture(name):
    path = caches + "asmo-snapshot.png"
    if os.path.exists(path): os.remove(path)
    open(caches + "asmo-snapshot.request", "w").close()
    for _ in range(50):
        if os.path.exists(path): time.sleep(0.3); shutil.copy(path, f"{out}/{name}.png"); break
        time.sleep(0.1)
    if os.environ.get("CI"): subprocess.run(["screencapture", "-x", f"{out}/{name}-screen.png"])


def running():
    lines = subprocess.run(["ps", "-axo", "pid=,comm="], capture_output=True, text=True).stdout.splitlines()
    return [int(l.split()[0]) for l in lines if l.strip().endswith(app + "/Contents/MacOS/ASMO")]


def quit_app():
    for pid in running(): os.kill(pid, 15)
    for _ in range(80):
        if not running(): return
        time.sleep(0.1)


def launch():
    """(The goals folded, whatever the person's own copy on this Mac has: the two share their settings.)"""
    quit_app(); os.makedirs(caches, exist_ok=True)
    env = {"ASMO_TEST_STORE": "1", "ASMO_TEST_NOTES": notes, "ASMO_TEST_EVENTS": events}
    subprocess.run(["open", "-g", "-n", *sum((["--env", f"{k}={v}"] for k, v in env.items()), []), app,
                    "--args", "-AppleLanguages", f"({lang})", "-goalsTodayOpen", "NO"], check=True)
    for _ in range(100):
        if "tasks" in subprocess.run([cli, "--test", "today"], capture_output=True, text=True).stdout: break
        time.sleep(0.2)
    time.sleep(2.5)
