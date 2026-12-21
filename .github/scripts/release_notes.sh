#!/usr/bin/env bash
# Usage: release_notes.sh <new zip> <new tag> <asset prefix> <notes out>
# Writes release notes: changes since the previous release, and whether
# the update needs a game restart (new files or a changed .toc) or only /reload.
set -euo pipefail
zip="$1"; tag="$2"; prefix="$3"; out="$4"

prev=$(gh release list --limit 30 --json tagName,isDraft \
  -q '.[] | select(.isDraft | not) | .tagName' | grep -vx "$tag" | head -n 1 || true)

restart="no"
if [ -n "$prev" ]; then
  tmp=$(mktemp -d)
  if gh release download "$prev" -p "${prefix}-*.zip" -D "$tmp" >/dev/null 2>&1; then
    old=$(ls "$tmp"/*.zip | head -n 1)
    unzip -Z1 "$old" | grep -v '/$' | sort > "$tmp/old.txt"
    unzip -Z1 "$zip" | grep -v '/$' | sort > "$tmp/new.txt"
    if [ -n "$(comm -13 "$tmp/old.txt" "$tmp/new.txt")" ]; then restart="yes"; fi
    for toc in $(grep -i '\.toc$' "$tmp/new.txt"); do
      if [ "$(unzip -p "$zip" "$toc" | sha1sum)" != "$(unzip -p "$old" "$toc" 2>/dev/null | sha1sum)" ]; then
        restart="yes"
      fi
    done
  fi
  changes=$(git log --no-merges --pretty='- %s' "$prev..HEAD" 2>/dev/null | grep -v -i 'auto release' || true)
else
  changes="- Pierwsze wydanie"
fi
[ -n "$changes" ] || changes="- Drobne zmiany"

{
  echo "## Zmiany"
  echo "$changes"
  echo
  if [ "$restart" = "yes" ]; then
    echo "⚠ **Po aktualizacji wyłącz i włącz grę ponownie** (nowe pliki lub zmieniony .toc)."
  else
    echo "Po aktualizacji wystarczy **/reload** w grze."
  fi
  echo
  echo "<!-- restart: $restart -->"
} > "$out"
cat "$out"
