#!/usr/bin/env python3
"""Triangulum (powered by yay): small tools with Puck, yay's fastest local brain, as the backend.

  python3 triangulum.py      then open http://127.0.0.1:8765
  python3 triangulum.py --selftest

Reuses yay.py from the folder above: its model list, LM Studio paths and its MCP client for Exa web search.
Thinking happens on this Mac; only search queries go to Exa.
"""
import json, os, random, re, subprocess, sys, threading, time, urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import yay

PORT = 8765
_, KEY, CONTEXT, _ = next(m for m in yay.MODELS if m[0] == "Puck")
SEARCH_OUT = 2000  # chars of search results per result shown to Puck: it has a small head


def puck():
    """The LM Studio identifier of a loaded Puck, loading one as "triangulum" if needed (so yay's own brain is left alone)."""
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
    yay.fetch("Puck", KEY)  # downloads it (asking in the terminal) if this Mac doesn't have it
    subprocess.run([yay.LMS, "load", KEY, "--identifier", "triangulum", "-c", str(CONTEXT), "--gpu", "max",
                    "--parallel", "1", "--ttl", "3600", "-y"], check=True, capture_output=True)
    return "triangulum"


def search_server():
    """Exa's MCP server through yay's client, connected on first use."""
    if not any(n.startswith("websearch__") for n in yay.MCP):
        yay.start_mcp(servers={"websearch": {"url": yay.SEARCH}})
    return yay.MCP["websearch__web_search_exa"][0]


def search(query, n=3):
    r = yay.rpc(search_server(), "tools/call", {"name": "web_search_exa", "arguments": {"query": query, "numResults": n}})
    return "\n".join(c.get("text", "") for c in r.get("content", []))[:SEARCH_OUT * n]


def clean(text):
    """Puck's answer without any thinking it left inline."""
    return re.sub(r"<think>.*?(</think>|$)", "", text or "", flags=re.S).strip()


def ask(system, user):
    """One answer from Puck in a fresh context."""
    body = {"model": puck(), "temperature": 0.8, "reasoning_effort": "none",
            "messages": [{"role": "system", "content": system}, {"role": "user", "content": user}]}
    req = urllib.request.Request(yay.LMSTUDIO + "/chat/completions", json.dumps(body).encode(), {"Content-Type": "application/json"})
    return clean(json.load(urllib.request.urlopen(req, timeout=300))["choices"][0]["message"].get("content"))


def picked(text, keys=("quote", "by", "url")):
    """The JSON object Puck was asked for, with every key in `keys` a non-empty string, or None if it gave something else."""
    try:
        q = json.loads(re.search(r"\{.*\}", text, re.S).group())
        return q if all(isinstance(q.get(k), str) and q[k].strip() for k in keys) else None
    except (AttributeError, ValueError):
        return None


PICK = """You are Puck, the quick sprite from A Midsummer Night's Dream, picking a special quote for someone.
From the search results, choose the ONE real quote that best fits what the person is doing. Copy it exactly as written there.
Reply with only this JSON: {"quote": "...", "by": "who said it", "url": "the page it came from"}
If the results hold no fitting real quote, reply with only: {}"""

INVENT = """You are Puck, the quick sprite from A Midsummer Night's Dream: playful, a little mischievous, kind.
Invent ONE original, short quote (one or two sentences) for the person, about what they are doing. Make it vivid and specific to them.
Reply with only the quote itself: no quotation marks, no name, no other text."""

WORD = """You explain words. Using the search results given (for the origin) and what you know, reply with exactly three short sections:
Origin: where the word comes from and how it was derived (language, root words, rough date). Cite one URL from the results.
Denotation: its literal dictionary meaning.
Connotation: the feelings and associations it carries, positive or negative.
Plain text, no markdown, no other text."""


def quote(doing):
    """Puck's special quote: a real one found on the web, or one Puck makes up. A coin flip decides, and a search with nothing fitting falls back to making one up."""
    if random.random() < 0.5 and (q := picked(ask(PICK, f"What I'm doing: {doing}\n\nSearch results:\n{search(f'famous quote about {doing}')}"))):
        return f"\u201c{q['quote'].strip(chr(34) + ' ')}\u201d\n\u2014 {q['by'].strip()}\nSource: {q['url'].strip()}"
    return f"\u201c{ask(INVENT, f'What I am doing: {doing}').strip(chr(34) + chr(0x201c) + chr(0x201d) + ' ')}\u201d\n\u2014 Puck, made up just now"


def word(w):
    return ask(WORD, f"Word: {w}\n\nSearch results about its origin:\n{search(f'etymology and origin of the word {w}')}")


FETCH = """You are Puck, finding tools for someone's problem. From the search results, choose the 3 to 5 tools (apps, websites, libraries, services or commands) that best solve the person's problem.
Only choose tools named in the search results. Give each tool's own name, not the name of an article or review site.
Reply with only this JSON: [{"name": "tool name", "why": "one short sentence on how it solves the problem"}]"""


def found(text, results):
    """The tools Puck picked, keeping only well-formed ones that the search results really name (Puck invents tools otherwise)."""
    try:
        picks = json.loads(re.search(r"\[.*\]", text, re.S).group())
    except (AttributeError, ValueError):
        return []
    picks = [t for t in picks if isinstance(t, dict) and all(isinstance(t.get(k), str) and t[k].strip() for k in ("name", "why"))]
    return [t for t in picks if t["name"].strip().lower() in results.lower()][:5]


def homepage(name, problem):
    """The tool's own link: the top result of a search for its site (Puck pairs names with the wrong links if it picks them)."""
    try:
        return (re.findall(r"^URL: (\S+)", search(f"{name} official website or documentation, the tool for: {problem}", n=1), re.M) or [""])[0]
    except OSError:  # Exa's free tier rate-limits bursts: one missing link must not lose the other tools
        return ""


def fetcher(problem):
    """Tool fetcher: web search for tools that solve the problem, Puck picks the best few, then each one's link is looked up."""
    results = search(f"best tools, apps or software to solve this problem: {problem}", n=6)
    tools = found(ask(FETCH, f"My problem: {problem}\n\nSearch results:\n{results}"), results)
    if not tools:
        return "Puck couldn't find tools for that. Try describing the problem a bit differently."
    return "\n\n".join(f"{i}. {t['name'].strip()}\n{t['why'].strip()}\n{homepage(t['name'].strip(), problem) or '(no link found)'}"
                       for i, t in enumerate(tools, 1))


NEXT = """You are Puck: quick, cheerful and practical. The person is stuck on something.
Give exactly 3 tiny next steps, each one doable in under 10 minutes, the first doable right now. Numbered, one line each, plain text, no markdown, no other text."""

NAME = """You are Puck, the sprite who names things. The person describes a project, app or thing they are making.
Give 5 short, memorable names for it. Mix the kinds: one from mythology, literature or astronomy, one invented word, one plain and descriptive, two of your choice.
One per line, like this: Name - what it means and why it fits. Plain text, no markdown, no numbering, no other text."""

CHECK = """You are a careful fact checker. Judge the person's claim ONLY from the search results given, not from memory.
Reply with only this JSON: {"verdict": "True" or "False" or "Partly true" or "Unclear", "why": "two sentences at most, from the results", "url": "the result URL that best supports the verdict"}"""


def next_step(stuck):
    return ask(NEXT, f"I'm stuck on: {stuck}")


def name_it(thing):
    return ask(NAME, f"Name this: {thing}")


def fact_check(claim):
    """Fact check: the web is searched in code and Puck judges from those results; a source it didn't find there is not shown."""
    results = search(f"is it true that {claim}", n=4)
    v = picked(ask(CHECK, f"Claim: {claim}\n\nSearch results:\n{results}"), ("verdict", "why", "url"))
    if not v:
        return "Puck couldn't make sense of the results. Try wording the claim differently."
    url = v["url"].strip() if v["url"].strip() in results else "(no source from the search)"
    return f"{v['verdict'].strip()}\n{v['why'].strip()}\nSource: {url}"


TOOLS = {"/api/quote": quote, "/api/word": word, "/api/tools": fetcher, "/api/next": next_step, "/api/name": name_it, "/api/check": fact_check}

# raw string: the script in it has regex backslashes
PAGE = r"""<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><title>Triangulum (powered by yay)</title>
<meta name="viewport" content="width=device-width,initial-scale=1">
<style>
:root{color-scheme:light dark;--bg:#0f1117;--card:#181b24;--ink:#e8e6e1;--dim:#8b8f9c;--accent:#e0b04a}
@media (prefers-color-scheme:light){:root{--bg:#f6f4ef;--card:#fff;--ink:#1c1c1c;--dim:#6b6b6b;--accent:#a3740f}}
body{margin:0;background:var(--bg);color:var(--ink);font:16px/1.5 -apple-system,system-ui,sans-serif}
main{max-width:1180px;margin:0 auto;padding:48px 20px}
.cols{display:grid;grid-template-columns:1fr 1fr;gap:0 24px;align-items:start}@media (max-width:860px){.cols{grid-template-columns:1fr}}
h1{font-size:28px;margin:0}h1 small{display:block;font-size:14px;font-weight:400;color:var(--dim)}
section{background:var(--card);border-radius:12px;padding:20px;margin-top:24px}
h2{font-size:18px;margin:0 0 4px}p{margin:0 0 12px;color:var(--dim);font-size:14px}
form{display:flex;gap:8px}input{flex:1;padding:10px 12px;border-radius:8px;border:1px solid var(--dim);background:transparent;color:var(--ink);font:inherit}
button{padding:10px 16px;border:0;border-radius:8px;background:var(--accent);color:#111;font:inherit;font-weight:600;cursor:pointer}
button:disabled{opacity:.5;cursor:wait}output{display:block;white-space:pre-wrap;margin-top:16px}output:empty{display:none}a{color:var(--accent);word-break:break-all}
</style></head><body><main>
<h1>△ Triangulum<small>powered by yay · Puck, on this Mac</small></h1>
<div class="cols"><div>
<section><h2>Special quotes from Puck</h2><p>Say what you're doing. Puck finds a real quote on the web or makes one up.</p>
<form data-api="/api/quote"><label hidden for="q">What you're doing</label><input id="q" required maxlength="300" placeholder="debugging a flaky test at 2am"><button>Quote me</button></form><output aria-live="polite"></output></section>
<section><h2>Word triangle</h2><p>One word in, three things out: its origin (searched on the web), denotation and connotation.</p>
<form data-api="/api/word"><label hidden for="w">Word</label><input id="w" required maxlength="60" placeholder="sycophant"><button>Triangulate</button></form><output aria-live="polite"></output></section>
<section><h2>Tool fetcher</h2><p>Describe a specific problem. Puck searches the web and brings back tools that solve it, with links.</p>
<form data-api="/api/tools"><label hidden for="t">Your problem</label><input id="t" required maxlength="300" placeholder="my Mac's fans are loud while gaming"><button>Fetch tools</button></form><output aria-live="polite"></output></section>
</div><div>
<section><h2>Next step</h2><p>Stuck on something? Puck gives you three tiny next steps, the first doable right now.</p>
<form data-api="/api/next"><label hidden for="n">What you're stuck on</label><input id="n" required maxlength="300" placeholder="starting my college essay"><button>Unstick me</button></form><output aria-live="polite"></output></section>
<section><h2>Name it</h2><p>Describe a project, app or thing you're making. Puck offers five names and what each one means.</p>
<form data-api="/api/name"><label hidden for="m">What you're naming</label><input id="m" required maxlength="300" placeholder="a menu bar app that tracks my focus time"><button>Name it</button></form><output aria-live="polite"></output></section>
<section><h2>Fact check</h2><p>Paste a claim. Puck searches the web and says whether it holds up, with a source.</p>
<form data-api="/api/check"><label hidden for="c">Claim</label><input id="c" required maxlength="300" placeholder="goldfish have a three-second memory"><button>Check it</button></form><output aria-live="polite"></output></section>
</div></div>
</main><script>
// text with each http(s) link made clickable, built as nodes so nothing from the reply runs as HTML
// a link stops before trailing punctuation, so "(https://a.com/b)." links to https://a.com/b
const linked = text => text.split(/(https?:\/\/[^\s<>"]*[^\s<>".,;:!?)\]\x27])/).map((part, i) => {
  if (i % 2 === 0) return document.createTextNode(part);
  const a = document.createElement("a");
  a.href = a.textContent = part; a.target = "_blank"; a.rel = "noopener noreferrer";
  return a;
});
for (const f of document.forms) f.onsubmit = async e => {
  e.preventDefault();
  const b = f.querySelector("button"), out = f.nextElementSibling;
  b.disabled = true; out.textContent = "Puck is on it…";
  try {
    const r = await fetch(f.dataset.api, {method: "POST", body: f.querySelector("input").value});
    out.replaceChildren(...linked(await r.text()));
  } catch (err) { out.textContent = "Couldn't reach Triangulum: " + err; }
  b.disabled = false;
};
</script></body></html>"""


BUSY = threading.Lock()  # the page stays answerable while Puck works, but tools run one at a time (one model, one search session)


def watch(pid):
    while True:
        time.sleep(2)
        try:
            os.kill(pid, 0)
        except ProcessLookupError:
            os._exit(0)


class Handler(BaseHTTPRequestHandler):
    def reply(self, code, body, kind="text/plain"):
        self.send_response(code)
        self.send_header("Content-Type", kind + "; charset=utf-8")
        self.end_headers()
        self.wfile.write(body.encode())

    def do_GET(self):
        self.reply(200, PAGE, "text/html") if self.path == "/" else self.reply(404, "not found")

    def do_POST(self):
        if self.path not in TOOLS:
            return self.reply(404, "not found")
        text = self.rfile.read(min(int(self.headers.get("Content-Length") or 0), 1000)).decode(errors="replace").strip()
        if not text:
            return self.reply(400, "Type something first.")
        try:
            with BUSY:
                self.reply(200, TOOLS[self.path](text[:300]) or "Puck came back empty-handed. Try again.")
        except Exception as e:  # LM Studio or search down: say so on the page instead of a dead request
            self.reply(502, f"Puck stumbled: {e}")


def selftest():
    assert clean("<think>hmm</think>\nHello") == "Hello"
    assert clean("<think>never closed") == ""
    assert clean(None) == ""
    assert picked('sure: {"quote": "Q", "by": "B", "url": "U"}')["by"] == "B"
    res = "Title: Best fan apps\nMacs Fan Control lets you set RPM"
    assert found('[{"name": "Macs Fan Control", "why": "w"}, {"name": "Made Up App", "why": "w"}]', res) == [
        {"name": "Macs Fan Control", "why": "w"}]
    assert found("nope", res) == [] and found('[1, {"name": "Macs Fan Control"}]', res) == []
    assert picked('{"verdict": "True", "why": "w", "url": "u"}', ("verdict", "why", "url"))["verdict"] == "True"
    assert picked("{}") is None and picked("no json") is None and picked('{"quote": "Q"}') is None
    print("ok")


if __name__ == "__main__":
    if sys.argv[1:] == ["--selftest"]:
        sys.exit(selftest())
    print(f"Triangulum (powered by yay) on http://127.0.0.1:{PORT}")
    if parent := os.environ.get("OMNILENS_PID"):  # started by OmniLens: exit if it dies without stopping us
        threading.Thread(target=watch, args=(int(parent),), daemon=True).start()
    ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
