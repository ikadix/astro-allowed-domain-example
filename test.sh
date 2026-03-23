#!/usr/bin/env bash
# Confirms the Astro 6 CSRF + reverse proxy bug.
#
# Expected result:
#   GET  / → 200  (page renders fine)
#   POST / → 403  (checkOrigin blocks it — the bug)
#
# The mismatch: Caddy terminates TLS so the browser/curl sends
# Origin: https://mre.local, but the Astro dev server builds
# context.url.origin as http://mre.local (it uses loader.isHttps()
# which checks vite.server.https, not X-Forwarded-Proto).
#
# Run after: docker compose up --build -d

set -euo pipefail

DOMAIN="mre.local"
BASE="https://${DOMAIN}"
CURL=(curl -sk --resolve "${DOMAIN}:443:127.0.0.1")

# ── wait for ready ────────────────────────────────────────────────────────────
printf "Waiting for Astro dev server"
for i in $(seq 1 30); do
  if "${CURL[@]}" -o /dev/null "${BASE}/" 2>/dev/null; then
    echo " ready."
    break
  fi
  printf "."
  sleep 2
  if [ "$i" -eq 30 ]; then
    echo " timed out." >&2
    exit 1
  fi
done

# ── GET ───────────────────────────────────────────────────────────────────────
echo ""
echo "── GET ${BASE}/ ──────────────────────────────"
get_status=$("${CURL[@]}" -o /dev/null -w "%{http_code}" "${BASE}/")
echo "Status: ${get_status}"
[ "${get_status}" = "200" ] || { echo "FAIL: expected 200, got ${get_status}" >&2; exit 1; }

# Pull diagnostic values out of the page HTML (collapse to one line first)
page=$("${CURL[@]}" "${BASE}/")
flat=$(echo "${page}" | tr '\n' ' ')
url_origin=$(echo "${flat}" | grep -oP '<th>context\.url\.origin</th>\s*<td>\K[^<]+' || true)
xfp=$(echo "${flat}"        | grep -oP '<th>X-Forwarded-Proto</th>\s*<td>\K[^<]+' || true)

echo "context.url.origin : ${url_origin:-<not found>}"
echo "X-Forwarded-Proto  : ${xfp:-<not found>}"

# ── POST ──────────────────────────────────────────────────────────────────────
echo ""
echo "── POST ${BASE}/ ─────────────────────────────"
post_status=$("${CURL[@]}" \
  -X POST "${BASE}/" \
  -H "Content-Type: application/x-www-form-urlencoded" \
  -d "name=test" \
  -o /tmp/astro_csrf_mre_post.txt \
  -w "%{http_code}")
post_body=$(cat /tmp/astro_csrf_mre_post.txt)

echo "Status: ${post_status}"
echo "Body  : ${post_body}"

# ── assert ────────────────────────────────────────────────────────────────────
echo ""
if [ "${post_status}" = "403" ]; then
  echo "PASS — bug confirmed."
  echo "  context.url.origin is '${url_origin:-http://mre.local}' (http)"
  echo "  but the request Origin header is 'https://mre.local' (https)"
  echo "  Workaround: security: { checkOrigin: false } in astro.config.ts"
  exit 0
else
  echo "FAIL — expected 403, got ${post_status}. Bug may already be fixed." >&2
  exit 1
fi
