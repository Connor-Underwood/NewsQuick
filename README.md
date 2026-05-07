# NewsQuick

A daily news briefing that lands as a PDF in `reports/` every morning at **8am local time**.

Each morning, macOS's launchd spawns a fresh `claude -p` agent that researches the last 24 hours of news, writes a 2–4 page markdown report, and renders it to PDF via Chrome headless.

## What it covers

- **AI / SoTA** (1–2 pages): models, papers, frameworks, infra, policy
- **Finance & markets** (~½ page)
- **World news** (~½ page)

Hard cap: 4 pages.

## Style rotation

The report style alternates daily between **journalistic** and **casual** so you can compare them. Executive style was dropped from rotation but is still available via manual override.

| Day-of-year mod 2 | Style |
|---|---|
| 0 | casual briefing |
| 1 | journalistic |

Force a style by passing it as an arg: `./scripts/generate-report.sh executive`.

## Layout

```
NewsQuick/
├── reports/                          # generated PDFs (yyyy-mm-dd.pdf)
├── archive/                          # markdown source for each report
├── prompts/daily-report.md           # the agent's instructions
├── templates/report.html             # CSS-styled HTML wrapper
├── scripts/
│   ├── generate-report.sh            # launchd entrypoint
│   └── md-to-pdf.sh                  # markdown → HTML → PDF
└── logs/                             # per-day run logs + launchd stdout/stderr
```

## Manual run

```bash
./scripts/generate-report.sh                       # use today's rotated style
./scripts/generate-report.sh executive             # force a style
./scripts/generate-report.sh --force               # regenerate today even if PDF exists
./scripts/generate-report.sh casual --force        # force style + regenerate
NEWSQUICK_MODEL=claude-sonnet-4-6 ./scripts/generate-report.sh   # override model
```

## Catch-up behavior

The script is **idempotent**: if today's PDF already exists, it exits in milliseconds. This lets launchd fire freely. The schedule:

- **Calendar fire** at 8:00am
- **`StartInterval` every 5 min** — catches wake-from-sleep within ~5 minutes
- **`RunAtLoad`** — fires on login / boot / agent reload

Whichever fires first while the Mac is awake generates the day's report; the rest no-op.

## Notifications

On successful generation, you get a clickable macOS banner via `terminal-notifier` — click it to open the PDF in Preview. On failure, you get an error notification that opens the run log.

If `terminal-notifier` is missing, falls back to `osascript display notification` (passive, not clickable).

## Schedule management

```bash
# load (already done at install)
launchctl load ~/Library/LaunchAgents/com.connorunderwood.newsquick.plist

# unload (pause)
launchctl unload ~/Library/LaunchAgents/com.connorunderwood.newsquick.plist

# fire it now (testing)
launchctl start com.connorunderwood.newsquick

# inspect
launchctl list | grep newsquick
```

## Tweaks

- **Topics or weighting:** edit `prompts/daily-report.md`
- **Visual style:** edit `templates/report.html`
- **Time of day:** edit the `Hour`/`Minute` keys in `~/Library/LaunchAgents/com.connorunderwood.newsquick.plist`, then `launchctl unload && launchctl load` it
- **Sources:** the prompt has an allowlist of trusted outlets — edit there

## Requirements

- `claude` CLI (any recent version)
- `pandoc` (`brew install pandoc`)
- Google Chrome at `/Applications/Google Chrome.app`
- Mac awake at 8am (launchd won't fire while asleep — it'll fire on the next wake; if you want catch-up runs, set `<key>StartCalendarInterval</key>` to a list of times or add `<key>RunAtLoad</key><true/>`)

## Notes

- Schedule uses **local time** so it tracks DST automatically — 8am EST in winter, 8am EDT in summer.
- The agent runs with `--permission-mode bypassPermissions` so it can write/run scripts unattended within this project. Scope is bounded by `--add-dir` to this directory.
- Logs land in `logs/YYYY-MM-DD.log` and `logs/launchd.{out,err}.log`.
