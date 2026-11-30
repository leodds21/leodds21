#!/usr/bin/env bash
# Rewrites the "Recently shipped" block in README.md with the latest releases.
set -euo pipefail

REPOS=("leodds21/website-scanner")
LIMIT=5

tmp="$(mktemp)"
failed=0
for repo in "${REPOS[@]}"; do
  gh api "repos/${repo}/releases?per_page=${LIMIT}" \
    --jq '.[] | select(.draft == false) | [.published_at, .name // .tag_name, .html_url, "'"${repo#*/}"'"] | @tsv' \
    >> "$tmp" || { echo "warning: could not read releases for ${repo}" >&2; failed=1; }
done

# A failed API call must not wipe the current list: keep the README as it is.
if [ "$failed" -ne 0 ]; then
  rm -f "$tmp"
  echo "Skipping update because a release lookup failed." >&2
  exit 0
fi

if [ -s "$tmp" ]; then
  list="$(sort -r "$tmp" | head -n "$LIMIT" | while IFS=$'\t' read -r date name url project; do
    printf -- '- **%s** [%s](%s) · %s\n' "$project" "$name" "$url" "${date%%T*}"
  done)"
else
  list="_Nothing released yet._"
fi
rm -f "$tmp"

block="$(printf '<!-- shipped:start -->\n%s\n<!-- shipped:end -->' "$list")"
python3 - "$block" <<'PY'
import re, sys
block = sys.argv[1]
text = open("README.md", encoding="utf-8").read()
new = re.sub(r"<!-- shipped:start -->.*?<!-- shipped:end -->", lambda _: block, text, flags=re.S)
if new != text:
    open("README.md", "w", encoding="utf-8").write(new)
PY
