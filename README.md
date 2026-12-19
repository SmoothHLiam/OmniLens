# OmniLens

A Mac app of small AI tools that run on your own Mac. Each tool set is a **lens**. Every lens is powered by one of the local brains of [yay](https://github.com/SmoothHLiam/yay), a terminal assistant that runs models through [LM Studio](https://lmstudio.ai). The thinking happens on-device, and each lens tells you exactly what, if anything, leaves your Mac.

OmniLens is built to be made your own:
- **Write a lens** for whatever you need. A lens is a folder with one Python file and a short `lens.json`, and the [starter lens](lenses/starter/) works as soon as you copy it into yay's folder.
- **Share your lens** with everyone through this repo.
- **Fork OmniLens** into your own version, with your own lenses, name and look.

![OmniLens home, listing the Triangulum and Kepler lenses](docs/home.png)

## The lenses

### Triangulum, on Puck

Six quick tools for words, ideas and everyday problems. Triangulum runs on Puck, yay's fastest brain, at about 180 tokens a second.

| Tool | What you give it | What you get |
|---|---|---|
| Special quotes from Puck | What you're doing | A real quote found on the web, with its source, or one Puck makes up and signs. A coin flip decides which. |
| Next step | What you're stuck on | Three tiny next steps, the first doable right now |
| Word triangle | One word | Its origin, from a web search with a link, plus its denotation and its connotation |
| Name it | A project or app | Five names, each with what it means |
| Tool fetcher | A specific problem | Three to five tools that solve it, each with a reason and a link to its own site |
| Fact check | A claim | A verdict judged only from web search results, with a source |

Quote, word triangle, tool fetcher and fact check search the web through [Exa](https://exa.ai)'s hosted search, which needs no account or key. The search query is sent to Exa; nothing else is.

![The Triangulum lens](docs/triangulum.png)

### Kepler, on Somnium

Four tools for understanding a picture, a topic or your own reasoning. Kepler runs on Somnium, yay's teacher brain (Gemma 4 12B, about 30 tokens a second), which can read images. Kepler does no web search, so **nothing you type or upload leaves your Mac**.

| Tool | What you give it | What you get |
|---|---|---|
| Explain this picture | A png, jpg, gif or webp under 10 MB, chosen or dropped in, plus an optional question | A step-by-step explanation in plain words |
| Teach me | A topic and what you already know | A short lesson that builds from there, with one analogy and one question to check you understood |
| Quiz me | A topic | Three questions, each answer hidden until you open it |
| Check my reasoning | A problem and your answer | Whether it's right, where the reasoning went wrong and why, with the correct working |

![The Kepler lens](docs/kepler.png)

## Make your own lens

A lens is a tool set you design: a page with one or more tools, run by the yay brain you pick. If there's a small job you keep asking an AI to do, you can make it a lens. Everything below is what Triangulum and Kepler do, and the starter lens does all of it already.

### What makes something a lens

- **One Python file** at `yay/<name>/<name>.py`, using only Python's standard library. It imports `yay.py` from the folder above, for yay's brain list, LM Studio setup and downloader.
- **A web page on its own port**, served on `127.0.0.1` only. The page's `<title>` starts with the lens's name. That's how OmniLens tells your lens from some other server on the same port.
- **Tools as `POST /api/<tool>`.** Each one takes what the person typed and returns the answer as text.
- **Runs one model call at a time**, on a threaded server, so the page stays responsive while the brain works.
- **Exits when OmniLens does.** OmniLens passes its process ID as `OMNILENS_PID`, and the lens checks for it every 2 seconds.
- **A `lens.json` beside the Python file.** It tells OmniLens the lens's name, port, tools and what leaves the Mac. OmniLens lists every folder in yay's folder that has one.
- **A `--selftest`** that checks the lens without a model.

### Build one in five steps

1. **Copy the starter into yay's folder** and give it your lens's name:

   ```bash
   cp -R OmniLens/lenses/starter yay/haiku && mv yay/haiku/starter.py yay/haiku/haiku.py
   ```

2. **Set three lines** at the top of the file:

   ```python
   NAME = "Haiku"   # the page title must start with this
   PORT = 8771      # a free port: see "Ports in use" below
   BRAIN = "Puck"   # which yay brain runs it: see "Pick a brain" below
   ```

   Then change the `<title>` and heading in `PAGE` to your lens's name.

3. **Write your tools.** A tool is a prompt and a function, listed in `TOOLS`, with a form on the page that posts to it:

   ```python
   HAIKU = """Write one haiku about what the person names: three lines, 5, 7 and 5 syllables. Plain text, nothing else."""

   def haiku(text):
       return ask(HAIKU, text)

   TOOLS = {"/api/haiku": haiku}
   ```

   ```html
   <form data-api="/api/haiku"><input required placeholder="autumn rain"><button>Write it</button></form><output></output>
   ```

4. **Run it on its own** until the answers are good:

   ```bash
   python3 yay/haiku/haiku.py --selftest
   ```

   ```bash
   python3 yay/haiku/haiku.py
   ```

   Then open http://127.0.0.1:8771. The selftest checks that the title starts with `NAME` and that every tool has a form.

5. **Add a `lens.json`.** The starter's copy is already in your folder. Change it to describe your lens:

   ```json
   {
     "id": "haiku",
     "name": "Haiku",
     "symbol": "leaf",
     "tagline": "A haiku about anything.",
     "summary": "Name a thing, a feeling or a moment and get a haiku about it.",
     "brain": "Puck · LFM2.5 8B-A1B · about 180 tokens a second",
     "privacy": "Puck thinks on this Mac and Haiku does no web search, so nothing you type leaves this Mac.",
     "script": "haiku.py",
     "port": 8771,
     "tools": [
       { "name": "Haiku", "detail": "Name anything and get three lines about it." }
     ]
   }
   ```

   Then reopen OmniLens, or press **Check Again** on its homepage. There's nothing to rebuild. This needs OmniLens 1.1 or newer.

   - Every field is required. `name` and `port` must match `NAME` and `PORT` in your Python file.
   - `id` is lowercase letters, digits, hyphens and underscores, and no two lenses can share an `id` or a `port`.
   - `symbol` is any [SF Symbol](https://developer.apple.com/sf-symbols/) name, shown in the sidebar.
   - `script` is the Python file's path inside your lens's folder.

   If something in `lens.json` is wrong, the homepage names the folder and says what to fix. Triangulum and Kepler are listed first, then the other lenses by name.

### Pick a brain

These are yay's brains. Any of them can run a lens except Frontier 2, which yay starts itself outside LM Studio. A lens downloads nothing itself. Download a brain once from inside yay with `/model <name>`, which shows the size and asks first.

| Brain | Model | Size | Speed | Reads images | Good for |
|---|---|---|---|---|---|
| Puck | LFM2.5 8B-A1B | 5.2 GB | ~180 tok/s | | Instant answers and quick drafts; knows the least |
| Cyber | Attestor 4.4 3B | 3.3 GB | ~65 tok/s | | Security questions about pasted code, logs and configs |
| Spark | Qwen3.5 9B | 6.0 GB | ~60 tok/s | yes | Quick everyday work |
| Somnium | Gemma 4 12B | 7.2 GB | ~30 tok/s | yes | Teaching and explaining |
| Frontier | Qwen3.6 35B-A3B | 15.4 GB | ~85 tok/s | | yay's default all-rounder: code, writing, research, planning |
| Cyber+ | RavenX CyberAgent 35B | 15.4 GB | ~70 tok/s | | Security work that needs more depth than Cyber |
| Sage | Qwen3.8 27B | 14.3 GB | ~22 tok/s | yes | The hardest problems, when being right beats being fast |

Speeds were measured on an M5 Pro. Lens brains load alongside whatever yay itself is using, so on a 24 GB Mac stick to the smaller brains, or quit yay first. LM Studio may load a brain even when memory is short, and then everything slows down while the Mac swaps.

### What we learned building Triangulum and Kepler

- **Small brains are unreliable at calling tools.** Offered a web search tool, Puck used it once in 15 tries, and its output format fell apart while it had the tool. Run searches in your own code and give the brain the results; Triangulum's `search()` shows how, using yay's built-in Exa client.
- **Ask for JSON, then check it.** Ask the brain for a fixed shape, parse it, and throw away anything malformed or invented. For example, Triangulum drops any tool name or link that doesn't appear in its search results.
- **Put the format in code, not the prompt.** Let the brain write the words, and have your code add the labels, numbering and sources. Small brains copy example text from prompts word for word.
- **Show model output as text, never as HTML.** If you need HTML (Kepler's quiz), build it yourself and escape every string the brain gave you.
- **Check uploads by their bytes.** Kepler checks each image's real file type and size on the server, whatever the page claimed.
- **Say what leaves the Mac.** If a tool searches the web, the page and your `privacy` line say so.

### Ports in use

| Port | Lens |
|---|---|
| 8765 | Triangulum |
| 8766 | Kepler |
| 8770 | Starter |

Pick any other free port for yours. If you share your lens here, add it to this table in the same pull request.

## Share your lens

Open a pull request that adds:
- your lens folder under `lenses/`, with its `lens.json`,
- a short section and a screenshot in this README,
- its row in the ports table.

Before you send it, check:

- [ ] It uses only Python's standard library and binds to `127.0.0.1` only.
- [ ] `--selftest` passes, and every tool was tried against its real brain.
- [ ] The `privacy` line is true: it names anything that leaves the Mac, and to whom.
- [ ] There are no API keys, tokens or personal details in the code or screenshots.
- [ ] Model output is shown as text, or escaped if it must be HTML.
- [ ] The port is free in the table above.

You can also keep your lens in your own repository. Anyone can use it by copying the folder into their yay folder and reopening OmniLens.

A lens is a program that runs with your access to your Mac, so read the code of any lens you get from someone else before you open it.

## Make your own OmniLens

Fork this repo to make a version that's yours. You might want only the lenses you use, a different name, or a different look.

- **Choose your lenses:** OmniLens shows the lens folders that are in your yay folder, so no code changes are needed. The order is set in `findLenses` in [Sources/OmniLensCore/Lens.swift](Sources/OmniLensCore/Lens.swift).
- **Change the look:** colours and corner radius live in [Sources/OmniLens/Theme.swift](Sources/OmniLens/Theme.swift). The icon is drawn by [tools/make-icon.swift](tools/make-icon.swift). [DESIGN.md](DESIGN.md) says why things look the way they do; update it to match your choices.
- **Install it beside OmniLens without replacing it:**
  - Change `CFBundleIdentifier` in [Info.plist](Info.plist), e.g. to `com.yourname.mylens`. Without that, macOS treats your version as OmniLens.
  - Change `CFBundleName` and `CFBundleDisplayName` to your app's name.
  - Change the window title in `OmniLensApp.swift` and the heading in `HomeView.swift`.
  - After `./build.sh`, rename `build/OmniLens.app` to your app's name.
  - Both versions write lens logs to `~/Library/Logs/OmniLens/`. If both are open, the second one to open a lens reuses the server the first one started.

## What you need

- An Apple Silicon Mac with macOS 14 or newer. Triangulum and Kepler's two brains together take about 12 GB: Puck is 5.2 GB and Somnium is 7.2 GB.
- [yay](https://github.com/SmoothHLiam/yay), installed as its README says. That also means LM Studio, with its `lms` command at `~/.lmstudio/bin/lms`.
- Python 3, which yay needs anyway.

OmniLens checks for yay every time it opens. It looks for the `yay` command in `~/.local/bin`, `/opt/homebrew/bin` and `/usr/local/bin`, then on your shell's `PATH`, and needs `yay.py` beside it. If yay isn't there, the homepage says so and tells you how to install it.

## Install

1. **Install yay** and check it runs:

   ```bash
   git clone https://github.com/SmoothHLiam/yay.git
   ```

   ```bash
   chmod +x yay/yay.py && mkdir -p ~/.local/bin && ln -s "$PWD/yay/yay.py" ~/.local/bin/yay
   ```

2. **Put the lenses in yay's folder.** Each lens imports `yay.py` from the folder above its own:

   ```bash
   git clone https://github.com/SmoothHLiam/OmniLens.git
   ```

   ```bash
   cp -R OmniLens/lenses/triangulum OmniLens/lenses/kepler yay/
   ```

   **Updating from 1.0?** Run `git pull` in your OmniLens clone and copy them again. OmniLens 1.1 only lists folders with a `lens.json`, which the 1.0 lenses didn't have.

3. **Download the two brains once**, from inside yay. Run `yay`, type `/model puck`, then `/model somnium`. yay shows each download's size and asks first. A lens opened from OmniLens can't answer that question, so it won't download a brain for you.

4. **Install OmniLens.** Download `OmniLens-1.1.dmg` from [Releases](https://github.com/SmoothHLiam/OmniLens/releases), open it and drag OmniLens into Applications.

   OmniLens is ad-hoc signed and not notarized by Apple, so the first time you open it macOS says it can't check it for malware. Open **System Settings → Privacy & Security**, scroll down to the message about OmniLens and click **Open Anyway**. Alternatively, clear the download flag yourself:

   ```bash
   xattr -dr com.apple.quarantine /Applications/OmniLens.app
   ```

   If your yay folder is inside Documents, Desktop or Downloads, macOS may also ask whether OmniLens can access that folder. Allow it: OmniLens has to read yay's folder to find your lenses, and it waits on "Checking for yay…" until you answer.

## How it works

- **OmniLens finds lenses when it opens.** It lists every folder in yay's folder that has a `lens.json`.
- **It starts a lens when you open it.** It runs the lens's Python file, waits for the lens's page on its port, and shows it in the window. Links that leave the lens open in your browser.
- **Stopping:** OmniLens stops the lens when you quit, and the lens also exits by itself if OmniLens crashes.
- **Reuse:** a lens you started yourself in a terminal is reused and left running.
- **Failures:** if a lens fails to start or stops, OmniLens shows the end of its log and a Try Again button. The full log is in `~/Library/Logs/OmniLens/`.
- **Brains:** each lens loads its brain in LM Studio under its own name (`triangulum`, `kepler`) with a one-hour idle timeout, so the brain yay itself is using is left alone. If the same brain is already loaded, the lens reuses it.
- **Standalone:** you can use any lens without OmniLens. Run `python3 yay/triangulum/triangulum.py` and open http://127.0.0.1:8765.

## Build from source

Needs Xcode (Swift 6).

```bash
./build.sh
```

This runs the tests and builds `build/OmniLens.app`, ad-hoc signed.

```bash
./make-dmg.sh
```

This does the same, then packs the app into `build/OmniLens-<version>.dmg`. It needs [create-dmg](https://github.com/create-dmg/create-dmg): `brew install create-dmg`.

## License

MIT
