"""Builds the static Token Island site into website/public.

Run: python3 website/src/build.py
Every language gets /<code>/, /<code>/guide/, /<code>/faq/ and /<code>/llms.txt.
"""
import html
import json
import os
import shutil
import sys
from datetime import date

sys.path.insert(0, os.path.dirname(__file__))
from content import APP_STORE, CAPTIONS, CLAUDE_USAGE, LANGS, PRIVACY, SHORT  # noqa: E402

SITE = os.environ.get("SITE_URL", "https://token-island.vercel.app").rstrip("/")
SRC = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(os.path.dirname(SRC), "public")
TODAY = date.today().isoformat()
PAGES = ["home", "guide", "faq"]
BY_CODE = {l["code"]: l for l in LANGS}
EN = BY_CODE["en"]

AI_BOTS = ["GPTBot", "OAI-SearchBot", "ChatGPT-User", "ClaudeBot", "Claude-SearchBot",
           "Claude-User", "PerplexityBot", "Perplexity-User", "Google-Extended",
           "Googlebot", "Bingbot", "Applebot", "Applebot-Extended", "DuckAssistBot", "CCBot"]

e = html.escape


def path(code, page):
    return f"/{code}/" if page == "home" else f"/{code}/{page}/"


def url(p):
    return SITE + p


def alternates(page):
    if page == "claude-usage":
        out = [(BY_CODE[c]["hreflang"], url(path(c, page))) for c in CLAUDE_USAGE]
        out.append(("x-default", url(path("en", page))))
        return out
    out = [(l["hreflang"], url(path(l["code"], page))) for l in LANGS]
    out.append(("x-default", url("/") if page == "home" else url(path("en", page))))
    return out


IMG_DIR = os.path.join(SRC, "img")
SIZES = {}


def img_for(code, kind):
    """Localized screenshot path, falling back to English where the UI language matches."""
    names = [f"{code}_{kind}"]
    if code == "pt":  # no Portuguese UI captures; the app shows English there
        names.append(f"en_{kind}")
    if kind == "hero":
        names = ["hero_island"]
    for n in names:
        if os.path.exists(os.path.join(IMG_DIR, n + ".webp")):
            return "/img/" + n + ".webp"
    return None


def size(src):
    if src not in SIZES:
        from PIL import Image
        with Image.open(os.path.join(IMG_DIR, os.path.basename(src))) as im:
            SIZES[src] = im.size
    return SIZES[src]


def figure(l, kind, cls="shot", lazy=True):
    src = img_for(l["code"], kind)
    if not src:
        return ""
    w, h = size(src)
    cap = CAPTIONS[l["code"]][kind]
    return (f'<figure class="{cls}"><img src="{src}" alt="{e(cap)}" width="{w}" height="{h}"'
            f'{" loading=\"lazy\"" if lazy else ""}><figcaption>{e(cap)}</figcaption></figure>')


def shots(l):
    return [url(s) for s in (img_for(l["code"], k) for k in ("hero", "usage", "lock", "connect", "island")) if s]


def ld(obj):
    return '<script type="application/ld+json">' + json.dumps(obj, ensure_ascii=False, indent=1).replace("</", "<\\/") + "</script>"


def lead(l):
    """First sentence of the summary: the visible hero line and the JSON-LD description."""
    first = l["summary"].split("。")[0] + "。" if l["code"] in ("ja", "zh-hans", "zh-hant") else l["summary"].split(". ")[0].rstrip(".") + "."
    return first


def app_ld(l):
    return {
        "@context": "https://schema.org",
        "@type": "MobileApplication",
        "name": "Token Island",
        "operatingSystem": "iOS",
        "applicationCategory": "DeveloperApplication",
        "description": lead(l),
        "inLanguage": l["hreflang"],
        "url": url(path(l["code"], "home")),
        "image": url("/logo.png"),
        "screenshot": shots(l),
        "downloadUrl": APP_STORE,
        "installUrl": APP_STORE,
        "featureList": [f"{t}: {d}" for t, d in l["features"]],
        "offers": [
            {"@type": "Offer", "price": "0", "priceCurrency": "USD", "category": "free"},
            {"@type": "Offer", "name": "Token Island Pro (monthly)", "price": "2.99", "priceCurrency": "USD", "category": "subscription"},
            {"@type": "Offer", "name": "Token Island Pro (yearly)", "price": "26.99", "priceCurrency": "USD", "category": "subscription"},
        ],
    }


def faq_ld(l):
    return {
        "@context": "https://schema.org",
        "@type": "FAQPage",
        "inLanguage": l["hreflang"],
        "mainEntity": [
            {"@type": "Question", "name": q, "acceptedAnswer": {"@type": "Answer", "text": a}}
            for q, a in l["faq"]["qa"]
        ],
    }


def howto_ld(l):
    g = l["guide"]
    base = url(path(l["code"], "guide"))
    return {
        "@context": "https://schema.org",
        "@type": "HowTo",
        "name": g["h1"],
        "description": g["intro"],
        "inLanguage": l["hreflang"],
        "tool": [{"@type": "HowToTool", "name": "iPhone or iPad (iOS 17+)"}, {"@type": "HowToTool", "name": "Token Island"}],
        "step": [
            dict({"@type": "HowToStep", "position": i + 1, "name": n, "text": t, "url": f"{base}#step-{i + 1}"},
                 **({"image": url(STEP_IMG[i] and img_for(l["code"], STEP_IMG[i]) or "")} if STEP_IMG[i] and img_for(l["code"], STEP_IMG[i]) else {}))
            for i, (n, t) in enumerate(g["steps"])
        ],
    }


STEP_IMG = [None, "connect", "usage", "island", None, None]


def head(l, title, desc, canon, alts, extra=""):
    links = "\n".join(f'<link rel="alternate" hreflang="{h}" href="{u}">' for h, u in alts)
    return f"""<!doctype html>
<html lang="{l['html_lang']}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{e(title)}</title>
<meta name="description" content="{e(desc)}">
<link rel="canonical" href="{canon}">
{links}
<link rel="alternate" type="text/plain" title="llms.txt" href="{url('/' + l['code'] + '/llms.txt') if l['code'] != '_root' else url('/llms.txt')}">
<meta property="og:type" content="website">
<meta property="og:site_name" content="Token Island">
<meta property="og:title" content="{e(title)}">
<meta property="og:description" content="{e(desc)}">
<meta property="og:url" content="{canon}">
<meta property="og:image" content="{url('/logo.png')}">
<meta property="og:locale" content="{l['og_locale']}">
<meta name="twitter:card" content="summary">
<meta name="apple-itunes-app" content="app-id=6841005211">
<meta name="google-site-verification" content="CqoBouPRrHs6lD5gPs7FKiNoyuR9B-C1D3CweKGUwWw">
<meta name="google-site-verification" content="aI9nAbBjZm7q5N_nmH_pyh5VJZjgpDKRwRIl_nlo1kA">
<meta name="naver-site-verification" content="ad871e04c1c695a7ae34ec6a79ce25f6486d6139">
<link rel="icon" href="/logo.png">
<link rel="stylesheet" href="/style.css">
<script src="/motion.js" defer></script>
{extra}
</head>
<body>
"""


def header(l, current):
    n = l["nav"]
    items = [("home", n["home"]), ("guide", n["guide"]), ("faq", n["faq"])]
    nav = "".join(
        f'<a href="{path(l["code"], p)}"{" aria-current=\"page\"" if p == current else ""}>{e(t)}</a>' for p, t in items
    )
    return f"""<header class="top"><a class="brand" href="{path(l['code'], 'home')}"><img src="/logo.png" alt="" width="36" height="36">Token Island</a><nav>{nav}</nav></header>
<main>
"""


def footer(l, page):
    n = l["nav"]
    langs = " ".join(
        f'<a href="{path(x["code"], page)}" hreflang="{x["hreflang"]}" lang="{x["html_lang"]}"{" aria-current=\"true\"" if x is l else ""}>{e(x["label"])}</a>'
        for x in LANGS
    )
    return f"""</main>
<footer>
<p class="langs"><span>{e(n['langs'])}:</span> {langs}</p>
<p><a href="{APP_STORE}">{e(n['download'])}</a> · <a href="{PRIVACY}">{e(n['privacy'])}</a> · <a href="/{l['code']}/llms.txt">llms.txt</a></p>
<p class="small">{e(l['indep'])}</p>
</footer>
</body>
</html>
"""


def cta(l):
    return f'<p><a class="btn" href="{APP_STORE}">{e(l["nav"]["download"])}</a></p>'


SERVICE_COLORS = [("Claude", "#FF6B4A"), ("Gemini", "#4F7CFF"), ("Codex", "#1FB57A"), ("Grok", "#9B7BFF"), ("Cursor", "#F0509A")]


def img_tag(l, kind, lazy=True):
    src = img_for(l["code"], kind)
    if not src:
        return ""
    w, h = size(src)
    return f'<img src="{src}" alt="{e(CAPTIONS[l["code"]][kind])}" width="{w}" height="{h}"{" loading=\"lazy\"" if lazy else ""}>'


def home_page(l):
    h, sh, f = l["heads"], SHORT[l["code"]], l["features"]
    chips = "".join(f'<span class="chip" style="--c:{c}">{n}</span>' for n, c in SERVICE_COLORS)
    rows = [
        ("y", f[0][0], f[0][1], img_tag(l, "usage")),
        ("m", f[2][0], f[2][1], img_tag(l, "island") + img_tag(l, "lock")),
        ("b", sh["privacy"], l["privacy_note"], img_tag(l, "connect")),
    ]
    zig = "".join(
        f'<section class="row {c}"><div class="rowtext"><h2>{e(t)}</h2><p>{e(d)}</p></div><div class="rowimg">{im}</div></section>'
        for c, t, d, im in rows if im
    )
    tiles = "".join(f'<div class="tile t{i}"><h3>{e(f[k][0])}</h3><p>{e(f[k][1])}</p></div>' for i, k in enumerate((1, 3, 4, 5)))
    faq = "".join(f"<details><summary>{e(q)}</summary><p>{e(a)}</p></details>" for q, a in l["faq"]["qa"][:4])
    cu = CLAUDE_USAGE.get(l["code"])
    cu_link = f' · <a href="{path(l["code"], "claude-usage")}">{e(cu["h1"])} →</a>' if cu else ""
    body = f"""<section class="hero2"><div class="herotext"><h1>{e(l['home']['h1'])}</h1><p class="lead">{e(lead(l))}</p>{cta(l)}</div><div class="heroimg">{img_tag(l, "hero", lazy=False)}</div></section>
<section class="band"><p>{e(h['services'])}</p><div class="chips">{chips}</div></section>
{zig}
<section class="more"><h2>{e(sh['more'])}</h2><div class="tiles">{tiles}</div></section>
<section class="price"><div class="plan"><h3>{e(sh['free'])}</h3><p>{e(l['pricing'][0])}</p></div><div class="plan pro"><h3>Pro</h3><p>{e(l['pricing'][1])}</p><p class="small">{e(l['pricing'][2])}</p></div></section>
<section class="faqmini"><h2>{e(l['faq']['h1'])}</h2>{faq}<p><a href="{path(l['code'], 'faq')}">{e(sh['faq_more'])} →</a> · <a href="{path(l['code'], 'guide')}">{e(l['guide']['h1'])} →</a>{cu_link}</p></section>
<section class="final"><h2>Token Island</h2>{cta(l)}</section>
"""
    return head(l, l["home"]["title"], l["home"]["desc"], url(path(l["code"], "home")), alternates("home"), ld(app_ld(l))) + header(l, "home") + body + footer(l, "home")


def guide_page(l):
    g = l["guide"]
    steps = "".join(
        f'<li id="step-{i + 1}"><h2>{e(n)}</h2><p>{e(t)}</p>{figure(l, STEP_IMG[i]) if STEP_IMG[i] else ""}</li>'
        for i, (n, t) in enumerate(g["steps"])
    )
    body = f"""<section class="card"><h1>{e(g['h1'])}</h1><p class="lead">{e(g['intro'])}</p></section>
<ol class="steps">{steps}</ol>
<section class="card">{cta(l)}<p><a href="{path(l['code'], 'faq')}">{e(l['faq']['h1'])}</a></p></section>
"""
    return head(l, g["title"], g["desc"], url(path(l["code"], "guide")), alternates("guide"), ld(howto_ld(l))) + header(l, "guide") + body + footer(l, "guide")


def faq_page(l):
    f = l["faq"]
    qa = '<section class="faqmini">' + "".join(f"<details open><summary>{e(q)}</summary><p>{e(a)}</p></details>" for q, a in f["qa"]) + "</section>"
    body = f"""<section class="card"><h1>{e(f['h1'])}</h1><p class="lead">{e(l['summary'])}</p></section>
{qa}
<section class="card">{cta(l)}<p><a href="{path(l['code'], 'guide')}">{e(l['guide']['h1'])}</a></p></section>
"""
    return head(l, f["title"], f["desc"], url(path(l["code"], "faq")), alternates("faq"), ld(faq_ld(l))) + header(l, "faq") + body + footer(l, "faq")


def claude_usage_page(l):
    c = CLAUDE_USAGE[l["code"]]
    secs = "".join(f'<section class="card"><h2>{e(t)}</h2><p>{e(d)}</p></section>' for t, d in c["sections"])
    body = f"""<section class="card"><h1>{e(c['h1'])}</h1><p class="lead">{e(c['intro'])}</p></section>
{secs}
<section class="card">{cta(l)}<p><a href="{path(l['code'], 'guide')}">{e(l['guide']['h1'])}</a> · <a href="{path(l['code'], 'faq')}">{e(l['faq']['h1'])}</a></p></section>
"""
    return head(l, c["title"], c["desc"], url(path(l["code"], "claude-usage")), alternates("claude-usage")) + header(l, "claude-usage") + body + footer(l, "home")


def root_page():
    l = dict(EN, code="_root")
    langs = "".join(
        f'<li><a href="{path(x["code"], "home")}" hreflang="{x["hreflang"]}" lang="{x["html_lang"]}">{e(x["label"])}</a> <span lang="{x["html_lang"]}">{e(x["home"]["h1"])}</span></li>'
        for x in LANGS
    )
    body = f"""<section class="hero card"><div class="herotext"><h1>Token Island</h1><p class="lead">{e(EN['summary'])}</p>{cta(EN)}</div>{figure(EN, "hero", "heroimg", lazy=False)}</section>
<section class="card"><h2>{e(EN['nav']['langs'])}</h2><ul class="langlist">{langs}</ul></section>
"""
    site_ld = {"@context": "https://schema.org", "@type": "WebSite", "name": "Token Island", "url": url("/"),
               "inLanguage": [x["hreflang"] for x in LANGS]}
    return (head(l, EN["home"]["root_title"], EN["home"]["desc"], url("/"), alternates("home"), ld(site_ld) + ld(app_ld(EN)))
            + f'<header class="top"><a class="brand" href="/"><img src="/logo.png" alt="" width="36" height="36">Token Island</a></header>\n<main>\n'
            + body + footer(EN, "home"))


def llms(l, root=False):
    h = l["heads"]
    c = l["code"]
    lines = [
        "# Token Island", "",
        f"> {l['summary']}", "",
        f"## {h['what']}", "", l["what"], "", l["privacy_note"], "",
        f"## {h['who']}", "", *[f"- {x}" for x in l["who"]], "",
        f"## {h['features']}", "", *[f"- {t}: {d}" for t, d in l["features"]],
        f"- {h['services']}: {l['services_text']}", *[f"- {x}" for x in l["pricing"]], "",
        f"## {h['guide']}", "",
        f"- [{l['home']['h1']}]({url(path(c, 'home'))}): {l['summary']}",
        f"- [{l['guide']['h1']}]({url(path(c, 'guide'))}): {l['guide']['line']}",
        f"- [{l['faq']['h1']}]({url(path(c, 'faq'))}): {l['faq']['line']}",
        *([f"- [{CLAUDE_USAGE[c]['h1']}]({url(path(c, 'claude-usage'))}): {CLAUDE_USAGE[c]['intro']}"] if c in CLAUDE_USAGE else []),
        f"- [{l['nav']['privacy']}]({PRIVACY})", "",
        f"## {h['download']}", "",
        f"- [{l['nav']['download'] if c in CLAUDE_USAGE else 'App Store'}]({APP_STORE})", "",
        l["indep"], "",
        *([f"{l['faq']['qa'][-1][0]} {l['faq']['qa'][-1][1]}", ""] if c in CLAUDE_USAGE else []),
    ]
    if root:
        lines += ["## Other languages", ""] + [
            f"- [{x['label']}]({url('/' + x['code'] + '/llms.txt')})" for x in LANGS if x["code"] != "en"
        ] + [""]
    return "\n".join(lines)


def sitemap():
    out = ['<?xml version="1.0" encoding="UTF-8"?>',
           '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:xhtml="http://www.w3.org/1999/xhtml">']

    def entry(loc, page):
        alts = "".join(f'<xhtml:link rel="alternate" hreflang="{h}" href="{u}"/>' for h, u in alternates(page))
        out.append(f"<url><loc>{loc}</loc><lastmod>{TODAY}</lastmod>{alts}</url>")

    entry(url("/"), "home")
    for p in PAGES:
        for l in LANGS:
            entry(url(path(l["code"], p)), p)
    for c in CLAUDE_USAGE:
        entry(url(path(c, "claude-usage")), "claude-usage")
    out.append("</urlset>")
    return "\n".join(out) + "\n"


def robots():
    lines = ["# AI search and answer engines are welcome.", ""]
    for b in AI_BOTS:
        lines += [f"User-agent: {b}", "Allow: /", ""]
    lines += ["User-agent: *", "Allow: /", "", f"Sitemap: {url('/sitemap.xml')}", ""]
    return "\n".join(lines)


def write(rel, text):
    p = os.path.join(OUT, rel.lstrip("/"))
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w", encoding="utf-8") as f:
        f.write(text)


def main():
    if os.path.isdir(OUT):
        shutil.rmtree(OUT)
    os.makedirs(OUT)
    shutil.copy(os.path.join(SRC, "style.css"), OUT)
    shutil.copy(os.path.join(SRC, "motion.js"), OUT)
    shutil.copy(os.path.join(SRC, "googleb4fe68cf170b294a.html"), OUT)  # Search Console ownership, keep
    shutil.copytree(IMG_DIR, os.path.join(OUT, "img"))
    shutil.copy(os.path.join(SRC, "3b05237025fdd599e46e6c44b1114084.txt"), OUT)  # IndexNow key, keep
    shutil.copy(os.path.join(SRC, "logo.png"), OUT)
    shutil.copy(os.path.join(SRC, "vercel.json"), OUT)
    write("index.html", root_page())
    write("llms.txt", llms(EN, root=True))
    for l in LANGS:
        c = l["code"]
        write(f"{c}/index.html", home_page(l))
        write(f"{c}/guide/index.html", guide_page(l))
        write(f"{c}/faq/index.html", faq_page(l))
        write(f"{c}/llms.txt", llms(l))
        if c in CLAUDE_USAGE:
            write(f"{c}/claude-usage/index.html", claude_usage_page(l))
    write("sitemap.xml", sitemap())
    write("robots.txt", robots())
    print("built", OUT, "for", SITE)


if __name__ == "__main__":
    main()
