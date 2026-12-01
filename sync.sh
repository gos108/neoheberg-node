#!/bin/bash
# Watch cloudflared journal for quick-tunnel domain changes,
# regenerate Clash config and push it to GitHub.
TOK=$(cat /root/.gh_token 2>/dev/null)
if [ -z "$TOK" ]; then echo "$(date '+%F %T') no token, retry later" >> /var/log/cf-sync.log; sleep 60; exit 0; fi

REPO="gos108/neoheberg-node"
FILE="clash.yaml"
UUID="0ab7b7d8-bdfc-4ffb-930b-fba408630c90"
PATHX="/ejmqmuadro"
PROXY="socks5h://127.0.0.1:40000"
LAST=""

gen() {
  cat <<EOF
mixed-port: 7899
allow-lan: false
mode: rule
log-level: info
ipv6: false
proxies:
  - name: "NeoHeberg-FR"
    type: vless
    server: $1
    port: 443
    uuid: $UUID
    network: ws
    tls: true
    udp: true
    servername: $1
    client-fingerprint: chrome
    skip-cert-verify: false
    ws-opts:
      path: $PATHX
      headers:
        Host: $1
proxy-groups:
  - name: "PROXY"
    type: select
    proxies:
      - "NeoHeberg-FR"
      - DIRECT
rules:
  - DOMAIN-SUFFIX,cn,DIRECT
  - GEOIP,CN,DIRECT
  - MATCH,PROXY
EOF
}

while :; do
  D=$(journalctl -u cloudflared --no-pager -n 300 2>/dev/null | grep -oE 'https://[a-z0-9-]+\.trycloudflare\.com' | tail -1)
  if [ -n "$D" ] && [ "$D" != "$LAST" ]; then
    LAST="$D"
    B64=$(gen "$D" | base64 -w0)
    SHA=$(curl -s -x "$PROXY" -H "Authorization: Bearer $TOK" \
      "https://api.github.com/repos/$REPO/contents/$FILE" \
      | grep -oE '"sha"[[:space:]]*:[[:space:]]*"[a-f0-9]{40}"' | head -1 | grep -oE '[a-f0-9]{40}')
    if [ -n "$SHA" ]; then S=",\"sha\":\"$SHA\""; else S=""; fi
    CODE=$(curl -s -x "$PROXY" -o /tmp/cf_push.json -w '%{http_code}' -X PUT \
      -H "Authorization: Bearer $TOK" \
      -H "Accept: application/vnd.github+json" \
      "https://api.github.com/repos/$REPO/contents/$FILE" \
      -d "{\"message\":\"sync tunnel $D\",\"content\":\"$B64\",\"branch\":\"main\"$S}")
    echo "$(date '+%F %T') domain=$D http=$CODE" >> /var/log/cf-sync.log
  fi
  sleep 30
done
