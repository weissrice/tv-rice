#!/usr/bin/env bash
# Publishes a release: commits, tags vX.Y.Z (from hypr/VERSION), and pushes to GitHub.
# Run from the root of your repo clone.
set -euo pipefail

v="$(tr -d '[:space:]' < hypr/VERSION)"
[[ $v =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "hypr/VERSION must look like 1.2.3"; exit 1; }
git rev-parse "v$v" >/dev/null 2>&1 && { echo "Tag v$v already exists. Bump hypr/VERSION first."; exit 1; }

grep -q "^## $v" CHANGELOG.md || { echo "Add a '## $v' section to CHANGELOG.md first."; exit 1; }

# Files that belong to an older version (left over after unpacking a newer zip over the repo):
# hypr/FILES lists what this version has.
if [ -s hypr/FILES ]; then
    extra=()
    while IFS= read -r f; do
        grep -qxF "${f#hypr/}" hypr/FILES || extra+=("$f")
    done < <(git ls-files hypr; find hypr -type f)
    mapfile -t extra < <(printf '%s\n' "${extra[@]}" | grep -v '^$' | grep -vx 'hypr/settings.conf' | sort -u)
    if ((${#extra[@]})); then
        echo "These files aren't part of v$v anymore:"
        printf '  %s\n' "${extra[@]}"
        read -rp "Remove them? [Y/n] " a
        if [[ ! $a =~ ^[Nn] ]]; then
            for f in "${extra[@]}"; do git rm -q --cached "$f" 2>/dev/null || true; rm -f "$f"; done
        fi
    fi
fi

echo "This will commit, tag v$v, and push."
read -rp "Continue? [y/N] " a
[[ $a =~ ^[Yy] ]] || { echo "Cancelled."; exit 0; }

git remote get-url origin >/dev/null 2>&1 || { echo "No 'origin' remote. Run: git remote add origin https://github.com/OWNER/NAME.git"; exit 1; }

git add -A
git commit -m "Release v$v" || true
git push -u origin HEAD
git tag "v$v"
git push origin "v$v"
echo "Released v$v."
