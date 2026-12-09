#!/bin/zsh
set -eu
cd -- "${0:A:h}/.."
proxy=http://127.0.0.1:17690
ip=$(rtk curl -q --noproxy "" --proxy "$proxy" --fail --silent --show-error --max-time 12 https://api.ipify.org)
if [[ "$ip" != 185.216.44.33 ]]; then
  print -u2 "Claude Code не запущен. VPN-выход не совпадает с 185.216.44.33."
  exit 1
fi
export HTTPS_PROXY="$proxy" HTTP_PROXY="$proxy" ALL_PROXY="$proxy"
export https_proxy="$proxy" http_proxy="$proxy" all_proxy="$proxy"
export NO_PROXY=localhost,127.0.0.1 no_proxy=localhost,127.0.0.1
exec /opt/homebrew/bin/claude --resume c688cb69-1854-4c36-8bbf-9f904a52e185 --strict-mcp-config --mcp-config .mcp.json
