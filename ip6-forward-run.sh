#!/usr/bin/env bash
set -euo pipefail
source /etc/ip6-forward.env

/usr/bin/env socat \
  TCP6-LISTEN:${PORT},bind=[${SELF_IP}],reuseaddr,fork \
  TCP6:[${TARGET_IP}]:${PORT},bind=[${OUT_IP}] &

exec /usr/bin/env socat \
  UDP6-RECVFROM:${PORT},bind=[${SELF_IP}],fork \
  UDP6-SENDTO:[${TARGET_IP}]:${PORT},bind=[${OUT_IP}]