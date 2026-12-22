#!/bin/bash
# Copyright (C) 2026 Auralune
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program.  If not, see <https://www.gnu.org/licenses/>.

# Build kiAI Emacs.app: the GNU Emacs of an installed Emacs.app, started with
# kiAI's Emacs Lisp as its init directory, under kiAI's name and icon
# (macos/kiai-icon.png).  Emacs itself is not modified.  kiAI is all Emacs
# Lisp (the kernel too), so there is nothing to build but this small
# launcher in C.
#
#   scripts/make-app.sh               build dist/kiAI Emacs.app
#   scripts/make-app.sh --install     build it and move it to /Applications
#                                     (~/Applications if that is not writable)
#   scripts/make-app.sh --install=DIR build it and move it to DIR
#   scripts/make-app.sh --dev         link Resources/kiai to emacs/ in this
#                                     checkout instead of copying it, so that
#                                     edits there show on the next start
#
#   EMACS_APP=/path/to/Emacs.app      where to take GNU Emacs from (default
#                                     /Applications/Emacs.app, as distributed
#                                     by emacsformacosx.com; Emacs 29.1 or later)
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
emacs_app=${EMACS_APP:-/Applications/Emacs.app}
app_name="kiAI Emacs"
out="$root/dist/$app_name.app"
install=""
dev=0
for a in "$@"; do
  case $a in
    --install) if [ -w /Applications ]; then install=/Applications; else install=$HOME/Applications; fi ;;
    --install=*) install=${a#--install=} ;;
    --dev) dev=1 ;;
    -h|--help) sed -n '/^# Build kiAI Emacs.app/,/^set -euo/{/^set -euo/!p;}' "$0"; exit 0 ;;
    *) echo "make-app.sh: unknown option $a" >&2; exit 2 ;;
  esac
done

[ -x "$emacs_app/Contents/MacOS/Emacs" ] || {
  echo "make-app.sh: no Emacs at $emacs_app (get it from https://emacsformacosx.com, or set EMACS_APP)" >&2
  exit 1
}
pb=/usr/libexec/PlistBuddy
version=$(sed -n 's/^(defconst kiai-version "\(.*\)"/\1/p' "$root/emacs/kiai-base.el" | head -1)
emacs_version=$($pb -c 'Print CFBundleShortVersionString' "$emacs_app/Contents/Info.plist")

echo "== GNU Emacs $emacs_version from $emacs_app"
rm -rf "$out"
mkdir -p "$root/dist"
# Without extended attributes: the copy is assembled here, so it should not
# carry the download marks of the Emacs.app it is made from.
ditto --noextattr --noqtn "$emacs_app" "$out"
c=$out/Contents
rm -rf "$c/_CodeSignature"
# The universal Emacs.app carries binaries for several Macs; keep this one's.
case $(uname -m) in
  arm64) rm -rf "$c"/MacOS/*-x86_64-* ;;
  x86_64) rm -rf "$c"/MacOS/*-arm64-* ;;
esac
# Links that pointed into a removed variant now point to the kept one.
find "$c/MacOS" -type l | while read -r link; do
  [ -e "$link" ] && continue
  dir=$(basename "$(dirname "$(readlink "$link")")")      # e.g. libexec-x86_64-10_12
  kept=$(ls -d "$c/MacOS/${dir%%-*}"-*/ 2>/dev/null | head -1)
  if [ -n "$kept" ] && [ -e "$kept$(basename "$link")" ]; then
    ln -sf "../$(basename "$kept")/$(basename "$link")" "$link"
  else
    rm -f "$link"
  fi
done

echo "== kiAI $version"
xcrun clang -O2 -Wall -mmacosx-version-min=11.0 -o "$c/MacOS/kiai-emacs" "$root/macos/launcher.c"
cp "$root/bin/kiai" "$c/MacOS/bin/kiai"   # Emacs puts MacOS/bin on its PATH
lisp=$c/Resources/kiai
if [ "$dev" = 1 ]; then
  ln -s "$root/emacs" "$lisp"
else
  mkdir -p "$lisp/lisp" "$lisp/i18n"
  cp "$root/emacs/early-init.el" "$root/emacs/init.el" "$root"/emacs/kiai*.el "$lisp/"
  cp "$root"/emacs/lisp/*.el "$lisp/lisp/"
  cp "$root"/emacs/i18n/*.el "$lisp/i18n/"
  # Compiled with the Emacs it was copied from: the copy runs only once signed.
  "$emacs_app/Contents/MacOS/Emacs" -Q --batch -L "$lisp" -L "$lisp/lisp" \
    --eval "(progn (defvar kiai-distribution-directory \"$lisp/\")
                   (defvar kiai-user-directory (expand-file-name \"~/.kiai/\"))
                   (defvar kiai-state-directory (expand-file-name \"~/.kiai/emacs/\")))" \
    -f batch-byte-compile "$lisp"/kiai*.el "$lisp"/lisp/*.el "$lisp"/i18n/*.el "$lisp/init.el"
fi
cp "$root/macos/Credits.html" "$c/Resources/Credits.html"
# kiAI's icon, in every size macOS asks for, made with the tools of macOS.
iconset=$(mktemp -d)/kiai.iconset
mkdir -p "$iconset"
for n in 16 32 128 256 512; do
  sips -z $n $n "$root/macos/kiai-icon.png" --out "$iconset/icon_${n}x${n}.png" >/dev/null
  sips -z $((n * 2)) $((n * 2)) "$root/macos/kiai-icon.png" --out "$iconset/icon_${n}x${n}@2x.png" >/dev/null
done
iconutil -c icns -o "$c/Resources/kiai.icns" "$iconset"
rm -rf "$(dirname "$iconset")"
cat > "$c/Resources/English.lproj/InfoPlist.strings" <<STRINGS
CFBundleName = "kiAI Emacs";
CFBundleDisplayName = "kiAI Emacs";
CFBundleShortVersionString = "$version";
CFBundleGetInfoString = "kiAI Emacs $version (GNU Emacs $emacs_version)";
NSHumanReadableCopyright = "GNU Emacs $emacs_version: Copyright (C) Free Software Foundation, Inc. GPL-3.0-or-later.";
STRINGS
plist=$c/Info.plist
$pb -c "Set :CFBundleExecutable kiai-emacs" \
    -c "Set :CFBundleName \"kiAI Emacs\"" \
    -c "Set :CFBundleIdentifier tech.auralune.kiai-emacs" \
    -c "Set :CFBundleShortVersionString $version" \
    -c "Set :CFBundleVersion $version" \
    -c "Set :CFBundleGetInfoString \"kiAI Emacs $version (GNU Emacs $emacs_version)\"" \
    -c "Set :CFBundleIconFile kiai" \
    "$plist"
$pb -c "Delete :CFBundleURLTypes" "$plist" 2>/dev/null || true   # not a mail client
$pb -c "Add :CFBundleDisplayName string \"kiAI Emacs\"" "$plist" 2>/dev/null || $pb -c "Set :CFBundleDisplayName \"kiAI Emacs\"" "$plist"

echo "== signing (ad hoc, for this Mac)"
# Emacs's launcher was signed together with Emacs.app's Info.plist, which
# kiAI changes, so it is signed again along with kiAI's launcher and its
# `kiai' command (a shell script, signed like the rest of Contents/MacOS).
codesign --force --sign - "$c/MacOS/Emacs" "$c/MacOS/bin/kiai" "$c/MacOS/kiai-emacs"
codesign --force --sign - "$out"
if [ "$dev" = 0 ]; then codesign --verify --strict "$out"; fi

if [ -n "$install" ]; then
  mkdir -p "$install"
  rm -rf "$install/$app_name.app"
  mv "$out" "$install/$app_name.app"
  out="$install/$app_name.app"
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$out"
fi
du -sh "$out" | sed 's/^/== done: /'
