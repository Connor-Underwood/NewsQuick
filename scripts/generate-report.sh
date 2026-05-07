#!/usr/bin/env bash
# generate-report.sh — daily entry point. Spawns a fresh Claude Code agent
# to research, write, and PDF-render today's news briefing.
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOG_DIR="$PROJECT_DIR/logs"
mkdir -p "$LOG_DIR"

# Use $HOME and load user PATH so claude/pandoc/Chrome are reachable under launchd
export PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:$PATH"

REPORT_DATE="$(date '+%Y-%m-%d')"
LOG_FILE="$LOG_DIR/$REPORT_DATE.log"
PDF_PATH="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/reports/$REPORT_DATE.pdf"

# Idempotency: if today's report already exists, exit. This lets launchd fire
# multiple times per day (catch-up if the Mac was asleep at 8am) without
# regenerating. Pass --force as the second arg to override.
FORCE=""
STYLE_ARG="${1:-}"
if [[ "$STYLE_ARG" == "--force" || "${2:-}" == "--force" ]]; then
  FORCE="1"
  [[ "$STYLE_ARG" == "--force" ]] && STYLE_ARG=""
fi

if [[ -z "$FORCE" && -s "$PDF_PATH" ]]; then
  {
    echo "=== NewsQuick skip: $REPORT_DATE ==="
    echo "Reason: today's PDF already exists ($PDF_PATH)"
    echo "At: $(date '+%Y-%m-%d %H:%M:%S %Z')"
    echo
  } >> "$LOG_FILE"
  exit 0
fi

# Style rotation: 2-day cycle (journalistic ↔ casual) keyed off day-of-year.
# Calibrated so May 7, 2026 (day 127) lands on journalistic.
# Executive style is still supported via manual override.
DAY_OF_YEAR="$(date '+%j' | sed 's/^0*//')"
case $(( DAY_OF_YEAR % 2 )) in
  0) STYLE="casual" ;;
  1) STYLE="journalistic" ;;
esac

# Allow manual override: ./generate-report.sh executive|journalistic|casual [--force]
if [[ -n "$STYLE_ARG" ]]; then
  STYLE="$STYLE_ARG"
fi

DATE_LONG="$(date '+%A, %B %-d, %Y')"

cd "$PROJECT_DIR"

{
  echo "=== NewsQuick run: $REPORT_DATE ==="
  echo "Style: $STYLE"
  echo "Started: $(date '+%Y-%m-%d %H:%M:%S %Z')"
  echo "---"
} >> "$LOG_FILE"

PROMPT_BODY="$(cat "$PROJECT_DIR/prompts/daily-report.md")"

# Pass context via prompt header so the agent knows date + style.
FULL_PROMPT="REPORT_DATE=$REPORT_DATE
DATE_LONG=$DATE_LONG
STYLE=$STYLE

$PROMPT_BODY"

# Spawn the agent (headless, scoped to this project, auto-approved).
# Model: defaults to whatever you've configured. To override, set NEWSQUICK_MODEL.
MODEL_ARGS=()
if [[ -n "${NEWSQUICK_MODEL:-}" ]]; then
  MODEL_ARGS=(--model "$NEWSQUICK_MODEL")
fi

claude \
  -p "$FULL_PROMPT" \
  --add-dir "$PROJECT_DIR" \
  --permission-mode bypassPermissions \
  ${MODEL_ARGS[@]+"${MODEL_ARGS[@]}"} \
  >> "$LOG_FILE" 2>&1

EXIT=$?

PDF_PATH_FINAL="$PROJECT_DIR/reports/$REPORT_DATE.pdf"
PDF_OK=0
[[ -s "$PDF_PATH_FINAL" ]] && PDF_OK=1

{
  echo "---"
  echo "Exit: $EXIT"
  echo "Finished: $(date '+%Y-%m-%d %H:%M:%S %Z')"
  if [[ $PDF_OK -eq 1 ]]; then
    SIZE=$(stat -f%z "$PDF_PATH_FINAL")
    echo "PDF: reports/$REPORT_DATE.pdf ($SIZE bytes)"
  else
    echo "PDF: NOT FOUND"
  fi
  echo
} >> "$LOG_FILE"

# Notify on result.
if command -v terminal-notifier >/dev/null 2>&1; then
  if [[ $EXIT -eq 0 && $PDF_OK -eq 1 ]]; then
    terminal-notifier \
      -title "NewsQuick" \
      -subtitle "Today's briefing is ready" \
      -message "$REPORT_DATE · $STYLE style · click to open" \
      -open "file://$PDF_PATH_FINAL" \
      -sound Glass \
      -group newsquick \
      >/dev/null 2>&1 || true
  else
    terminal-notifier \
      -title "NewsQuick" \
      -subtitle "Generation failed" \
      -message "Exit $EXIT — see logs/$REPORT_DATE.log" \
      -open "file://$LOG_FILE" \
      -sound Basso \
      -group newsquick \
      >/dev/null 2>&1 || true
  fi
elif command -v osascript >/dev/null 2>&1; then
  if [[ $EXIT -eq 0 && $PDF_OK -eq 1 ]]; then
    osascript -e "display notification \"$REPORT_DATE · $STYLE style\" with title \"NewsQuick\" subtitle \"Today's briefing is ready\" sound name \"Glass\"" >/dev/null 2>&1 || true
  else
    osascript -e "display notification \"Exit $EXIT — see logs/$REPORT_DATE.log\" with title \"NewsQuick\" subtitle \"Generation failed\" sound name \"Basso\"" >/dev/null 2>&1 || true
  fi
fi

exit $EXIT
