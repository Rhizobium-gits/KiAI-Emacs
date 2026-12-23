#!/bin/sh
# Build the site of kiAI Emacs into docs/, print the cheatsheet and the
# command catalog to PDF, and the cheatsheet's pages to PNG for the README.
#
#   site/build.sh
#
# Needs /Applications/Emacs.app (or EMACS=...), Google Chrome (or
# CHROME=...) for the PDFs, and Ghostscript (gs) for the PNGs.  Without
# them, the pages are still built.
#
# Copyright (C) 2026 Auralune
# This file is not part of GNU Emacs.  GPL 3 or later: see COPYING.

set -e
cd "$(dirname "$0")/.."

EMACS=${EMACS:-/Applications/Emacs.app/Contents/MacOS/Emacs}
CHROME=${CHROME:-"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"}

"$EMACS" -Q --batch -L emacs -L emacs/lisp -l site/build.el 2>&1 | grep -v '^Loading'

# kiAI's icon (macos/kiai-icon.png, the one of the app) for the pages: the
# icon itself, and the favicon, which is its square without the margin.
if command -v sips >/dev/null 2>&1; then
  sips -z 256 256 macos/kiai-icon.png --out docs/kiai-icon.png >/dev/null
  sips -c 824 824 macos/kiai-icon.png --out docs/favicon.png >/dev/null
  sips -z 64 64 docs/favicon.png >/dev/null
  echo "wrote docs/kiai-icon.png, docs/favicon.png"
fi

# Chrome now and then exits with an error after it has written the
# file (seen with the display asleep): what counts is the file.
print_pdf () {
  rm -f "docs/$2"
  "$CHROME" --headless=new --disable-gpu --no-pdf-header-footer \
    --print-to-pdf="$PWD/docs/$2" "file://$PWD/docs/$1" 2>/dev/null || true
  if [ ! -s "docs/$2" ]; then
    echo "Chrome did not write docs/$2" >&2
    exit 1
  fi
  echo "wrote docs/$2"
}

if [ -x "$CHROME" ]; then
  print_pdf catalog.html kiai-emacs-commands.pdf
  print_pdf catalog-ja.html kiai-emacs-commands-ja.pdf
  print_pdf cheatsheet.html kiai-emacs-cheatsheet.pdf
  print_pdf cheatsheet-ja.html kiai-emacs-cheatsheet-ja.pdf
else
  echo "Chrome not found: the PDFs were not printed" >&2
fi

# The cheatsheet's pages as pictures, for the README and the home page.
if command -v gs >/dev/null 2>&1 && [ -f docs/kiai-emacs-cheatsheet.pdf ]; then
  for name in kiai-emacs-cheatsheet kiai-emacs-cheatsheet-ja; do
    gs -q -dNOPAUSE -dBATCH -dSAFER -sDEVICE=png16m -r300 -dDownScaleFactor=2 \
       -dTextAlphaBits=4 -dGraphicsAlphaBits=4 \
       -sOutputFile="docs/$name-%d.png" "docs/$name.pdf"
    echo "wrote docs/$name-1.png, docs/$name-2.png"
  done
else
  echo "gs not found: the cheatsheet pictures were not made" >&2
fi
