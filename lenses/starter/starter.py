#!/usr/bin/env python3
"""Starter (powered by yay): the smallest complete lens, to copy when you make your own.

  python3 starter.py      then open http://127.0.0.1:8770
  python3 starter.py --selftest

To make your own lens from it:
  1. Copy this folder into yay's folder and rename it and this file, e.g. yay/mylens/mylens.py.
  2. Change NAME, PORT and BRAIN below, then the prompt and the page.
  3. Change lens.json to match, then reopen OmniLens, which lists every folder in yay's folder that has one.
Uses only Python's standard library and yay.py from the folder above.
"""
import json, os, re, subprocess, sys, threading, time, urllib.error, urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import yay

NAME = "Starter"  # the page title must start with this: OmniLens checks it before showing the page
PORT = 8770       # one port per lens; see the README's list of ports in use
BRAIN = "Puck"    # any name from yay's MODELS (see `/model` in yay) except Frontier 2, which yay starts itself
_, KEY, CONTEXT, _ = next(m for m in yay.MODELS if m[0] == BRAIN)


def brain():
    """The LM Studio identifier of a loaded BRAIN, loading one under this lens's own name if needed, so yay's own brain is left alone."""
    if BRAIN in yay.OWN:
        raise RuntimeError(f"{BRAIN} is started by yay itself, not LM Studio, so a lens can't load it. Pick another BRAIN.")
    try:
        urllib.request.urlopen(yay.LMSTUDIO + "/models", timeout=3)
    except OSError:
        subprocess.run([yay.LMS, "server", "start"], check=True, capture_output=True)
    try:
        ps = json.loads(subprocess.run([yay.LMS, "ps", "--json"], check=True, capture_output=True).stdout)
    except ValueError:  # nothing loaded can print a sentence instead of []
        ps = []
    if loaded := [m["identifier"] for m in ps if m.get("modelKey") == KEY]:
        return loaded[0]
    yay.fetch(BRAIN, KEY)  # downloads it after asking, in a terminal; under OmniLens there is no one to ask, so it stops instead
    done = subprocess.run([yay.LMS, "load", KEY, "--identifier", NAME.lower(), "-c", str(CONTEXT), "--gpu", "max",
                           "--parallel", "1", "--ttl", "3600", "-y"], capture_output=True, text=True, timeout=300)
    if done.returncode:  # usually not enough memory: show LM Studio's own words
        raise RuntimeError(f"LM Studio wouldn't load {BRAIN}: {(done.stderr + done.stdout).strip()[-500:]}")
    return NAME.lower()


def clean(text):
    """The answer without thinking a brain left inline."""
    return re.sub(r"<think>.*?(</think>|$)", "", text or "", flags=re.S).strip()


BUSY = threading.Lock()  # the page stays answerable while the brain works; model calls run one at a time


def ask(system, user):
    """One answer from BRAIN in a fresh context."""
    body = {"temperature": 0.7, "reasoning_effort": "none",
            "messages": [{"role": "system", "content": system}, {"role": "user", "content": user}]}
    with BUSY:
        body["model"] = brain()
        req = urllib.request.Request(yay.LMSTUDIO + "/chat/completions", json.dumps(body).encode(), {"Content-Type": "application/json"})
        try:
            return clean(json.load(urllib.request.urlopen(req, timeout=300))["choices"][0]["message"].get("content"))
        except urllib.error.HTTPError as e:  # LM Studio explains itself in the body, not the status line
            raise RuntimeError(f"LM Studio said: {e.read().decode(errors='replace')[:500]}") from None


# Your tools: one function each, taking the text the person typed and returning the answer.
SIMPLE = """Explain the thing the person names so a curious ten-year-old would understand it.
Use short sentences, one everyday comparison, and at most 120 words. Plain text, no markdown, no greeting."""


def simply(text):
    return ask(SIMPLE, text)


TOOLS = {"/api/simply": simply}  # the page's forms post to these paths

PAGE = """<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><title>Starter (powered by yay)</title>
<meta name="viewport" content="width=device-width,initial-scale=1">
<style>
:root{color-scheme:light dark;--bg:#0f1117;--card:#181b24;--ink:#e8e6e1;--dim:#8b8f9c;--accent:#e0b04a}
@media (prefers-color-scheme:light){:root{--bg:#f6f4ef;--card:#fff;--ink:#1c1c1c;--dim:#6b6b6b;--accent:#a3740f}}
body{margin:0;background:var(--bg);color:var(--ink);font:16px/1.5 -apple-system,system-ui,sans-serif}
main{max-width:640px;margin:0 auto;padding:48px 20px}
h1{font-size:28px;margin:0}h1 small{display:block;font-size:14px;font-weight:400;color:var(--dim)}
section{background:var(--card);border-radius:12px;padding:20px;margin-top:24px}
h2{font-size:18px;margin:0 0 4px}p{margin:0 0 12px;color:var(--dim);font-size:14px}
form{display:flex;gap:8px}input{flex:1;padding:10px 12px;border-radius:8px;border:1px solid var(--dim);background:transparent;color:var(--ink);font:inherit}
button{padding:10px 16px;border:0;border-radius:8px;background:var(--accent);color:#111;font:inherit;font-weight:600;cursor:pointer}
button:disabled{opacity:.5;cursor:wait}output{display:block;white-space:pre-wrap;margin-top:16px}output:empty{display:none}
</style></head><body><main>
<h1>Starter<small>powered by yay · runs on this Mac · no web search</small></h1>
<section><h2>Explain it simply</h2><p>Name anything. Get it explained as you would to a curious ten-year-old.</p>
<form data-api="/api/simply"><label hidden for="s">What to explain</label><input id="s" required maxlength="300" placeholder="how a fridge keeps things cold"><button>Explain</button></form><output aria-live="polite"></output></section>
</main><script>
for (const f of document.forms) f.onsubmit = async e => {
  e.preventDefault();
  const b = f.querySelector("button"), out = f.nextElementSibling;
  b.disabled = true; out.textContent = "Thinking…";
  try {
    const r = await fetch(f.dataset.api, {method: "POST", body: f.querySelector("input").value});
    out.textContent = await r.text();  // always as text, never HTML: model output must not run as code
  } catch (err) { out.textContent = "Couldn't reach " + document.title + ": " + err; }
  b.disabled = false;
};
</script></body></html>"""


def watch(pid):
    """Started by OmniLens: exit when it is gone, even if it crashed without stopping us."""
    while True:
        time.sleep(2)
        try:
            os.kill(pid, 0)
        except ProcessLookupError:
            os._exit(0)


class Handler(BaseHTTPRequestHandler):
    def reply(self, code, body, kind="text/plain"):
        data = body.encode()
        self.send_response(code)
        self.send_header("Content-Type", kind + "; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        self.reply(200, PAGE, "text/html") if self.path == "/" else self.reply(404, "not found")

    def do_POST(self):
        if self.path not in TOOLS:
            return self.reply(404, "not found")
        text = self.rfile.read(min(int(self.headers.get("Content-Length") or 0), 2000)).decode(errors="replace").strip()
        if not text:
            return self.reply(400, "Type something first.")
        try:
            self.reply(200, TOOLS[self.path](text[:1000]) or "The brain came back empty-handed. Try again.")
        except Exception as e:  # LM Studio down or out of memory: say so on the page instead of a dead request
            self.reply(502, f"{BRAIN} stumbled: {e}")


def selftest():
    assert clean("<think>hmm</think>\nHello") == "Hello" and clean("<think>never closed") == "" and clean(None) == ""
    assert f"<title>{NAME}" in PAGE, "the title must start with NAME, or OmniLens won't show the page"
    assert all(f'data-api="{path}"' in PAGE for path in TOOLS), "every tool needs a form on the page"
    print("ok")


if __name__ == "__main__":
    if sys.argv[1:] == ["--selftest"]:
        sys.exit(selftest())
    print(f"{NAME} (powered by yay) on http://127.0.0.1:{PORT}")
    if parent := os.environ.get("OMNILENS_PID"):
        threading.Thread(target=watch, args=(int(parent),), daemon=True).start()
    ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
