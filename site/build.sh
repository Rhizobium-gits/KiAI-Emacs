#!/bin/sh
# Build the site of kiAI Emacs into docs/, and print the command catalog to PDF.
#
#   site/build.sh
#
# Needs /Applications/Emacs.app (or EMACS=...) and Google Chrome (or
# CHROME=...) for the PDFs.  Without Chrome, the pages are still built.
#
# Copyright (C) 2026 Auralune
# This file is not part of GNU Emacs.  GPL 3 or later: see COPYING.

set -e
cd "$(dirname "$0")/.."

EMACS=${EMACS:-/Applications/Emacs.app/Contents/MacOS/Emacs}
CHROME=${CHROME:-"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"}

"$EMACS" -Q --batch -L emacs -L emacs/lisp -l site/build.el 2>&1 | grep -v '^Loading'

if [ -x "$CHROME" ]; then
  for lang in en ja; do
    if [ "$lang" = en ]; then page=catalog.html pdf=kiai-emacs-commands.pdf
    else page=catalog-ja.html pdf=kiai-emacs-commands-ja.pdf; fi
    "$CHROME" --headless=new --disable-gpu --no-pdf-header-footer \
      --print-to-pdf="$PWD/docs/$pdf" "file://$PWD/docs/$page" 2>/dev/null
    echo "wrote docs/$pdf"
  done
else
  echo "Chrome not found: the PDFs were not printed" >&2
fi
