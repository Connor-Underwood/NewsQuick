#!/usr/bin/env bash
# md-to-pdf.sh — convert a markdown report to PDF via pandoc + Chrome headless
# usage: md-to-pdf.sh <input.md> <output.pdf>
set -euo pipefail

INPUT="${1:?usage: md-to-pdf.sh <input.md> <output.pdf>}"
OUTPUT="${2:?usage: md-to-pdf.sh <input.md> <output.pdf>}"

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TEMPLATE="$PROJECT_DIR/templates/report.html"
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"

if [[ ! -f "$INPUT" ]]; then
  echo "error: input file not found: $INPUT" >&2
  exit 1
fi
if [[ ! -x "$CHROME" ]]; then
  echo "error: Chrome not found at $CHROME" >&2
  exit 1
fi

TMPHTML="$(mktemp -t newsquick-report.XXXXXX).html"
trap 'rm -f "$TMPHTML"' EXIT

# markdown -> styled HTML
pandoc "$INPUT" \
  --from=gfm \
  --to=html5 \
  --standalone \
  --template="$TEMPLATE" \
  --metadata title="NewsQuick Daily Briefing" \
  --output="$TMPHTML"

# HTML -> PDF via Chrome headless
"$CHROME" \
  --headless=new \
  --disable-gpu \
  --no-pdf-header-footer \
  --print-to-pdf="$OUTPUT" \
  --print-to-pdf-no-header \
  --virtual-time-budget=10000 \
  "file://$TMPHTML" >/dev/null 2>&1

if [[ ! -s "$OUTPUT" ]]; then
  echo "error: PDF generation produced empty output" >&2
  exit 1
fi

echo "wrote $OUTPUT ($(stat -f%z "$OUTPUT") bytes)"
