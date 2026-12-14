#!/usr/bin/env python3
"""Mock tests: the app's page script against a fake Soulection page and a fake player.

Loads FavoritesScript (from its Swift file) into a real browser (Chrome) on a fake episode
page, with a fake player that plays a short show (five 6-second songs), and checks:
- the script loads without errors
- Play next: the queued song plays when the current one ends, then the show picks up
  again where it was
- Repeat one (a show playing on its own): the song starts over at its end
- Repeat all: the show starts over at its end
- a message that waits for an answer has a close X that closes it

Usage: python3 scripts/mock-test.py   (needs `pip install playwright` and Google Chrome)
Exits 1 on any failure, with GitHub error annotations, so the build stops.
"""
import json
import os
import re
import sys

from playwright.sync_api import sync_playwright

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SWIFT = os.path.join(ROOT, "Sources", "SoulectionRadio", "FavoritesScript.swift")

# Sample values for the Swift interpolations (Theme.CSS.*) in the script.
SAMPLE = {
    "bg": "rgb(26,26,26)", "text": "rgb(230,230,230)", "muted": "rgb(150,150,150)",
    "border": "rgb(60,60,60)", "accent": "rgb(255,255,255)", "progress": "rgb(234,88,12)",
    "track": "rgb(80,80,80)", "link": "rgb(120,170,255)", "siteLink": "rgb(80,140,255)",
    "font": "system-ui", "glassRadius": "18px",
}


def page_script():
    src = open(SWIFT, encoding="utf-8").read()
    m = re.search(r'static let source = #"""\n(.*?)\n\s*"""#', src, re.S)
    if not m:
        sys.exit("::error file=%s::couldn't find FavoritesScript.source" % SWIFT)
    js = m.group(1)
    js = re.sub(r"\\#\(Theme\.CSS\.(\w+)\)", lambda x: SAMPLE.get(x.group(1), "#888"), js)
    return js


TRACKS = [
    {"start": 0, "artist": "VO - Joe Kay", "title": ""},
    {"start": 6, "artist": "Sango", "title": "Hours"},
    {"start": 12, "artist": "Esta", "title": "Again"},
    {"start": 18, "artist": "Kaytranada", "title": "Glowed"},
    {"start": 24, "artist": "Chloe & Timbaland", "title": "Belong to You"},
]

FAKE_PAGE = """<!doctype html><html><head><meta name=viewport content="width=390"></head><body>
<main>
  <div id="episode-card-header"><img src="/cover.jpg"><h1>Soulection Radio Show #754</h1></div>
  <div class="tracklist">%s</div>
</main>
<div class="fixed bottom-0 left-0 right-0" id="mini"><img src="/cover.jpg"><span>Show #754</span><input type="range"></div>
<script>document.querySelector('main')['__reactFiber$test'] = {};</script>
</body></html>""" % "".join(
    '<div class="col-span-full grid"><button>play</button><span>00:%02d</span>'
    '<span><a href="/artists/a%d">%s</a></span><span>%s</span></div>'
    % (t["start"], i, t["artist"], ('<a href="/songs/s%d">%s</a>' % (i, t["title"])) if t["title"] else "")
    for i, t in enumerate(TRACKS)
)

FAKE_PLAYER = """
(function () {
  var TRACKS = %s;
  var f = window.__fake = { t: 4, paused: false, dur: %s, seeks: [], plays: 0, messages: [] };
  function index(t) { var i = -1; TRACKS.forEach(function (x, j) { if (x.start <= t + 0.01) i = j; }); return i; }
  function state() {
    return { number: '754', show: 'Show #754 | Soulection Radio', episodeURL: '/episodes/abc', t: f.t, duration: f.dur,
      paused: f.paused, tracks: TRACKS, index: index(f.t), cover: '/cover.jpg' };
  }
  function emit() { window.dispatchEvent(new CustomEvent('soulection-nowplaying', { detail: state() })); }
  var api = {
    state: state,
    seek: function (t) { f.seeks.push(Math.round(t * 10) / 10); f.t = t; },
    play: function () { f.plays++; f.paused = false; },
    pause: function () { f.paused = true; },
    toggle: function () { f.paused = !f.paused; }
  };
  window.__soulectionNowPlaying = new Proxy(api, { get: function (o, k) { return k in o ? o[k] : function () {}; } });
  window.webkit = { messageHandlers: new Proxy({}, { get: function (o, name) {
    return { postMessage: function (m) { f.messages.push([name, m]); } }; } }) };
  setInterval(function () {
    if (!f.paused) f.t = Math.min(f.dur, f.t + 0.1);
    if (f.t >= f.dur) f.paused = true;
    emit();
  }, 100);
})();
"""

failures = []


def check(name, ok, detail=""):
    print(("PASS " if ok else "FAIL ") + name + (("  (" + detail + ")") if detail else ""))
    if not ok:
        failures.append(name)
        print("::error file=scripts/mock-test.py::%s %s" % (name, detail))


def open_page(browser, dur=60, storage=None):
    ctx = browser.new_context(viewport={"width": 390, "height": 844})
    page = ctx.new_page()
    errors = []
    page.on("pageerror", lambda e: errors.append(str(e)))
    page.route("https://radio.soulection.com/**", lambda r: r.fulfill(
        status=200, content_type="text/html" if not r.request.url.endswith(".jpg") else "image/jpeg",
        body=FAKE_PAGE if not r.request.url.endswith(".jpg") else b""))
    init = ""
    for k, v in (storage or {}).items():
        init += "try{localStorage.setItem(%s,%s)}catch(e){}\n" % (json.dumps(k), json.dumps(v))
    page.add_init_script(init + FAKE_PLAYER % (json.dumps(TRACKS), dur))
    page.add_init_script(SCRIPT)
    page.goto("https://radio.soulection.com/episodes/abc")
    page.wait_for_timeout(800)
    return ctx, page, errors


def seeks(page):
    return page.evaluate("window.__fake.seeks")


def wait_seek(page, want, timeout_ms, last=False):
    # Polls instead of a fixed wait: build machines can be slow.
    waited = 0
    while waited < timeout_ms:
        s = seeks(page)
        if (s[-1:] == [want]) if last else (want in s):
            return s
        page.wait_for_timeout(250)
        waited += 250
    return seeks(page)


SCRIPT = page_script()

with sync_playwright() as p:
    exe = os.environ.get("CHROME") or next((c for c in [
        "/usr/bin/google-chrome", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"] if os.path.exists(c)), None)
    browser = p.chromium.launch(executable_path=exe, args=["--no-sandbox"]) if exe else p.chromium.launch()

    # Loads cleanly, and its API is there.
    ctx, page, errors = open_page(browser)
    check("script loads without errors", not errors, "; ".join(errors[:3]))
    check("page API present", page.evaluate("!!(window.__soulectionFavorites && window.__soulectionFavorites.playNext)"))

    # Play next: "Belong to You" (24s) queued while "Hours" (6-12s) plays.
    page.evaluate("window.__fake.t = 8; window.__fake.seeks = []")
    page.evaluate("""window.__soulectionFavorites.playNext({song:'Belong to You', artist:'Chloe & Timbaland',
        show:'Show #754', cover:'/cover.jpg', path:'/episodes/abc', start:24, end:30})""")
    s = wait_seek(page, 24, 15000)  # "Hours" ends at 12
    check("Play next: queued song plays when the current one ends", 24 in s, "seeks %s" % s)
    s = wait_seek(page, 12, 15000, last=True)  # the queued song ends at 30
    check("Play next: then the show picks up where it was", s[-1:] == [12], "seeks %s" % s)
    check("Play next: no errors", not errors, "; ".join(errors[:3]))
    ctx.close()

    # Repeat one, a show on its own: "Hours" (6-12s) starts over at its end.
    ctx, page, errors = open_page(browser, storage={"sr-repeat": "one"})
    page.evaluate("window.__fake.t = 9; window.__fake.seeks = []")
    s = wait_seek(page, 6, 15000)
    check("Repeat one: the song starts over", 6 in s, "seeks %s" % s)
    check("Repeat one: no errors", not errors, "; ".join(errors[:3]))
    ctx.close()

    # Repeat all: the show (30s) starts over at its end.
    ctx, page, errors = open_page(browser, dur=30, storage={"sr-repeat": "all"})
    page.evaluate("window.__fake.t = 26; window.__fake.seeks = []")
    s = wait_seek(page, 0, 15000)
    check("Repeat all: the show starts over", 0 in s, "seeks %s" % s)
    ctx.close()

    # A message that waits for an answer (backup paused) has a close X.
    ctx, page, errors = open_page(browser)
    page.evaluate("window.__soulectionFavorites.receive([], {autoBackup: {on: true, reconnect: true, file: 'Soulection Radio Backup.json'}})")
    page.wait_for_timeout(3200)
    has_x = page.evaluate("!!document.querySelector('.sr-note.sr-show .sr-note-x')")
    check("waiting message has a close X", has_x)
    if has_x:
        page.click(".sr-note.sr-show .sr-note-x")
        page.wait_for_timeout(400)
        check("close X closes it", not page.evaluate("!!document.querySelector('.sr-note.sr-show')"))
    check("messages: no errors", not errors, "; ".join(errors[:3]))
    ctx.close()
    browser.close()

print("%d failed" % len(failures) if failures else "All mock tests passed")
sys.exit(1 if failures else 0)
