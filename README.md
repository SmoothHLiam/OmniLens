# OmniLens

A Mac app of small AI tools that run on your own Mac. Each tool set is a **lens**. Every lens is powered by one of the local brains of [yay](https://github.com/SmoothHLiam/yay), a terminal assistant that runs models through [LM Studio](https://lmstudio.ai). The thinking happens on-device, and each lens tells you exactly what, if anything, leaves your Mac.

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

## What you need

- An Apple Silicon Mac with macOS 14 or newer. The lenses' two brains together take about 12 GB: Puck is 5.2 GB and Somnium is 7.2 GB.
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

3. **Download the two brains once**, from inside yay. Run `yay`, type `/model puck`, then `/model somnium`. yay shows each download's size and asks first. A lens opened from OmniLens can't answer that question, so it won't download a brain for you.

4. **Install OmniLens.** Download `OmniLens-1.0.dmg` from [Releases](https://github.com/SmoothHLiam/OmniLens/releases), open it and drag OmniLens into Applications.

   OmniLens is ad-hoc signed and not notarized by Apple, so the first time you open it macOS says it can't check it for malware. Open **System Settings → Privacy & Security**, scroll down to the message about OmniLens and click **Open Anyway**. Alternatively, clear the download flag yourself:

   ```bash
   xattr -dr com.apple.quarantine /Applications/OmniLens.app
   ```

## How it works

- **A lens is a small web app in yay's folder.** It is one Python file using only the standard library. It borrows yay's brain list, LM Studio setup and, for Triangulum, its web search client. Each lens loads its brain in LM Studio under its own name (`triangulum`, `kepler`), with a one-hour idle timeout, so the brain yay itself is using is left alone.
- **OmniLens starts a lens when you open it.** It runs `python3 <yay folder>/<lens>/<lens>.py`, waits for the lens's page on its own port (Triangulum 8765, Kepler 8766), and shows it in the window. Links that leave the lens open in your browser.
  - **Stopping:** OmniLens stops the lens when you quit, and the lens also exits by itself if OmniLens crashes.
  - **Reuse:** a lens you started yourself in a terminal is reused and left running.
  - **Failures:** if a lens fails to start or stops, OmniLens shows the end of its log and a Try Again button. The full log is in `~/Library/Logs/OmniLens/`.
- **You can run a lens on its own, without OmniLens:** `python3 yay/triangulum/triangulum.py`, then open http://127.0.0.1:8765. Each lens has a `--selftest`.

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

## Adding a lens

1. Write the lens as one Python file at `yay/<name>/<name>.py`, on a port of its own. Copy Triangulum or Kepler: they show
   - loading a brain under its own identifier,
   - one page, with tools as `POST /api/<tool>`,
   - a threaded server whose tool calls run one at a time,
   - the `OMNILENS_PID` watch that makes it exit when OmniLens dies,
   - a `--selftest`.
   - The page's `<title>` must start with the lens's name. That's how OmniLens tells your lens from some other server on the same port.
2. Add an entry to `Lens.all` in [Sources/OmniLens/Lens.swift](Sources/OmniLens/Lens.swift). The homepage and sidebar list lenses in that order. Give it a name, an SF Symbol, the script path, the port, its tools, a line about its brain, and an honest line about what leaves the Mac.
3. Add a copy of the lens to `lenses/` so it ships with the source.

[DESIGN.md](DESIGN.md) has the look and the reasons behind it.

## License

MIT
