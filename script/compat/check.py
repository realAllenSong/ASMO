#!/usr/bin/env python3
"""Drives a Debug ASMO on the Mac it runs on, the way someone writes a day, and records what the page does.

    script/compat/check.py path/to/ASMO.app path/to/asmo OUT [--lang zh-Hans|en]

Works on a throwaway store (ASMO_TEST_STORE) and a pretend calendar. Writes OUT/report.txt and pictures. Exits 1
when something is off. The same steps run on every macOS version in .github/workflows/compat.yml.
"""
import datetime, json, os, platform, re, shutil, subprocess, sys, time

app, cli = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2])
out = os.path.abspath(sys.argv[3]); os.makedirs(out, exist_ok=True)
lang = sys.argv[sys.argv.index("--lang") + 1] if "--lang" in sys.argv else "zh-Hans"
events = sys.argv[sys.argv.index("--events") + 1] if "--events" in sys.argv else "busy"
caches = os.path.expanduser("~/Library/Caches/com.realallensong.asmo/")
notes = os.path.join(out, "notes"); os.makedirs(notes, exist_ok=True)
report, wrong = open(os.path.join(out, "report.txt"), "w"), []


def say(*words):
    line = " ".join(str(w) for w in words)
    print(line, flush=True); report.write(line + "\n"); report.flush()


def check(ok, what):
    say("PASS" if ok else "FAIL", what)
    if not ok: wrong.append(what)


def nav(command, settle=0.12):
    part = caches + "nav.tmp"
    with open(part, "w") as f: f.write(command)
    os.rename(part, caches + "asmo-nav.txt")
    started = time.time()
    while os.path.exists(caches + "asmo-nav.txt"):
        time.sleep(0.01)
        if time.time() - started > 20: say("the app is not answering:", command); sys.exit(2)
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
    if done.returncode: say("asmo", args, done.stdout, done.stderr)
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
    quit_app(); os.makedirs(caches, exist_ok=True)
    env = {"ASMO_TEST_STORE": "1", "ASMO_TEST_NOTES": notes, "ASMO_TEST_EVENTS": events}
    subprocess.run(["open", "-g", "-n", *sum((["--env", f"{k}={v}"] for k, v in env.items()), []), app,
                    "--args", "-AppleLanguages", f"({lang})"], check=True)
    for _ in range(100):
        if "tasks" in subprocess.run([cli, "--test", "today"], capture_output=True, text=True).stdout: break
        time.sleep(0.2)
    time.sleep(2.5)


def write(title, lines, start):
    """Lines written one after another with Return after each; the page must stay put while the caret is in view."""
    say(f"\n== {title}")
    nav("ed:" + start); time.sleep(0.4)
    before = place(); say("  start", before)
    for n, line in enumerate(lines):
        nav("ed:type:" + line, 0.05); typed = place()
        nav("ed:key:insertNewline:", 0); seen = [place()]
        for _ in range(8): time.sleep(0.08); seen.append(place())
        ys = [p["scrollY"] for p in seen]; carets = [p["caret"] for p in seen]
        say(f"  {n + 1} scrollY {typed['scrollY']} → {ys}  caret {typed['caret']} → {carets}  height {typed['height']} → {seen[-1]['height']}")
        fits = 0 <= typed["caret"] < typed["visible"] - 80
        moved = max(abs(y - typed["scrollY"]) for y in ys)
        if moved > 2 and seen[-1]["wheel"] != typed["wheel"]:
            say(f"  (line {n + 1}: someone scrolled over the window, not counted)"); continue
        check(not fits or moved <= 2, f"{title}: line {n + 1} keeps the page still (moved {moved})")
        check(0 <= carets[-1] <= seen[-1]["visible"], f"{title}: line {n + 1} leaves the caret in the window ({carets[-1]})")


def marks(name):
    """Every line that starts with a mark: which font and glyph each of its first characters is drawn with."""
    dump = ask("dump")
    with open(f"{out}/{name}.txt", "w") as f: f.write(dump)
    for mark in ("✦", "◆"):
        rows = ask("glyphs:" + mark).splitlines()
        say(f"\n== {mark} line, as drawn"); [say("  " + r) for r in rows[:8]]


def real(*args): return subprocess.run([keys, *map(str, args)], capture_output=True, text=True).stdout.strip()


def opens_on_today(title):
    """Every time the app opens, today is at the top with the goals above it, however much its calendars bring in."""
    for n in range(3):
        launch(); time.sleep(1); at = place(); say(f"\n== {title} {n + 1}", at)
        # 14 points of air, the goals (34), 16 more.
        check(abs(at.get("today", -999) - 64) <= 3, f"{title} {n + 1}: today is at the top, with the goals above it in view ({at.get('today')})")
    picture(title.replace(" ", "-"))


def elsewhere(title, start):
    """Items an agent adds to days above, to this day and below: the line being written stays where it is on screen."""
    nav("ed:" + start); time.sleep(0.5); before = place()
    for offset in (-5, 0, 3):
        asmo("add", "--json", text=json.dumps([{"title": f"外来 {offset}-{i}", "time": f"0{i + 1}:00", "day": str(today + datetime.timedelta(days=offset))} for i in range(4)]))
        time.sleep(1); after = place()
        say(f"\n== {title}, day {offset}", before, "→", after)
        check(abs(after["caret"] - before["caret"]) <= 2, f"{title}: the line being written stays put when day {offset} changes ({before['caret']} → {after['caret']})")


def follows(title):
    """Writing or moving past the window's edge brings the page along; a new window size leaves the line in place."""
    def seen(what):
        at = place(); check(0 <= at["caret"] <= at["visible"] - 10, f"{title}: {what}: the caret is in the window ({at['caret']} of {at['visible']})")
        return at
    anchor = f"锚点 {time.time():.0f}"; start = "caret:" + anchor
    asmo("add", "--json", text=json.dumps([{"title": anchor, "day": str(today + datetime.timedelta(days=1))}]))
    launch(); say(f"\n== {title}"); nav("ed:" + start, 0.4); nav("ed:type:!", 0.5); seen("writing tomorrow")
    for n in range(24): nav("ed:key:insertNewline:", 0); nav(f"ed:type:行 {n}", 0)
    time.sleep(1); seen("24 lines down")
    for _ in range(35): nav("ed:key:moveUp:", 0)
    seen("35 lines up")
    for _ in range(50): nav("ed:key:moveDown:", 0)
    seen("50 lines down"); nav("ed:key:pageDown:", 0.5); nav("ed:type:x", 0.5); seen("a page down, then writing")
    nav("ed:" + start, 0.3); nav("ed:type:?", 0.5); seen("back at the first line")
    for size in ("900|700", "1400|860", "756|800", "1300|860"):
        before = place(); nav("window:" + size, 1); after = place()
        fits = before["caret"] <= after["visible"] - 30  # else only in the window
        check(0 <= after["caret"] <= after["visible"] and (not fits or abs(after["caret"] - before["caret"]) <= 3), f"{title}: window {size}: the line stays where it is ({before['caret']} → {after['caret']})")


def by_hand(title, lines, start):
    """The same writing with real keys and a real click (test Macs only), watching the page after every Return."""
    say(f"\n== {title}")
    nav("ed:" + start); time.sleep(0.4)
    subprocess.run(["osascript", "-e", 'tell application id "com.realallensong.asmo" to activate']); time.sleep(1)
    at = place(); say("  start", at); real("click", at["x"], at["y"]); time.sleep(0.4); say("  clicked", place())
    for n, line in enumerate(lines):
        real("type", line); time.sleep(0.2); typed = place()
        if typed.get("marked") == "true": real("key", 49); time.sleep(0.3); typed = place()
        real("key", 36); seen = []
        for _ in range(14): seen.append(place()); time.sleep(0.07)
        if n in (0, len(lines) - 1): picture(f"{title}-{n + 1}")
        ys = [p["scrollY"] for p in seen]
        say(f"  {n + 1} {line} scrollY {typed['scrollY']} → {ys} caret {typed['caret']} → {[p['caret'] for p in seen]} height {typed['height']} → {seen[-1]['height']} focus {seen[-1]['focus']}")
        check(max(abs(y - typed["scrollY"]) for y in ys) <= 2 or typed["caret"] > typed["visible"] - 80, f"{title}: line {n + 1} keeps the page still")
    say(ask("dump").split("今天")[-1][:500])


keys = os.path.join(os.path.dirname(cli), "keys")
today = datetime.date.today()
subprocess.run(["defaults", "write", "com.realallensong.asmo", "whatsNewSeen.test", "99"])
subprocess.run(["defaults", "delete", "com.realallensong.asmo", "hiddenLines.1"], capture_output=True)  # what an earlier run took off
say("macOS", platform.mac_ver()[0], platform.machine(), "language", lang)
launch()
for offset in (0, 1):   # a clean start when run twice on one Mac
    day = str(today + datetime.timedelta(days=offset))
    ids = [t["id"] for t in json.loads(asmo("day", day) or "{}").get("tasks", [])]
    if ids: asmo("rm", *ids)
soon = today + datetime.timedelta(days=1)
asmo("date", "add", "外婆生日", "--on", soon.strftime("%m-%d"), "--kind", "birthday")
time.sleep(1)
picture("1-new"); marks("1-new"); say("\n", place())
if events == "busy": say("before writing:", {n: sum(n in l for l in ask("dump").split("\n")) for n in ("寒假", "圣诞假期", "租约", "夜车")})
heading = next((l for l in ask("dump").split("\n") if re.search(r"今天|Today", l)), "")
say("today's heading:", heading)

asmo("add", "第一件事", "--day", str(today)); time.sleep(1)
if os.environ.get("CI") and os.path.exists(keys):
    say(real("sources"))
    by_hand("real-keys", ["milk", "9am run", "call mom", "read"], "caret:第一件事")
    say(real("pinyin")); time.sleep(1)
    by_hand("pinyin", ["maicai", "kandianying", "dadianhua", "xiexin"], "caret:第一件事")
    say(real("abc"))
opens_on_today("opens")
write("new planner", ["买菜", "8点到10点 看电影", "取快递", "给妈妈打电话", "9am run", "看书"], "caret:第一件事")
time.sleep(1); picture("2-written"); marks("2-written")

elsewhere("agent", "caret:看书")
follows("follows")
def lines_of(name): return sum(name in l for l in ask("dump").split("\n"))
def settles(name, count):
    """How many lines have the name, once it is `count` or 8 s have passed (a deletion is saved a moment after)."""
    until = time.time() + 8
    while lines_of(name) != count and time.time() < until: time.sleep(0.3)
    return lines_of(name)
if events == "busy":
    for name, days in (("寒假", 9), ("圣诞假期", 5), ("租约", 40), ("夜车", 3)):
        check(lines_of(name) == days, f"an event lasting {days} days stays on each of them after writing ({name}: {lines_of(name)})")
    # One of its lines deleted takes the event off every day; undo brings every line back.
    nav("ed:line:寒假"); nav("ed:key:deleteBackward:"); gone = settles("寒假", 0)
    nav("ed:key:undo:"); time.sleep(3); back = settles("寒假", 9)
    check((gone, back) == (0, 9), f"an event lasting days is taken off and brought back whole ({gone}, then {back})")
if "--quick" in sys.argv:
    quit_app(); say(f"\n{len(wrong)} wrong"); [say(" -", w) for w in wrong]; sys.exit(1 if wrong else 0)
many = [{"title": f"事情 {d}-{i}", "day": str(today + datetime.timedelta(days=d))} for d in range(-40, 25) for i in range(5)]
asmo("add", "--json", text=json.dumps(many)); time.sleep(2); launch()
write("full planner", ["买牛奶", "下午3点到4点 开会", "写周报", "洗衣服"], "caret:事情 0-2")
picture("3-full")
write("full planner, two days down", ["甲", "乙", "晚上8点 丙", "丁"], "caret:事情 2-1")
picture("4-below"); marks("4-below")
quit_app()
say(f"\n{len(wrong)} wrong"); [say(" -", w) for w in wrong]
sys.exit(1 if wrong else 0)
