#!/usr/bin/env python3
"""Kepler (powered by yay): tools for understanding things, with Somnium, yay's teacher brain that reads images, as the backend.

  python3 kepler.py      then open http://127.0.0.1:8766
  python3 kepler.py --selftest

Reuses yay.py from the folder above: its model list and LM Studio paths.
No web search: everything typed or uploaded stays on this Mac.
"""
import base64, binascii, html, json, os, re, subprocess, sys, threading, time, urllib.error, urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import yay

PORT = 8766
_, KEY, CONTEXT, _ = next(m for m in yay.MODELS if m[0] == "Somnium")
IMAGE_MAX = 10_000_000  # the limit yay uses for images
BODY_MAX = 14_000_000  # a 10 MB image is about 13.4 MB as base64, plus the question
SIGNATURES = {b"\x89PNG\r\n\x1a\n": "image/png", b"\xff\xd8\xff": "image/jpeg", b"GIF87a": "image/gif", b"GIF89a": "image/gif"}


class Bad(ValueError):
    """Input the page should reject with a 400, before Somnium is asked anything."""


def somnium():
    """The LM Studio identifier of a loaded Somnium, loading one as "kepler" if needed (so yay's own brain is left alone)."""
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
    yay.fetch("Somnium", KEY)  # downloads it (asking in the terminal) if this Mac doesn't have it
    done = subprocess.run([yay.LMS, "load", KEY, "--identifier", "kepler", "-c", str(CONTEXT), "--gpu", "max",
                           "--parallel", "1", "--ttl", "3600", "-y"], capture_output=True, text=True, timeout=300)
    if done.returncode:  # usually not enough memory: show LM Studio's own words, and unload nothing
        said = re.sub(r"\x1b\[[0-9;?]*[A-Za-z]|[⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏]", "", done.stderr + done.stdout)
        said = "\n".join(line.strip() for line in said.splitlines() if line.strip() and not line.strip().startswith("Loading"))
        raise RuntimeError(f"LM Studio wouldn't load Somnium. It said:\n{said or 'nothing'}\n\n"
                           "Free some memory (unload a brain in LM Studio, or quit yay), then try again.")
    return "kepler"


def clean(text):
    """Somnium's answer without thinking left inline or the markdown it adds anyway (the page shows plain text)."""
    text = re.sub(r"<think>.*?(</think>|$)", "", text or "", flags=re.S)
    text = re.sub(r"\*\*(.+?)\*\*|(?<![\w*])\*(?!\s)(.+?)(?<!\s)\*(?![\w*])", lambda m: m[1] or m[2], text)
    return re.sub(r"^#+\s*", "", text, flags=re.M).strip()


BUSY = threading.Lock()  # the page stays answerable while Somnium works, but model calls run one at a time (one model)


def ask(system, user, image=None):
    """One answer from Somnium in a fresh context, with an image (a data: URL) if given."""
    content = [{"type": "text", "text": user}, {"type": "image_url", "image_url": {"url": image}}] if image else user
    body = {"model": "", "temperature": 0.6, "reasoning_effort": "none", "max_tokens": 1500,
            "messages": [{"role": "system", "content": system}, {"role": "user", "content": content}]}
    with BUSY:
        body["model"] = somnium()
        req = urllib.request.Request(yay.LMSTUDIO + "/chat/completions", json.dumps(body).encode(), {"Content-Type": "application/json"})
        try:
            return clean(json.load(urllib.request.urlopen(req, timeout=300))["choices"][0]["message"].get("content"))
        except urllib.error.HTTPError as e:  # LM Studio explains itself in the body, not the status line
            raise RuntimeError(f"LM Studio said: {e.read().decode(errors='replace')[:500]}") from None


def field(data, name, limit, required=True):
    """One text field from the page's JSON, trimmed and capped."""
    value = data.get(name, "")
    if not isinstance(value, str):
        raise Bad(f"{name} must be text.")
    if required and not value.strip():
        raise Bad("Fill in every box first.")
    return value.strip()[:limit]


def picture(data_url):
    """A checked data: URL for the image the page sent: png, jpeg, gif or webp by its own bytes, under 10 MB. Bad otherwise."""
    m = re.fullmatch(r"data:([\w/+.-]+);base64,(.+)", data_url or "", re.S)
    if not m:
        raise Bad("Choose an image first.")
    try:
        raw = base64.b64decode(m[2], validate=True)
    except (binascii.Error, ValueError):
        raise Bad("That image didn't arrive whole (its base64 is broken). Choose it again.") from None
    if len(raw) >= IMAGE_MAX:
        raise Bad(f"That image is {len(raw) / 1e6:.1f} MB. Kepler takes images under 10 MB.")
    kind = next((t for sig, t in SIGNATURES.items() if raw.startswith(sig)), "image/webp" if raw[:4] == b"RIFF" and raw[8:12] == b"WEBP" else None)
    if not kind:
        raise Bad("That file isn't a png, jpg, gif or webp image.")
    return f"data:{kind};base64,{m[2]}"


EXPLAIN = """You help one person understand a picture they show you: a screenshot, diagram, chart or photo.
First say in one sentence what the picture is. Then explain it step by step in plain words, as numbered steps, one idea per step, in the order a newcomer should read it. Read any text, labels and numbers in it exactly; if something is too small or unclear to read, say so instead of guessing.
If the person asks a question, end with a line starting "Your question:" followed straight away by your answer to it (do not repeat the question).
Speak to the person directly, no greeting and no role-play. Plain text, no markdown, no bold, no headings."""

TEACH = """You teach one person a topic, starting from what they already know.
Write a short lesson, under 250 words: begin from what they know, build one step at a time, and include exactly one concrete analogy, introduced with "Think of it like".
End with exactly one question that checks they understood, on its own line starting "Check:". Do not answer it.
Speak to the person directly, no greeting and no role-play. Plain text, no markdown, no bold, no headings."""

QUIZ = """You write a short quiz that checks understanding of a topic, not memory of trivia.
Write exactly 3 questions, from easier to harder, each with a short answer that also says why (one or two sentences).
Reply with only this JSON: [{"q": "question", "a": "answer and why"}, {"q": "...", "a": "..."}, {"q": "...", "a": "..."}]"""

CHECK = """You check one person's reasoning like a kind, exact teacher. Work the problem out yourself first, silently, then compare.
Judge only what they wrote: if their final answer is correct and none of their steps is false, the verdict is Right, even if they skipped obvious steps.
Reply in exactly three short parts, each starting with its label on a new line:
Verdict: Right, Wrong or Partly right
Where: the first step they wrote that is false, quoted; or "Nowhere, every step holds." if it is right
Why: why that step is false, then the correct working as short plain steps with the numbers checked, ending with the right answer; if they are right, why their method works
Speak to the person directly, no greeting and no role-play. Plain text, no markdown, no bold."""


def explain(data):
    image = picture(data.get("image") if isinstance(data.get("image"), str) else None)
    question = field(data, "question", 500, required=False)
    return ask(EXPLAIN, f"My question: {question}" if question else "Explain this picture to me.", image)


def teach(data):
    topic, know = field(data, "topic", 300), field(data, "know", 500)
    return ask(TEACH, f"Topic: {topic}\nWhat I already know: {know}")


def quizzed(text):
    """The first 3 well-formed questions in the JSON Somnium was asked for, or None if it gave fewer."""
    try:
        items = json.loads(re.search(r"\[.*\]", text, re.S).group())
    except (AttributeError, ValueError):
        return None
    items = [i for i in items if isinstance(i, dict) and all(isinstance(i.get(k), str) and i[k].strip() for k in ("q", "a"))]
    return items[:3] if len(items) >= 3 else None


def quiz_html(items):
    """The quiz as HTML: each answer hidden in a <details> until opened. Every model string is escaped."""
    return "<ol>" + "".join(f"<li><p>{html.escape(i['q'].strip())}</p><details><summary>Show answer</summary>"
                            f"<p>{html.escape(i['a'].strip())}</p></details></li>" for i in items) + "</ol>"


def quiz(data):
    topic = field(data, "topic", 300)
    for _ in range(2):  # one retry: a slip in the JSON shouldn't cost the whole quiz
        if items := quizzed(ask(QUIZ, f"Topic: {topic}")):
            return quiz_html(items), "text/html"
    return "Somnium couldn't put a quiz together for that. Try naming the topic a little differently."


def check(data):
    problem, answer = field(data, "problem", 2000), field(data, "answer", 2000)
    return ask(CHECK, f"Problem:\n{problem}\n\nMy answer and reasoning:\n{answer}")


TOOLS = {"/api/explain": explain, "/api/teach": teach, "/api/quiz": quiz, "/api/check": check}

# raw string: the script in it has regex backslashes
PAGE = r"""<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><title>Kepler (powered by yay)</title>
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
form{display:flex;flex-direction:column;gap:8px}
input,textarea{padding:10px 12px;border-radius:8px;border:1px solid var(--dim);background:transparent;color:var(--ink);font:inherit}
textarea{resize:vertical;min-height:4.5em}
button{align-self:flex-start;padding:10px 16px;border:0;border-radius:8px;background:var(--accent);color:#111;font:inherit;font-weight:600;cursor:pointer}
button:disabled{opacity:.5;cursor:wait}output{display:block;white-space:pre-wrap;margin-top:16px}output:empty{display:none}
.drop{display:flex;align-items:center;gap:12px;padding:14px;border:1px dashed var(--dim);border-radius:8px;cursor:pointer;color:var(--dim);font-size:14px}
.drop.over{border-color:var(--accent);color:var(--ink)}.drop img{max-height:72px;max-width:120px;border-radius:4px}.drop img:not([src]){display:none}
.drop input{position:absolute;width:1px;height:1px;opacity:0}
output ol{margin:0;padding-left:1.4em;white-space:normal}output li p{color:var(--ink);font-size:16px;margin:0 0 4px}
output details{margin:0 0 14px}output summary{cursor:pointer;color:var(--accent);font-size:14px}output details p{margin:6px 0 0}
</style></head><body><main>
<h1>⊙ Kepler<small>powered by yay · Somnium, on this Mac · no web search: nothing you type or upload leaves this Mac</small></h1>
<div class="cols"><div>
<section id="pic"><h2>Explain this picture</h2><p>A screenshot, diagram, chart or photo (png, jpg, gif or webp, under 10 MB). Somnium explains it step by step.</p>
<form data-api="/api/explain"><label class="drop"><img alt=""><span>Choose an image, or drop one here</span><input type="file" accept="image/png,image/jpeg,image/gif,image/webp"></label>
<label hidden for="pq">Your question</label><input id="pq" name="question" maxlength="500" placeholder="optional: what does the red line mean?"><button>Explain it</button></form><output aria-live="polite"></output></section>
<section><h2>Quiz me</h2><p>Name a topic and get three questions. Each answer stays hidden until you open it.</p>
<form data-api="/api/quiz"><label hidden for="qt">Topic</label><input id="qt" name="topic" required maxlength="300" placeholder="how vaccines train the immune system"><button>Quiz me</button></form><output aria-live="polite"></output></section>
</div><div>
<section><h2>Teach me</h2><p>Say a topic and what you already know. Get a short lesson that builds from there, with one analogy and one question to check.</p>
<form data-api="/api/teach"><label hidden for="tt">Topic</label><input id="tt" name="topic" required maxlength="300" placeholder="compound interest">
<label hidden for="tk">What you already know</label><input id="tk" name="know" required maxlength="500" placeholder="what I know: percentages, and that savings accounts pay interest"><button>Teach me</button></form><output aria-live="polite"></output></section>
<section><h2>Check my reasoning</h2><p>Paste a problem and your answer with how you got it. Somnium says whether it's right, where it went wrong, and why.</p>
<form data-api="/api/check"><label hidden for="cp">Problem</label><textarea id="cp" name="problem" required maxlength="2000" placeholder="A bat and a ball cost $1.10. The bat costs $1 more than the ball. How much is the ball?"></textarea>
<label hidden for="ca">Your answer and reasoning</label><textarea id="ca" name="answer" required maxlength="2000" placeholder="10 cents, because $1.10 minus $1 is 10 cents"></textarea><button>Check it</button></form><output aria-live="polite"></output></section>
</div></div>
</main><script>
const KINDS = ["image/png", "image/jpeg", "image/gif", "image/webp"], drop = document.querySelector(".drop");
let image = null;  // the chosen picture as a data: URL
const choose = file => {
  const out = document.querySelector("#pic output");
  image = null; drop.querySelector("img").removeAttribute("src"); out.textContent = "";
  if (!file) return;
  if (!KINDS.includes(file.type)) return out.textContent = file.name + " isn't a png, jpg, gif or webp image.";
  if (file.size >= 10e6) return out.textContent = file.name + " is " + (file.size / 1e6).toFixed(1) + " MB. Kepler takes images under 10 MB.";
  const r = new FileReader();
  r.onload = () => { image = r.result; drop.querySelector("img").src = image; drop.querySelector("span").textContent = file.name; };
  r.readAsDataURL(file);
};
drop.querySelector("input").onchange = e => choose(e.target.files[0]);
// without preventDefault on both, the web view opens a dropped file itself and the page is gone
for (const t of ["dragover", "drop"]) document.addEventListener(t, e => e.preventDefault());
drop.ondragenter = drop.ondragover = () => drop.classList.add("over");
drop.ondragleave = () => drop.classList.remove("over");
drop.ondrop = e => { drop.classList.remove("over"); choose(e.dataTransfer.files[0]); };
for (const f of document.forms) f.onsubmit = async e => {
  e.preventDefault();
  const b = f.querySelector("button"), out = f.nextElementSibling, data = {};
  for (const el of f.querySelectorAll("[name]")) data[el.name] = el.value;
  if (f.dataset.api === "/api/explain") {
    if (!image) return out.textContent = "Choose an image first.";
    data.image = image;
  }
  b.disabled = true; out.textContent = "Somnium is thinking…";
  try {
    const r = await fetch(f.dataset.api, {method: "POST", headers: {"Content-Type": "application/json"}, body: JSON.stringify(data)});
    const text = await r.text();
    // only the quiz replies with HTML, built and escaped by Kepler itself; everything else is shown as plain text
    if (r.ok && r.headers.get("Content-Type").startsWith("text/html")) out.innerHTML = text; else out.textContent = text;
  } catch (err) { out.textContent = "Couldn't reach Kepler: " + err; }
  b.disabled = false;
};
</script></body></html>"""


def watch(pid):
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
        size = int(self.headers.get("Content-Length") or 0)
        if size > BODY_MAX:
            self.close_connection = True  # the rest of the body is never read
            return self.reply(400, "That's too big to send. Kepler takes images under 10 MB.")
        try:
            data = json.loads(self.rfile.read(size) or b"null")
        except ValueError:
            data = None
        if not isinstance(data, dict):
            return self.reply(400, "Kepler couldn't read that request: it expects a JSON object.")
        try:
            answer = TOOLS[self.path](data)
        except Bad as e:
            return self.reply(400, str(e))
        except Exception as e:  # LM Studio down or out of memory: say so on the page instead of a dead request
            return self.reply(502, f"Somnium stumbled: {e}")
        text, kind = answer if isinstance(answer, tuple) else (answer, "text/plain")
        self.reply(200, text or "Somnium came back empty-handed. Try again.", kind)


def selftest():
    assert clean("<think>hmm</think>\nHello") == "Hello" and clean("<think>never closed") == "" and clean(None) == ""
    assert clean("## Step 1\nThe **red** line is *rising*, 2 * 3 * 4") == "Step 1\nThe red line is rising, 2 * 3 * 4"
    png = base64.b64encode(b"\x89PNG\r\n\x1a\n" + b"x" * 10).decode()
    assert picture(f"data:image/png;base64,{png}") == f"data:image/png;base64,{png}"
    assert picture(f"data:image/jpeg;base64,{png}").startswith("data:image/png;")  # the bytes decide the type, not the label
    webp = base64.b64encode(b"RIFF\0\0\0\0WEBPVP8 ").decode()
    assert picture(f"data:image/webp;base64,{webp}").startswith("data:image/webp;")
    for bad in (None, "", "hello", f"data:text/plain;base64,{base64.b64encode(b'hello').decode()}", "data:image/png;base64,@@@",
                f"data:image/png;base64,{base64.b64encode(b'GIF89a' + bytes(IMAGE_MAX)).decode()}"):
        try:
            picture(bad)
            raise AssertionError(f"accepted {str(bad)[:40]}")
        except Bad:
            pass
    assert field({"t": "  hi "}, "t", 10) == "hi" and field({}, "t", 10, required=False) == "" and field({"t": "abcdef"}, "t", 3) == "abc"
    for bad in ({}, {"t": " "}, {"t": 5}):
        try:
            field(bad, "t", 10)
            raise AssertionError(bad)
        except Bad:
            pass
    three = '```json\n[{"q": "Q1", "a": "A1"}, {"q": "Q2", "a": "A2"}, {"q": "Q3", "a": "A3"}, {"q": "Q4", "a": "A4"}]\n```'
    assert [i["q"] for i in quizzed(three)] == ["Q1", "Q2", "Q3"]
    assert quizzed('[{"q": "Q1", "a": "A1"}, {"q": "Q2"}, 7]') is None and quizzed("no json") is None and quizzed("[1, 2") is None
    page = quiz_html([{"q": "Is <b> bold?", "a": "Yes & no"}] * 3)
    assert page.count("<details>") == 3 and "&lt;b&gt;" in page and "Yes &amp; no" in page and "<b>" not in page
    print("ok")


if __name__ == "__main__":
    if sys.argv[1:] == ["--selftest"]:
        sys.exit(selftest())
    print(f"Kepler (powered by yay) on http://127.0.0.1:{PORT}")
    if parent := os.environ.get("OMNILENS_PID"):  # started by OmniLens: exit if it dies without stopping us
        threading.Thread(target=watch, args=(int(parent),), daemon=True).start()
    ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
