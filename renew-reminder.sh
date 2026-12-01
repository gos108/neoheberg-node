#!/bin/bash
# NeoHeberg VPS 续期提醒：每月 28 日运行
# 流程：经 WARP 调 NeoHeberg MCP 查到期 → 组装 UTF-8 邮件 → 经 WARP 用 QQ SMTP 发送
TOKEN="nhmcp_eb0a210b6294_tTBq4Yo2rdzhmcdKFlSrfpZZ2hnnsnqVVR750oGqOMc"
AUTH=$(cat /root/.qq_smtp 2>/dev/null)
FROM="153159776@qq.com"
TO="153159776@qq.com"
PROXY="--socks5-hostname 127.0.0.1:40000"
MCP="https://dash.neoheberg.fr/mcp"
LOG=/var/log/renew-reminder.log

[ -z "$AUTH" ] && { echo "$(date '+%F %T') ERROR no /root/.qq_smtp" >> "$LOG"; exit 1; }

RESP=$(curl -s $PROXY --max-time 30 -X POST "$MCP" \
  -H "Content-Type: application/json" \
  -H "Accept: application/json, text/event-stream" \
  -H "Authorization: Bearer $TOKEN" \
  -d '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"get_service","arguments":{"type":"vps","id":464}}}')

CLEAN=$(printf '%s' "$RESP" | sed 's/\\"/"/g')
EXP=$(printf '%s' "$CLEAN" | grep -oE '"expires_at":"[^"]+"' | head -1 | cut -d'"' -f4)
DAYS=$(printf '%s' "$CLEAN" | grep -oE '"days_left":[0-9]+' | head -1 | cut -d: -f2)

if [ -z "$EXP" ]; then
  EXP="查询失败，请手动登录控制台查看"
  DAYS="?"
  SUBJ="【NeoHeberg】续期检查失败，请手动确认"
  BODY=$(printf '你好，\n\nVPS 续期检查任务在调用接口时失败，无法获取到期时间。\n\n请手动登录控制台查看：https://dash.neoheberg.fr/services/?open=vps-464\n\n本邮件由 VPS 定时任务自动发送。\n')
else
  SUBJ="【NeoHeberg】VPS 续期月度提醒（剩余 ${DAYS} 天）"
  BODY=$(printf '你好，\n\n你的 NeoHeberg 免费 VPS 续期信息如下：\n\n服务：mon-vps（VPS Free）\n到期时间：%s\n剩余天数：%s 天\n续期价格：0 Coins（免费）\n续期入口：https://dash.neoheberg.fr/services/?open=vps-464\n\n续期需在控制台手动操作，逾期未续会停机。本邮件由 VPS 定时任务自动发送。\n' "$EXP" "$DAYS")
fi

SUBJ_B64=$(printf '%s' "$SUBJ" | base64 -w0)
BODY_B64=$(printf '%s' "$BODY" | base64 -w0)
MAIL=/tmp/renew_mail.eml

{
  printf 'To: %s\n' "$TO"
  printf 'From: %s\n' "$FROM"
  printf 'Subject: =?UTF-8?B?%s?=\n' "$SUBJ_B64"
  printf 'MIME-Version: 1.0\n'
  printf 'Content-Type: text/plain; charset=UTF-8\n'
  printf 'Content-Transfer-Encoding: base64\n'
  printf '\n'
  printf '%s\n' "$BODY_B64"
} > "$MAIL"

CODE=$(curl -s $PROXY --max-time 60 --url "smtps://smtp.qq.com:465" \
  --user "$AUTH" --login-options "AUTH=LOGIN" \
  --mail-from "$FROM" --mail-rcpt "$TO" \
  --upload-file "$MAIL" -o /tmp/smtp_resp.txt -w '%{http_code}')

echo "$(date '+%F %T') expires=$EXP days=$DAYS smtp_code=$CODE" >> "$LOG"
printf 'smtp_code=%s\n' "$CODE"
