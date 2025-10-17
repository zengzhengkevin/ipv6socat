#!/usr/bin/env bash
# ip6-forward.sh — 交互式 IPv6 TCP/UDP 转发安装器（socat 实现）
# 主页: https://github.com/yourname/ip6-forward
# 许可: MIT

set -euo pipefail

SERVICE_NAME="ip6-forward"
ENV_FILE="/etc/${SERVICE_NAME}.env"
RUNNER="/usr/local/bin/${SERVICE_NAME}-run.sh"
UNIT="/etc/systemd/system/${SERVICE_NAME}.service"

msg() { echo -e "\033[1;32m[+] \033[0m$*"; }
warn() { echo -e "\033[1;33m[!] \033[0m$*"; }
err() { echo -e "\033[1;31m[x] \033[0m$*"; }

need_root() {
  if [[ ${EUID:-$(id -u)} -ne 0 ]]; then
    err "请用 root 运行：sudo bash $0"
    exit 1
  fi
}

have_cmd() { command -v "$1" >/dev/null 2>&1; }

install_socat() {
  if have_cmd socat; then
    msg "socat 已安装"
    return
  fi
  msg "安装 socat..."
  if have_cmd yum; then
    yum install -y socat || { err "yum 安装 socat 失败"; exit 1; }
  elif have_cmd dnf; then
    dnf install -y socat || { err "dnf 安装 socat 失败"; exit 1; }
  else
    err "未检测到 yum/dnf，请手工安装 socat 后重试"
    exit 1
  fi
}

list_ipv6() {
  ip -6 addr show scope global | awk '/inet6/ {print $2}' | sed 's#/.*##' | sort -u
}

select_from_list() {
  local prompt="$1"; shift
  local arr=("$@")
  echo "$prompt"
  local i=1
  for v in "${arr[@]}"; do
    echo "  $i) $v"
    ((i++))
  done
  echo "  c) 自定义输入"
  while true; do
    read -rp "请选择 [1-${#arr[@]} / c]: " ans
    if [[ "$ans" == "c" ]]; then
      read -rp "请输入 IPv6: " custom
      echo "$custom"
      return 0
    elif [[ "$ans" =~ ^[0-9]+$ ]] && (( ans>=1 && ans<=${#arr[@]} )); then
      echo "${arr[ans-1]}"
      return 0
    else
      warn "无效选择，请重试"
    fi
  done
}

validate_port() {
  local p="$1"
  [[ "$p" =~ ^[0-9]{1,5}$ ]] && (( p>=1 && p<=65535 ))
}

confirm() {
  read -rp "$* [y/N]: " y
  [[ "$y" == "y" || "$y" == "Y" ]]
}

write_runner() {
  install -d "$(dirname "$RUNNER")"
  cat >"$RUNNER" <<'EOF_RUN'
#!/usr/bin/env bash
set -euo pipefail
source /etc/ip6-forward.env

echo "[ip6-forward] SELF=[${SELF_IP}] OUT=[${OUT_IP}] TARGET=[${TARGET_IP}]:${PORT}"

# TCP：全双工转发（后台）
/usr/bin/env socat \
  TCP6-LISTEN:${PORT},bind=[${SELF_IP}],reuseaddr,fork \
  TCP6:[${TARGET_IP}]:${PORT},bind=[${OUT_IP}] &

# UDP：对称转发（前台保持）
exec /usr/bin/env socat \
  UDP6-RECVFROM:${PORT},bind=[${SELF_IP}],fork \
  UDP6-SENDTO:[${TARGET_IP}]:${PORT},bind=[${OUT_IP}]
EOF_RUN
  chmod +x "$RUNNER"
}

write_unit() {
  cat >"$UNIT" <<EOF_UNIT
[Unit]
Description=IPv6 TCP+UDP Port Forwarder (socat)
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
EnvironmentFile=$ENV_FILE
ExecStart=$RUNNER
Restart=always
RestartSec=2
KillMode=control-group
LimitNOFILE=1048576

[Install]
WantedBy=multi-user.target
EOF_UNIT
}

open_firewalld() {
  if have_cmd firewall-cmd; then
    msg "配置 firewalld 放行 ${PORT}/tcp 与 ${PORT}/udp..."
    firewall-cmd --permanent --add-port=${PORT}/tcp || true
    firewall-cmd --permanent --add-port=${PORT}/udp || true
    firewall-cmd --reload || true
  fi
}

install_flow() {
  need_root
  install_socat

  mapfile -t IP_LIST < <(list_ipv6)
  if (( ${#IP_LIST[@]} == 0 )); then
    err "未发现本机 global IPv6，请先向服务商申请/配置"
    exit 1
  fi

  local SELF_IP OUT_IP TARGET_IP PORT
  SELF_IP=$(select_from_list "选择入口(监听/流入) IPv6:" "${IP_LIST[@]}")
  OUT_IP=$(select_from_list "选择出口(流出/对外发起) IPv6（只有1个就选同一个）:" "${IP_LIST[@]}")
  read -rp "请输入目标(Target) IPv6（必须为IPv6字面量）: " TARGET_IP

  while true; do
    read -rp "请输入端口（1-65535，TCP/UDP 同端口）: " PORT
    if validate_port "$PORT"; then break; else warn "端口不合法"; fi
  done

  echo
  msg "配置确认："
  echo "  入口(SELF): [$SELF_IP]"
  echo "  出口(OUT):  [$OUT_IP]"
  echo "  目标(TGT):  [$TARGET_IP]:$PORT"
  echo
  if ! confirm "是否继续安装并启动服务"; then
    err "已取消"
    exit 1
  fi

  cat >"$ENV_FILE" <<EOF_ENV
SELF_IP=$SELF_IP
OUT_IP=$OUT_IP
TARGET_IP=$TARGET_IP
PORT=$PORT
EOF_ENV

  write_runner
  write_unit
  open_firewalld

  systemctl daemon-reload
  systemctl enable --now "$SERVICE_NAME"
  sleep 1
  systemctl --no-pager --full status "$SERVICE_NAME" || true

  echo
  msg "完成！日志： journalctl -u ${SERVICE_NAME} -f"
  msg "修改参数： 编辑 $ENV_FILE 后执行 systemctl restart ${SERVICE_NAME}"
}

uninstall_flow() {
  need_root
  if systemctl is-enabled --quiet "$SERVICE_NAME" 2>/dev/null; then
    systemctl disable --now "$SERVICE_NAME" || true
  fi
  rm -f "$UNIT" "$RUNNER" "$ENV_FILE"
  systemctl daemon-reload || true
  msg "已卸载（如需关闭 firewalld 端口，请手动执行 firewall-cmd --remove-port=...）"
}

usage() {
  cat <<USAGE
用法: $0 [install|uninstall]
  无参数或 install 进入交互式安装
  uninstall  卸载并清理文件
USAGE
}

main() {
  local sub="${1:-install}"
  case "$sub" in
    install) install_flow ;;
    uninstall) uninstall_flow ;;
    *) usage ;;
  esac
}

main "$@"