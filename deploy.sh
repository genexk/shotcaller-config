#!/usr/bin/env bash
# Publish config.json (and the rest of this repo) to BOTH hosts the app reads:
#   - GitHub Pages  -> https://genexk.github.io/shotcaller-config/  (canonical, non-CN)
#   - Tencent box   -> https://shotcallerespresso.com/config.json   (China mirror)
# The app fetches config region-aware (China tries Tencent first), so the two must
# never drift. Run this after every config edit instead of pushing one host by hand.
#
#   GH_TOKEN_PERSONAL=... ./deploy.sh ["commit message"]
#
set -euo pipefail

cd "$(dirname "$0")"

TENCENT_HOST="ubuntu@shotcallerespresso.com"
TENCENT_KEY="$HOME/.ssh/shotcaller_tencent"
TENCENT_DIR="/var/www/shotcaller"
GH_SLUG="genexk/shotcaller-config"
MSG="${1:-Update config}"

if [[ -z "${GH_TOKEN_PERSONAL:-}" ]]; then
  echo "GH_TOKEN_PERSONAL is not set — needed to push to GitHub Pages." >&2
  exit 1
fi

# 1. GitHub Pages (commit any pending change, then push over a tokenized URL).
if [[ -n "$(git status --porcelain)" ]]; then
  git add -A
  git commit -q -m "$MSG"
fi
git push "https://genexk:${GH_TOKEN_PERSONAL}@github.com/${GH_SLUG}.git" HEAD:main 2>&1 \
  | sed "s/${GH_TOKEN_PERSONAL}/***/g"

# 2. Tencent mirror (back up the live file, then copy the new one in).
ssh -i "$TENCENT_KEY" "$TENCENT_HOST" \
  "sudo cp ${TENCENT_DIR}/config.json ${TENCENT_DIR}/config.json.bak-\$(date +%F) 2>/dev/null || true"
scp -i "$TENCENT_KEY" config.json "${TENCENT_HOST}:/tmp/config.json"
ssh -i "$TENCENT_KEY" "$TENCENT_HOST" "sudo mv /tmp/config.json ${TENCENT_DIR}/config.json"

# 3. Verify both hosts serve the same updatedAt.
echo "--- verify ---"
GH=$(curl -fsS --compressed "https://genexk.github.io/shotcaller-config/config.json" | grep -o '"updatedAt":"[^"]*"' || echo "github: unreachable")
TC=$(curl -fsS --compressed "https://shotcallerespresso.com/config.json" | grep -o '"updatedAt":"[^"]*"' || echo "tencent: unreachable")
echo "github.io : $GH"
echo "tencent   : $TC"
[[ "$GH" == "$TC" ]] && echo "OK — both hosts in sync" || echo "WARN — hosts differ (CDN cache may lag; re-check in a minute)"
