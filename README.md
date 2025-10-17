# ip6-forward (IPv6 TCP/UDP Forwarder via socat)

本仓库提供一个**交互式一键脚本**，在只有 1～2 个 IPv6 地址的 VPS 上，
可自由选择 **流入(入口) IP** 与 **流出(出口) IP**，并为同一端口同时开启 **TCP 与 UDP 转发**。

## 📄 文件列表

- `ip6-forward.sh` — 主安装脚本（交互式），自动：
  - 检测并安装 `socat`
  - 枚举本机 IPv6，供你选择入口/出口地址
  - 询问目标 IPv6 与端口
  - 生成并启动 `systemd` 服务，开机自启
  - 可一键卸载
- `ip6-forward.service` — 模板 systemd 单元（脚本会按需生成到 `/etc/systemd/system/`）
- `ip6-forward-run.sh` — 运行器样例（脚本会生成到 `/usr/local/bin/`）
- `ip6-forward.env.example` — 环境变量示例（脚本会生成 `/etc/ip6-forward.env`）
- `LICENSE` — MIT 许可

> 你只需要把 `ip6-forward.sh` 上传到服务器并执行，其余文件由脚本自动生成。

## ✨ 特性

- ✅ 同时支持 **TCP + UDP**（同端口）
- ✅ 自由指定 **入口 IPv6** 与 **出口 IPv6**（只有一个地址也可，入口=出口）
- ✅ 交互式向导，**无需手动编辑配置**
- ✅ `systemd` 管理，异常自动重启，**开机自启**
- ✅ 兼容 CentOS / Rocky / AlmaLinux（`yum` 或 `dnf`）

## 🚀 快速开始

```bash
chmod +x ip6-forward.sh
sudo ./ip6-forward.sh
```

按提示选择：
- **入口 IPv6**（监听 & 入站绑定）
- **出口 IPv6**（对外发起连接时的绑定）
- **目标 IPv6** 与 **端口**（双协议同端口）

脚本会：
- 写入 `/etc/ip6-forward.env`
- 生成 `/usr/local/bin/ip6-forward-run.sh`
- 创建并启动 `ip6-forward.service`

### 常用命令

```bash
# 查看状态与日志
systemctl status ip6-forward --no-pager
journalctl -u ip6-forward -f

# 修改参数后重启（直接编辑 env 文件）
nano /etc/ip6-forward.env
systemctl restart ip6-forward

# 一键卸载
./ip6-forward.sh uninstall
```

## 🧪 验证

```bash
# 查看监听
ss -lpun | grep :<你的端口>

# 远端测试 TCP（以 1080 为例）
curl -6 -v http://[入口IPv6]:1080/ || nc -6 [入口IPv6] 1080

# UDP 简测（另一台机器）
echo test | nc -6u -w1 [入口IPv6] 1080
```

## 🛠️ 常见问题

- **只有一个 IPv6 地址可以用吗？** 可以。安装时入口与出口选择同一地址即可。  
- **UDP 为什么单独命令？** `socat` 的 UDP 使用 `RECVFROM` / `SENDTO` 组合，与 TCP 一起交给 `systemd` 管理。  
- **需要 NAT66 / 策略路由吗？** 不需要，应用层绑定控制出入口 IP。  
- **性能更高？** 可替换为 `gost`、`brook` 等（思路一致：入口/出口地址绑定）。

## 📜 许可证

MIT License — 随意使用、修改与分发。