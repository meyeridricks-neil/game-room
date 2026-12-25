#!/bin/bash
# Refreshes the game list from the files in games/ and puts the site online.
#
#   ./publish.sh                    refresh the list and publish
#   ./publish.sh "Added a game"     same, with a note saved in the history
#   ./publish.sh --list             only refresh the list (nothing goes online)
#
# To add a game: drop its .html file into games/ and run this. The name on the
# home page comes from the file's <title>, the description from its
# <meta name="description">, and the picture from a .jpg or .png with the same
# name next to it (optional). The order is the order in games.json; new games
# go to the top, and you can reorder that file by hand.
set -euo pipefail
cd "$(dirname "$0")"

python3 - <<'PY'
import html, json, os, re

def tag(src, pattern):
    m = re.search(pattern, src, re.I | re.S)
    return html.unescape(m.group(1)).strip() if m else ''

try:
    old = json.load(open('games.json', encoding='utf-8'))
except (OSError, ValueError):
    old = []

found = {}
for name in sorted(os.listdir('games')):
    if not name.lower().endswith('.html'):
        continue
    src = open(os.path.join('games', name), encoding='utf-8', errors='replace').read(20000)
    stem = name[:-5]
    entry = {
        'file': name,
        'title': tag(src, r'<title>(.*?)</title>') or stem.replace('-', ' ').title(),
        'blurb': tag(src, r'<meta\s+name="description"\s+content="([^"]*)"'),
        'color': tag(src, r'<meta\s+name="theme-color"\s+content="([^"]*)"'),
    }
    for ext in ('.jpg', '.png'):
        if os.path.exists(os.path.join('games', stem + ext)):
            entry['thumb'] = stem + ext
            break
    found[name] = entry

kept = [found.pop(g['file']) for g in old if g.get('file') in found]
new = list(found.values())
games = new + kept
with open('games.json', 'w', encoding='utf-8') as f:
    json.dump(games, f, indent=2, ensure_ascii=False)
    f.write('\n')
for g in new:
    print('Added to the list:', g['title'])
print('Game list:', ', '.join(g['title'] for g in games) or '(empty)')
PY

if [ "${1:-}" = "--list" ]; then exit 0; fi

if [ ! -d .git ] || ! git remote get-url origin >/dev/null 2>&1; then
  echo "This folder is not connected to a website yet, so nothing was published."
  exit 0
fi

url=$(git remote get-url origin | sed -E 's#^https://github\.com/([^/]+)/([^/.]+)(\.git)?$#https://\1.github.io/\2/#')

git add -A
if ! git diff --cached --quiet; then
  git commit -q -m "${1:-Update games}"
fi
if [ -z "$(git log origin/main..HEAD --oneline 2>/dev/null)" ]; then
  echo "Nothing has changed since the last publish. The site is at:"
  echo "  $url"
  exit 0
fi
git push -q origin HEAD
echo "Published. The changes are live in about a minute at:"
echo "  $url"
