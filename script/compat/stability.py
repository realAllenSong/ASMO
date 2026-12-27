#!/usr/bin/env python3
"""Does what a day of using 逐日 does, over and over for about a minute, and measures what only repetition shows.

    script/compat/stability.py                  builds an optimised copy that takes test commands, then runs it
    script/compat/stability.py APP ASMO         runs this copy with this asmo command (the one in a release's Helpers)
        [--seconds 30] [--seed 7] [--out FOLDER]

The copy has the release's settings with the test doors left in: a release build only opens the person's own planner,
so it is never started for a test here. Works on the test store and a pretend calendar, behind the other windows.
Exits 1 on a call that never returns, a crash, an action that didn't happen, a planner that isn't the same afterwards,
steps that are slow or get slower, and memory, threads or open files that keep growing. test_stability.py shows that
each of these is caught. Not covered: iCloud, Apple Calendar and Reminders (a test copy never touches them).
"""
import datetime, glob, json, os, random, re, shutil, signal, socket, statistics, struct, subprocess, sys, tempfile, time, zlib

SLOWEST_S = 6.0          # one step, on a Mac that is busy with other things
LOOP_S = 12.0            # how long a drawing may take before the app gives it up (WKWebView.answer)
SLOWER = 2.0             # every one in the last third of the run against the first third
GROWTH = {"memory_mb": 80, "graphics_mb": 400, "threads": 12, "files": 12}
MARK = "稳定"


def verdict(r):
    """What is wrong with a finished run; empty when it is fine."""
    bad = []
    if r["stuck"]: bad.append(f"the app stopped answering: {r['stuck']}")
    if r["crashes"]: bad.append(f"it crashed: {', '.join(r['crashes'])}")
    if r["rounds"] < 3: bad.append(f"only {r['rounds']} rounds ran")
    if not r["growth"] and not (r["stuck"] or r["crashes"]): bad.append("memory, threads and open files weren't measured")
    bad += [f"didn't happen: {what}" for what in r["missed"]]
    bad += [f"not the same: {what}" for what in r["changed"]]
    for step, times in r["times"].items():
        if max(times) > SLOWEST_S: bad.append(f"{step} took {max(times):.1f} s")
        third = len(times) // 3
        if third >= 2:
            first, last = statistics.median(times[:third]), min(times[-third:])     # one slow moment isn't it
            if last > first * SLOWER and last - first > 0.3: bad.append(f"{step} got slower: {first:.2f} s, then {last:.2f} s")
    return bad + [f"{k} grew by {r['growth'][k]}" for k, most in GROWTH.items() if r["growth"].get(k, 0) > most]


class Gone(Exception): pass


def growth(samples):
    """From the lower of the first two samples after the warm-up to the lowest of the last two: a passing peak isn't a leak."""
    if len(samples) < 4: return {}
    return {k: min(s[k] for s in samples[-2:]) - min(s[k] for s in samples[:2]) for k in samples[0]}


def build():
    root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    team = re.search(r"^DEVELOPMENT_TEAM\s*=\s*(\S+)", open(f"{root}/Config/Personal.xcconfig").read(), re.M)[1]
    made = subprocess.run(["xcodebuild", "-project", "ASMO.xcodeproj", "-scheme", "ASMO", "-configuration", "Release",
                           "-destination", "platform=macOS", "-derivedDataPath", "DerivedData/stability",
                           "CODE_SIGN_STYLE=Manual", "CODE_SIGN_IDENTITY=Apple Development", f"DEVELOPMENT_TEAM={team}",
                           "SWIFT_ACTIVE_COMPILATION_CONDITIONS=DEBUG", "build"], cwd=root, capture_output=True, text=True)
    if made.returncode: sys.exit("the copy didn't build:\n" + "\n".join(l for l in made.stdout.splitlines() if "error:" in l)[:2000])
    # The command as it ships, from the newest release zip; without one, a fresh build of it.
    zips = sorted(glob.glob(f"{root}/dist/ASMO-v*-macOS.zip"), key=os.path.getmtime)
    folder = tempfile.mkdtemp(prefix="asmo-stability-")
    if zips and not subprocess.run(["ditto", "-x", "-k", zips[-1], folder]).returncode:
        print("asmo from", os.path.basename(zips[-1])); command = f"{folder}/ASMO.app/Contents/Helpers/asmo"
    else:
        subprocess.run(["swift", "build", "-c", "release", "--product", "asmo"], cwd=root, check=True, capture_output=True)
        command = f"{root}/.build/release/asmo"
    return f"{root}/DerivedData/stability/Build/Products/Release/ASMO.app", command


def main():
    import drive
    from drive import nav, quit_app, running
    given = [a for i, a in enumerate(sys.argv[1:], 1) if not a.startswith("--") and not sys.argv[i - 1].startswith("--")]
    def option(name, default): return sys.argv[sys.argv.index(name) + 1] if name in sys.argv else default
    seconds, dice = float(option("--seconds", 30)), random.Random(int(option("--seed", 7)))
    others = subprocess.run(["ps", "-axo", "comm="], capture_output=True, text=True).stdout.splitlines()
    app, cli = given if len(given) == 2 else build()
    if any("DerivedData" in o and o.endswith("/ASMO.app/Contents/MacOS/ASMO") for o in others):
        sys.exit("another test copy of ASMO is running: it answers the same commands, so close it first")
    out = option("--out", "") or tempfile.mkdtemp(prefix="asmo-stability-out-")
    # (macOS calls the same folder /tmp and /private/tmp, and the app takes the two for different places.)
    out = re.sub(r"^/private(?=/(tmp|var)/)", "", os.path.abspath(out)); os.makedirs(out, exist_ok=True)
    drive.use(app, cli, out, calendar="on")
    today = datetime.date.today()
    days = [str(today + datetime.timedelta(days=n)) for n in range(3)]
    r = {"stuck": "", "crashes": [], "rounds": 0, "missed": [], "changed": [], "times": {}, "growth": {}}
    began, samples, pids, done = time.time(), [], [], False

    def alive():
        try: os.kill(pids[-1], 0); return True
        except OSError: return False

    def asmo(*args, text=None, fine=True):
        if not alive(): raise Gone
        one = subprocess.Popen([cli, "--test", *args], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        try: said, trouble = one.communicate(text, timeout=25)
        except subprocess.TimeoutExpired:       # what both sides are waiting for, before either is stopped
            for name, pid in (("command", one.pid), ("app", pids[-1])):
                subprocess.run(["sample", str(pid), "1", "-file", f"{out}/hang-{name}.txt"], capture_output=True)
                with open(f"{out}/hang-{name}-files.txt", "w") as f: subprocess.run(["lsof", "-nP", "-p", str(pid)], stdout=f)
            one.kill(); raise drive.NotAnswering("asmo " + " ".join(args))
        if fine and one.returncode: r["missed"].append(f"asmo {' '.join(args)}: {(said + trouble).strip()[:160]}")
        return said

    def items(day):
        def flat(tasks): return [t for one in tasks for t in (one, *flat(one.get("subtasks") or []))]
        return flat(json.loads(asmo("day", day) or "{}").get("tasks", []))

    def find(title, day): return next((t for t in items(day) if t["title"] == title), None)

    def until(what, true, wait=6, rest=0.04):
        """The step's effect seen within `wait` seconds; how long it took counts for the step's name."""
        started = time.time()
        while not (seen := true()) and time.time() - started < wait: time.sleep(rest)
        r["times"].setdefault(what, []).append(time.time() - started)
        if not seen: r["missed"].append(f"{what} (round {r['rounds'] + 1})")
        return seen

    def page():
        """The words on the page or in the open note."""
        path = drive.caches + "asmo-tasks.txt"
        if os.path.exists(path): os.remove(path)
        nav("pagetext", 0)
        for _ in range(200):
            if os.path.exists(path): return open(path).read()
            time.sleep(0.01)
        return ""

    def written(file): return open(file).read() if os.path.exists(file) else ""

    def state():
        """Everything written on the test days, without the ids an item gets anew each time."""
        def plain(t): return {k: ([plain(s) for s in v] if k == "subtasks" else v) for k, v in t.items() if k not in ("id", "under", "parent")}
        return [[plain(t) for t in json.loads(asmo("day", d) or "{}").get("tasks", [])] + [json.loads(asmo("page", d) or "{}")] for d in days]

    def usage():
        pid = pids[-1]
        def said(*command): return subprocess.run([*command, str(pid)], capture_output=True, text=True).stdout
        report, unit = said("footprint", "-p"), {"B": 0, "KB": 1 / 1024, "MB": 1, "GB": 1024}
        whole = re.search(r"Footprint: ([\d.]+) (KB|MB|GB)", report)
        # The window's drawn surfaces come and go as a block (257 MB here) when macOS sees the window covered or not.
        drawn = re.search(r"^\s*([\d.]+) (B|KB|MB|GB)\s.*IOAccelerator \(graphics\)", report, re.M)
        drawn = round(float(drawn[1]) * unit[drawn[2]]) if drawn else 0
        return {"memory_mb": round(float(whole[1]) * unit[whole[2]]) - drawn, "graphics_mb": drawn,
                "threads": len(said("ps", "-M", "-p").splitlines()) - 1, "files": len(said("lsof", "-nP", "-p").splitlines())}

    def blocks(day): return json.loads(asmo("page", day) or "{}").get("blocks", [])

    def clean():
        for day in days:
            mine = [t["id"] for t in json.loads(asmo("day", day) or "{}").get("tasks", []) if MARK in t["title"]]
            if mine: asmo("rm", *mine)

    def start(): drive.launch(); pids.extend(running())

    def round_(n):
        day, one = dice.choice(days), f"{MARK} {n}"
        def pause(): time.sleep(dice.choice((0, 0, 0.02, 0.1, 0.3)))
        # Written by an agent, then seen on the page.
        asmo("add", "--json", text=json.dumps([{"title": one, "day": day, "time": "09:00", "end": "10:00", "subtasks": [{"title": one + " 小项"}]}]))
        nav("paperday:" + day, 0)
        until("an added item is on the page", lambda: one + " 小项" in page())
        # Written on the page and seen in the store (saved a moment after writing stops), changed every other round.
        nav("caret:$" + one + " 小项", 0); nav("ed:key:insertNewline:", 0); nav(f"ed:type:{one} 手写", 0)
        line = one + " 手写"
        pause()
        if n % 2:       # else the page is left at once, and it must be saved all the same
            until("a line written is saved", lambda: find(line, day))
            nav("ed:type: 改过", 0); line += " 改过"
            until("a line changed is saved", lambda: find(line, day))
        else:
            nav("note:home", 0); until("a line written is saved when the page is left", lambda: find(line, day))
            nav("note:days", 0); nav("paperday:" + day, 0); until("the days are back", lambda: line in page())
        # Checked on the page and unchecked by an agent.
        nav(f"ed:checkclick:{one} 手写", 0)
        mine = until("a click on the bullet checks the item", lambda: (t := find(line, day)) and t.get("done") and t)
        if mine:
            asmo("undone", mine["id"]); until("an item is unchecked", lambda: not find(mine["title"], day).get("done"))
        first = find(one, day)
        if first:
            asmo("set", first["id"], "--title", one + " 新名", "--time", "11:30", "--end", "none")
            until("a new title and time are on the page", lambda: any(one + " 新名" in l and "11:30" in l for l in page().split("\n")))
        # Other days, a note with a picture, a diagram and a table; windows and panels.
        for _ in range(3): nav("paperday:" + str(today + datetime.timedelta(days=dice.randint(-40, 40))), dice.choice((0, 0.05)))
        note = f"{MARK}/笔记 {n % 3}"
        asmo("note", "write", note, text=f"# 笔记 {n}\n\n正文 {n}\n\n| 甲 | 乙 |\n|---|---|\n| 1 | {n} |\n\n```mermaid\nflowchart LR\n  A{n} --> B\n```\n\n$x^{{{n}}}$\n")
        nav(f"note:open:{note}.md", 0)
        until("a note opens", lambda: f"正文 {n}" in page())
        nav("ed:end", 0); nav(f"ed:type:⏎写在末尾 {n}", 0)
        file = f"{drive.notes}/{note}.md"
        until("a note written in is saved", lambda: f"写在末尾 {n}" in written(file), rest=0)
        # Changed elsewhere the moment it is there (the app has not noted its own writing yet), as iCloud Drive or git
        # would, and written in again here: both are kept.
        with open(file, "a") as f: f.write(f"\n别处同步来的 {n}\n")
        until("a note changed elsewhere is shown", lambda: f"别处同步来的 {n}" in page(), wait=8)
        nav("ed:end", 0); nav(f"ed:type:⏎又写了 {n}", 0)
        until("both sides of a note are kept", lambda: f"别处同步来的 {n}" in written(file) and f"又写了 {n}" in written(file))
        if n % 2:
            asmo("attach", picture, "--day", day)
        nav("note:days", 0); nav("settings", dice.choice((0, 0.2))); nav("note:whatsnew-close", 0)
        nav("window:" + dice.choice(("900|700", "1400|860", "760|800")), 0); nav("window:1200|800", 0)
        nav("paperday:" + day, 0)
        until("the days are back", lambda: one + " 新名" in page())
        # Saving fails for a moment while a line is written: it is saved once it works again.
        if n % 3 == 0:
            nav("failsave:1", 0); nav("caret:$" + one + " 新名", 0); nav("ed:key:insertNewline:", 0); nav(f"ed:type:{one} 断开时", 0.4)
            nav("failsave:0", 0)
            until("a line written while saving failed is saved later", lambda: find(one + " 断开时", day), 10)
        # Deleted on the page, then the rest by an agent; brought back and deleted again.
        nav("ed:line:" + one + " 手写", 0); nav("ed:key:deleteBackward:", 0)
        if n % 2: nav("note:home", 0); nav("note:days", 0); nav("paperday:" + day, 0)
        until("a line deleted is gone from the store", lambda: not find(line, day))
        top = find(one + " 新名", day)
        if top:
            asmo("rm", top["id"]); until("a deleted item leaves the page", lambda: one + " 新名" not in page())
            asmo("undo"); until("undo brings it back", lambda: one + " 新名" in page())
        clean()
        if n % 2:
            added = [b["id"] for b in blocks(day) if "](" in b["markdown"]]
            if added: asmo("page", "rm", day, *added)
        until("the page is as before", lambda: MARK not in page())

    def quick(n):
        """Many times over: another day, a note, back, and an item that comes and goes."""
        day = str(today + datetime.timedelta(days=dice.randint(-20, 20)))
        nav("paperday:" + day, 0); nav(f"note:open:{MARK}/笔记 {n % min(3, r['rounds'])}.md", 0)
        until("quickly: a note opens", lambda: "# 笔记" in page())
        nav("note:days", 0)
        asmo("add", f"{MARK} 快 {n}", "--day", days[0]); made = find(f"{MARK} 快 {n}", days[0])
        if not made: r["missed"].append(f"quickly: an item is added ({n})"); return
        asmo("done", made["id"]); asmo("rm", made["id"])
        until("quickly: it is gone", lambda: not find(f"{MARK} 快 {n}", days[0]))

    def meanwhile():
        """Eight agents at once, ones that leave without waiting, and requests that make no sense."""
        at_once = [subprocess.Popen([cli, "--test", "add", f"{MARK} 同时 {n}", "--day", days[1]], stdout=subprocess.DEVNULL) for n in range(8)]
        for one in at_once: one.wait(20)
        until("eight at once are all saved", lambda: sum(f"{MARK} 同时" in t["title"] for t in items(days[1])) == 8)
        path = os.path.expanduser("~/Library/Application Support/ASMO/asmo-test.sock")
        for words in (b"", b'{"cmd": "add", "ti', b"\xff\xfe\x00", b"[]"):
            with socket.socket(socket.AF_UNIX) as s: s.connect(path); s.sendall(words)
        for n in range(60):      # gone before the answer: once ended the whole app without a crash report
            with socket.socket(socket.AF_UNIX) as s: s.connect(path); s.sendall(b'{"cmd": "ping"}')
            time.sleep(0.005)
        # macOS now and then loses the end of a request: here it never comes, and there must be an answer all the same.
        with socket.socket(socket.AF_UNIX) as s:
            s.settimeout(5); s.connect(path); s.sendall(b'{"cmd": "ping"}')
            try: answered = s.recv(100)
            except TimeoutError: answered = b""
        if not answered: r["missed"].append("a request whose end never arrives is answered")
        # A chart that sends some versions of mermaid into an endless loop: an answer, whatever it is, and the next is drawn.
        asmo("note", "write", f"{MARK}/图", text="```mermaid\nflowchart LR\n  A --> B\n```\n")
        started = time.time()
        asmo("page", "write", days[2], text=f"{MARK}\n\n```mermaid\ngantt\n  excludes monday,tuesday,wednesday,thursday,friday,saturday,sunday\n"
             "  one :2025-01-01, 1d\n```\n", fine=False)
        r["times"]["a chart that never ends is answered (time beyond the limit)"] = [max(0, time.time() - started - LOOP_S)]
        asmo("page", "write", days[2], text=f"{MARK}\n\n```mermaid\nflowchart LR\n  A --> B\n```\n")
        asmo("page", "rm", days[2], *[b["id"] for b in blocks(days[2]) if MARK in b["markdown"] or "mermaid" in b["markdown"]])
        asmo("set", "ffffffff", "--title", "没有", fine=False); asmo("day", "2026-99-99", fine=False)
        until("it answers after nonsense", lambda: "tasks" in asmo("today"))
        clean()

    picture = f"{out}/picture.png"
    def chunk(kind, data): return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    with open(picture, "wb") as f:      # 64 × 64, one colour
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 64, 64, 8, 2, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress((b"\0" + b"\x60\x80\xa0" * 64) * 64)) + chunk(b"IEND", b""))
    os.makedirs(drive.notes + "/" + MARK, exist_ok=True)
    try:
        start(); clean()
        before, loop = state(), time.time()
        while time.time() - loop < seconds or r["rounds"] < 3:
            round_(r["rounds"]); r["rounds"] += 1
        rounds_end = time.time()
        n = -1
        while time.time() - rounds_end < seconds / 2 or len(samples) < 4:
            quick(n := n + 1)
            if n % 2: samples.append(usage())
        print(f"{r['rounds']} rounds until {rounds_end - loop:.0f} s, {n + 1} quick ones until {time.time() - loop:.0f} s", flush=True)
        meanwhile()
        if (after := state()) != before:
            r["changed"].append("the days after everything written was deleted again: " + " → ".join(
                json.dumps(x, ensure_ascii=False)[:400] for one, two in zip(before, after) if one != two for x in (one, two)))
        r["growth"] = growth(samples)
        # Closed and opened again, once properly and once killed: what was written is there.
        asmo("add", f"{MARK} 留下", "--day", days[0], "--time", "08:00")
        nav("paper", 0.2); nav(f"caret:${MARK} 留下", 0); nav("ed:key:insertNewline:", 0); nav(f"ed:type:{MARK} 最后一行", 0)
        nav("quit", 0)
        ended = time.time()
        while running() and time.time() - ended < 10: time.sleep(0.1)
        if running(): raise drive.NotAnswering("quit")
        start()
        if not find(f"{MARK} 最后一行", days[0]): r["missed"].append("a line written right before quitting is there after opening")
        kept = state()
        os.kill(running()[0], signal.SIGKILL); start()
        if state() != kept: r["changed"].append("the days after it was killed and opened again")
        clean(); done = True
    except (Gone, ConnectionError): pass      # (told apart below: gone, or there and refusing)
    except drive.NotAnswering as error:
        r["stuck"] = str(error)
        for pid in running(): subprocess.run(["sample", str(pid), "2", "-file", f"{out}/hang.txt"], capture_output=True)
    finally:
        gone = [p for p in pids[-1:] if p not in running()]
        quit_app()
        # Not kept: the unpacked command, and this copy among the apps macOS may open instead of the installed one.
        if len(given) != 2 and "asmo-stability-" in cli: shutil.rmtree(cli.split("/ASMO.app/")[0], ignore_errors=True)
        subprocess.run(["/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister", "-u", app],
                       capture_output=True)
    time.sleep(1)
    for report in glob.glob(os.path.expanduser("~/Library/Logs/DiagnosticReports/ASMO-*.ips")):
        if os.path.getmtime(report) >= began and any(f'"pid" : {p},' in open(report, errors="replace").read() for p in pids):
            r["crashes"].append(os.path.basename(report))
    if not gone and r["rounds"] and not done: r["stuck"] = r["stuck"] or "it refuses the asmo command"
    if gone and not r["crashes"]: r["crashes"].append("it was gone before it was closed")
    print(f"{r['rounds']} rounds in {time.time() - began:.0f} s; grew by {r['growth']}; {samples[:1]} … {samples[-1:]}")
    for step, times in r["times"].items(): print(f"  {step}: {len(times)}×, median {statistics.median(times):.2f} s, slowest {max(times):.2f} s")
    bad = verdict(r)
    print("\n".join(["FAIL " + b for b in bad]) if bad else "stability: all good", flush=True)
    if bad: print("kept:", out)
    sys.exit(1 if bad else 0)


if __name__ == "__main__": main()
