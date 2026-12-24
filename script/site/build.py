#!/usr/bin/env python3
"""Builds the generated parts of asmo.entropinia.com inside docs/.

    python3 script/site/build.py          write the pages
    python3 script/site/build.py --check  fail if docs/ is not what this script would write

- docs/zh/index.html: the home page in Chinese as plain HTML, from the words in docs/index.html's own script,
  because crawlers that don't run scripts only ever saw the English page.
- the comparison guides in guides.py, both guide lists, the FAQ data on both home pages, llms.txt's guide list
  and sitemap.xml.
"""
import html, json, re, sys
from pathlib import Path
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).parent))
from guides import GUIDES, FIRST

ROOT = Path(__file__).resolve().parents[2]
DOCS = ROOT / "docs"
SITE = "https://asmo.entropinia.com"
DL = "https://github.com/realAllenSong/ASMO/releases/latest"
out: dict[Path, str] = {}

W = {
 "en": dict(lang="en", guides="Guides", download="Download", updated="Updated", faq="FAQ", sources="Sources", more="More guides",
   cta="Try ASMO for free", need="Apple silicon Mac, macOS 15 or later. No account, no server, no subscription.", btn="Download for macOS",
   base="/guides/", home="/", lead="Plain answers about planning with ASMO and coding agents.", ititle="Guides | ASMO", other="中文指南"),
 "zh": dict(lang="zh-CN", guides="指南", download="下载", updated="更新于", faq="常见问题", sources="资料来源", more="相关指南",
   cta="免费试试逐日", need="需要 Apple 芯片的 Mac 和 macOS 15 或更高版本。不用注册，没有服务器，不用订阅。", btn="下载 macOS 版",
   base="/zh/guides/", home="/zh/", lead="关于用逐日和编程 agent 安排日程的直接回答。", ititle="指南 | 逐日 ASMO", other="English"),
}

def esc(s): return html.escape(s, quote=True)
def plain(s): return html.unescape(re.sub(r"<[^>]+>", "", s))
def ld(data): return '<script type="application/ld+json">' + json.dumps(data, ensure_ascii=False).replace("</", "<\\/") + "</script>"

def listing(lang):
    """Every guide of a language as (path, title, blurb), newest topics first."""
    new = [(W[lang]["base"] + g["slug"] + "/", g["h1"], g["blurb"]) for g in GUIDES if g["lang"] == lang]
    old = [(W[lang]["base"] + (f["zh_slug"] if lang == "zh" else f["slug"]) + "/", *f[lang]) for f in FIRST]
    return new + old

def alternates(en, zh):
    return "\n".join(f'<link rel="alternate" hreflang="{h}" href="{SITE}{u}" />' for h, u in (("en", en), ("zh-CN", zh), ("x-default", en)))

def guide(g):
    w = W[g["lang"]]; path = w["base"] + g["slug"] + "/"; url = SITE + path
    pair = alternates("/guides/" + g["slug"] + "/", "/zh/guides/" + g["slug"] + "/")
    other = W["zh" if g["lang"] == "en" else "en"]
    data = {"@context": "https://schema.org", "@graph": [
        {"@type": "Article", "headline": g["h1"], "description": g["desc"], "inLanguage": w["lang"], "datePublished": g.get("published", g["updated"]),
         "dateModified": g["updated"], "author": {"@type": "Person", "name": "realAllenSong", "url": "https://github.com/realAllenSong"},
         "mainEntityOfPage": url, "image": SITE + "/assets/og.png",
         "about": {"@type": "SoftwareApplication", "name": "ASMO", "alternateName": "逐日", "operatingSystem": "macOS", "applicationCategory": "ProductivityApplication",
                   "url": SITE + "/", "offers": {"@type": "Offer", "price": "0", "priceCurrency": "USD"}},
         "publisher": {"@type": "Organization", "name": "ASMO", "url": SITE + "/"}},
        {"@type": "FAQPage", "mainEntity": [{"@type": "Question", "name": q, "acceptedAnswer": {"@type": "Answer", "text": plain(a)}} for q, a in g["faq"]]},
        {"@type": "BreadcrumbList", "itemListElement": [
            {"@type": "ListItem", "position": 1, "name": "ASMO", "item": SITE + w["home"]},
            {"@type": "ListItem", "position": 2, "name": w["guides"], "item": SITE + w["base"]},
            {"@type": "ListItem", "position": 3, "name": g["h1"], "item": url}]}]}
    me = 1 if g["head"][1] in ("ASMO", "逐日") else None      # ASMO as a column; otherwise it is the first row
    def row(cells, first):
        tds = []
        for i, c in enumerate(cells):
            mine = ' class="me"' if (me == i or (me is None and first)) else ""
            tds.append(f'<th scope="row"{mine}>{c}</th>' if i == 0 else f"<td{mine}>{c}</td>")
        return "<tr>" + "".join(tds) + "</tr>"
    head = "".join(f'<th scope="col"{" class=" + chr(34) + "me" + chr(34) if me == i else ""}>{c}</th>' for i, c in enumerate(g["head"]))
    table = f'<div class="tbl"><table><thead><tr>{head}</tr></thead><tbody>' + "".join(row(r, i == 0) for i, r in enumerate(g["rows"])) + "</tbody></table></div>"
    faq = "".join(f"<details><summary>{esc(q)}</summary><p>{a}</p></details>" for q, a in g["faq"])
    more = " · ".join(f'<a href="{p}">{esc(t)}</a>' for p, t, _ in listing(g["lang"]) if p != path)
    src = "".join(f'<li><a href="{esc(u)}" rel="noopener">{esc(t)}</a></li>' for u, t in g["sources"])
    out[DOCS / path.strip("/") / "index.html"] = f"""<!DOCTYPE html>
<html lang="{w['lang']}">
<head>
<meta charset="UTF-8" />
<meta name="viewport" content="width=device-width, initial-scale=1.0" />
<title>{esc(g['title'])}</title>
<meta name="description" content="{esc(g['desc'])}" />
<link rel="canonical" href="{url}" />
{pair}
<meta name="robots" content="index, follow, max-snippet:-1, max-image-preview:large" />
<meta property="og:type" content="article" />
<meta property="og:url" content="{url}" />
<meta property="og:title" content="{esc(g['title'])}" />
<meta property="og:description" content="{esc(g['desc'])}" />
<meta property="og:image" content="{SITE}/assets/og.png" />
<meta name="twitter:card" content="summary_large_image" />
<link rel="icon" href="/assets/icon.png" />
<link rel="stylesheet" href="/assets/guide.css" />
{ld(data)}
</head>
<body>
<header class="top"><a class="brand" href="{w['home']}"><img src="/assets/icon.png" alt="" width="22" height="22" />ASMO</a><nav><a href="{w['base']}">{w['guides']}</a><a href="{other['base']}{g['slug']}/" hreflang="{other['lang']}">{'中文' if g['lang'] == 'en' else 'English'}</a><a href="{DL}" rel="noopener" data-dl>{w['download']}</a></nav></header>
<main>
<div class="kicker">{esc(g['kicker'])}</div>
<h1>{esc(g['h1'])}</h1>
<div class="meta">{w['updated']} <time datetime="{g['updated']}">{g['updated']}</time></div>
<div class="answer">{g['answer']}</div>
{table}
{g['body'].strip()}
<section class="faq"><h2>{w['faq']}</h2>{faq}</section>
<div class="cta"><strong>{w['cta']}</strong><p>{w['need']}</p><a class="btn" href="{DL}" rel="noopener" data-dl>{w['btn']}</a></div>
<p class="more">{w['more']}{'：' if g['lang'] == 'zh' else ': '}{more}</p>
<section class="src"><h2>{w['sources']}</h2><ol>{src}</ol></section>
</main>
<footer><a href="{w['home']}">ASMO</a> · <a href="https://github.com/realAllenSong/ASMO" rel="noopener">GitHub</a></footer>
<script src="/assets/dl.js" defer></script>
</body>
</html>
"""

def index(lang):
    w = W[lang]; other = W["zh" if lang == "en" else "en"]; url = SITE + w["base"]
    items = "".join(f'<li><a href="{p}"><strong>{esc(t)}</strong></a><br />{esc(b)}</li>' for p, t, b in listing(lang))
    out[DOCS / w["base"].strip("/") / "index.html"] = f"""<!DOCTYPE html>
<html lang="{w['lang']}">
<head>
<meta charset="UTF-8" />
<meta name="viewport" content="width=device-width, initial-scale=1.0" />
<title>{w['ititle']}</title>
<meta name="description" content="{w['lead']}" />
<link rel="canonical" href="{url}" />
{alternates('/guides/', '/zh/guides/')}
<link rel="icon" href="/assets/icon.png" />
<link rel="stylesheet" href="/assets/guide.css" />
</head>
<body><header class="top"><a class="brand" href="{w['home']}"><img src="/assets/icon.png" alt="" width="22" height="22" />ASMO</a><nav><a href="{other['base']}" hreflang="{other['lang']}">{w['other']}</a></nav></header>
<main><h1>{w['guides']}</h1><p>{w['lead']}</p><ul>{items}</ul></main>
<footer><a href="{w['home']}">ASMO</a> · <a href="https://github.com/realAllenSong/ASMO" rel="noopener">GitHub</a></footer></body></html>
"""

def between(text, start, end, new):
    a = text.index(start); b = text.index(end, a)
    return text[:a] + start + new + text[b:]

def app(lang):
    d = {"en": "A free, open-source planner for macOS, written like a document, that syncs both ways with Apple Calendar and Reminders and that coding agents can read and change through the asmo command line and an MCP server.",
         "zh": "免费开源的 macOS 计划本，像写文档一样写每一天，和苹果日历、提醒事项双向同步，coding agent 可以通过 asmo 命令行和 MCP 读写。"}[lang]
    feats = {"en": ["A page for every day in one document", "Two-way sync with Apple Calendar and Reminders, one reminder per to-do", "Reads times as they are written, in Chinese and English", "Markdown notes; opens an Obsidian vault",
                    "Command line and MCP server for Claude Code, Codex and Claude", "Undo for changes made by agents", "Chinese lunar dates, each in its own time zone", "Backup beside the notes; restore on a new Mac", "Updates that go back by themselves when the new version fails to open"],
             "zh": ["每天一页，连成一份文档", "和苹果日历、提醒事项双向同步，每件事只有一条提醒", "中文、英文写的时间都认得", "Markdown 笔记，直接打开 Obsidian 库",
                    "命令行和 MCP，Claude Code、Codex、Claude 都能用", "agent 的修改可以撤回", "农历日子，按各自的时区", "日程备份在笔记旁边，换 Mac 能恢复", "新版本打不开时自动退回旧版本"]}[lang]
    return {"@type": "SoftwareApplication", "@id": SITE + "/#app", "name": "ASMO (逐日)", "alternateName": ["ASMO", "逐日"], "operatingSystem": "macOS 15 or later", "applicationCategory": "ProductivityApplication",
            "description": d, "featureList": feats, "url": SITE + "/", "image": SITE + "/assets/og.png", "screenshot": SITE + "/assets/document.png", "downloadUrl": DL,
            "license": "https://www.gnu.org/licenses/agpl-3.0.html", "isAccessibleForFree": True, "inLanguage": ["en", "zh-CN"],
            "offers": {"@type": "Offer", "price": "0", "priceCurrency": "USD"},
            "author": {"@type": "Person", "name": "realAllenSong", "url": "https://github.com/realAllenSong"}, "sameAs": ["https://github.com/realAllenSong/ASMO"]}

def home():
    page = (DOCS / "index.html").read_text()
    zh = {k: json.loads('"' + v + '"') for k, v in re.findall(r'"([a-z]+\.[A-Za-z0-9]+)":\s*"((?:[^"\\]|\\.)*)"', page[page.index("var ZH = {"):page.index("var EN = {}")])}
    keyed = re.compile(r'(<(\w+)[^>]*\sdata-i18n="([^"]+)"[^>]*>)(.*?)(</\2>)', re.S)
    en = {m[3]: m[4] for m in keyed.finditer(page)}
    missing = sorted(set(en) - set(zh))
    if missing: sys.exit("no Chinese for: " + ", ".join(missing))
    asked = re.findall(r'data-i18n="(fq\.q\d)"', page)
    def graph(lang, words):
        faq = [{"@type": "Question", "name": plain(words[q]), "acceptedAnswer": {"@type": "Answer", "text": plain(words[q.replace(".q", ".a")])}} for q in asked]
        return json.dumps({"@context": "https://schema.org", "@graph": [app(lang), {"@type": "FAQPage", "inLanguage": W[lang]["lang"], "mainEntity": faq}]}, ensure_ascii=False, indent=2).replace("</", "<\\/")
    mark, stop = '<script type="application/ld+json">\n', "\n  </script>"
    alt = "\n  ".join(alternates("/", "/zh/").split("\n"))
    page = re.sub(r'(  <link rel="canonical" href="[^"]*" />\n)(?:  <link rel="alternate"[^\n]*\n)*', lambda m: m[1] + "  " + alt + "\n", page, count=1)
    page = between(page, mark, stop, graph("en", en))
    out[DOCS / "index.html"] = page

    z = keyed.sub(lambda m: m[1] + zh[m[3]] + m[5], page)
    z = between(z, mark, stop, graph("zh", zh))
    title = "逐日 ASMO：像写文档一样用的 Mac 计划本，agent 也能用"
    desc = "逐日（ASMO）是免费开源的 macOS 计划本，像写文档一样写每一天，待办和苹果日历、提醒事项双向同步。Claude Code、Codex 等 agent 可以通过命令行和 MCP 读写。不用注册，没有自己的服务器，应用里不运行模型。"
    for a, b in [('<html lang="en">', '<html lang="zh-CN">'), (f'<link rel="canonical" href="{SITE}/" />', f'<link rel="canonical" href="{SITE}/zh/" />'),
                 (f'property="og:url" content="{SITE}/"', f'property="og:url" content="{SITE}/zh/"'), ('property="og:locale" content="en_US"', 'property="og:locale" content="zh_CN"'),
                 ('property="og:locale:alternate" content="zh_CN"', 'property="og:locale:alternate" content="en_US"'), ('href="guides/"', 'href="/zh/guides/"'),
                 ('data-lang="en" aria-pressed="true"', 'data-lang="en" aria-pressed="false"'), ('data-lang="zh" aria-pressed="false"', 'data-lang="zh" aria-pressed="true"'),
                 ('href="/zh/" hreflang="zh-CN">中文</a>', 'href="/?lang=en" hreflang="en">English</a>'),
                 ("A note with a callout, a table, formulas and a mermaid diagram drawn in place, its contents beside the text", "一篇笔记：提示框、表格、公式和 mermaid 图就地画出来，旁边是目录"),
                 ("ASMO's document: today's items with times and repeat tags, then a page of notes with a checklist and a diagram", "逐日的长文档：今天的事项带时间和重复标记，下面是一页笔记，有清单和图"),
                 ("The notes' home page: a search box for notes and days, the notes to go on with, a few lines from older notes, and every folder", "笔记首页：搜笔记和日程的搜索框、接着写的笔记、以前写过的几句话，还有每个文件夹"),
                 ("An agent conversation on the left; on the right ASMO's document updates as the agent adds a run, a call and a page of questions", "左边是和 agent 的对话；右边逐日的文档随着 agent 添加跑步、通话和一页问题而更新"),
                 ('aria-label="Footer"', 'aria-label="页脚"'), ('aria-label="Sections"', 'aria-label="本页内容"')]:
        if a not in z: sys.exit("home page changed, not found: " + a)
        z = z.replace(a, b)
    z = re.sub(r"<title>.*?</title>", f"<title>{title}</title>", z, count=1)
    z = re.sub(r'(<meta (?:name="description"|property="og:description"|name="twitter:description") content=")[^"]*', lambda m: m[1] + desc, z)
    z = re.sub(r'(<meta (?:property="og:title"|name="twitter:title") content=")[^"]*', lambda m: m[1] + title, z)
    z = re.sub(r'((?:src|href|poster)=")assets/', r"\1/assets/", z)
    z, sent = re.subn(r"  <script>\n    /\* One address per language.*?</script>\n", "", z, flags=re.S)
    if sent != 1: sys.exit("home page changed: the script that opens /zh/ is gone")
    a = z.index("  <script>\n    (function () {\n      \"use strict\";\n\n      var ZH"); b = z.index("</script>", a) + len("</script>")
    z = z[:a] + """  <script>
    // This page is Chinese as written. EN goes to the English one, and the choice is remembered there.
    document.querySelector('.lang [data-lang="en"]').addEventListener("click", function () {
      var at = "";
      document.querySelectorAll("nav a[href^='#']").forEach(function (a) {
        var s = document.querySelector(a.getAttribute("href"));
        if (s && s.getBoundingClientRect().top < innerHeight / 2) at = a.getAttribute("href");
      });
      try { localStorage.setItem("asmo-lang", "en"); } catch (e) {}
      location.href = "/?lang=en" + at;
    });
  </script>""" + z[b:]
    out[DOCS / "zh/index.html"] = z.replace("<!DOCTYPE html>\n", "<!DOCTYPE html>\n<!-- Written by script/site/build.py from docs/index.html. Edit that one. -->\n", 1)

def llms():
    text = (DOCS / "llms.txt").read_text()
    lines = [f"- [{t}]({SITE}{p}): {b}" for p, t, b in listing("en")] + [f"- [{t}]({SITE}{p}) (Chinese): {b}" for p, t, b in listing("zh")]
    out[DOCS / "llms.txt"] = text[:text.index("## Guides\n")] + "## Guides\n\n" + "\n".join(lines) + "\n"

def sitemap():
    dates = {W[g["lang"]]["base"] + g["slug"] + "/": g["updated"] for g in GUIDES}
    newest = max(dates.values())
    for lang in W:
        dates[W[lang]["base"]] = dates[W[lang]["home"]] = newest
        for p, _, _ in listing(lang):
            if p not in dates:
                dates[p] = re.search(r'"dateModified": "([\d-]+)"', (DOCS / p.strip("/") / "index.html").read_text())[1]
    body = "".join(f"  <url><loc>{SITE}{p}</loc><lastmod>{d}</lastmod></url>\n" for p, d in sorted(dates.items(), key=lambda x: (x[0].count("/"), x[0])))
    out[DOCS / "sitemap.xml"] = '<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n' + body + "</urlset>\n"

for g in GUIDES: guide(g)
for lang in W: index(lang)
home(); llms(); sitemap()
stale = [p for p, t in out.items() if not p.exists() or p.read_text() != t]
if "--check" in sys.argv:
    print("\n".join("out of date: " + str(p.relative_to(ROOT)) for p in stale) or f"site: {len(out)} files up to date")
    sys.exit(bool(stale))
for p in stale:
    p.parent.mkdir(parents=True, exist_ok=True); p.write_text(out[p])
print(f"site: wrote {len(stale)} of {len(out)} files")
