# 基石 Stone on Altare

这个镜像把以下组件放在同一个容器里：

- 基石 Stone `v0.18.1`
- Beszel Hub 与 Agent `0.21.1`，用于监控当前容器可见的资源
- Cloudflare Tunnel 连接器
- Tailscale `1.106.6`，以 userspace networking 方式提供仅容器回环可用的 SOCKS5 出口
- 针对容器磁盘配额和 cgroup 交换空间的 Agent 补丁

镜像通过内置 Nginx 监听 `8080`，Stone 控制面只监听容器回环地址，状态保存在 `/data/stone`。首次启动会生成独立的持久密钥。管理员完成初始化后，会清除一次性初始化令牌。

Cloudflare Tunnel 继续使用 Altare 环境中已有的 `TUNNEL_TOKEN`。`STONE_SETUP_TOKEN` 可作为首次启动的一次性初始化令牌输入，之后的启动只读取持久化数据。

要让 Stone 通过私有 Tailscale 网络管理另一台服务器，可在首次启动时把一次性授权密钥放进 Altare 的 `TAILSCALE_AUTHKEY` 环境变量。镜像不会把该密钥写进镜像或 Git；`tailscaled` 在首次启动时直接读取权限为 0600 的临时配置完成认证，上线后自动删除该临时文件和密钥。节点状态保存在 `/data/stone/tailscale`，后续启动会自动重连，因此应在确认上线后从 Altare 环境变量中删除这个一次性值。Tailscale 只启动 userspace 网络栈和回环 SOCKS5 代理，不开启 Funnel、exit node 或子网路由。

`127.0.0.1:2222` 是给 Stone 接入服务器用的回环入口。它通过上述 Tailscale 连接转发到 `100.70.139.47:22`；可用 `OPPO_TAILNET_HOST` 与 `OPPO_TAILNET_SSH_PORT` 覆盖目标，但两者都不是对外发布的端口。

`127.0.0.1:2223` 是 QwenPaw 云端 Linux 的独立回环入口，通过同一个
Tailscale userspace 连接转发到 `100.119.209.61:22`。可用
`QWENPAW_TAILNET_HOST` 与 `QWENPAW_TAILNET_SSH_PORT` 覆盖目标。它和
OPPO 的入口互不共用端口，两者都只监听容器回环地址。

Altare 的磁盘配额由容器外部执行，普通 `statfs` 只能看到宿主机的 13.8 TB。镜像从 Beszel Agent `v0.21.1` 的固定提交编译，并用 `BESZEL_AGENT_DISK_QUOTA_BYTES` 指定实例配额，用 `BESZEL_AGENT_DISK_USAGE_PATH=/data` 统计实际分配的数据目录占用量。默认值对应当前实例的 15 GiB 配额；修改 Altare 资源分配时，可覆盖这个变量后重新部署。CI 会验证总量为 15 GiB，并验证已用量小于配额。

交换空间同样优先读取容器自己的 cgroup 限额和用量。普通 `/proc/meminfo` 展示的是宿主机交换空间，不代表当前容器。CI 会把容器的交换空间上限设为 256 MiB，并验证 Stone 读取到同一限额。

本地构建与运行：

```bash
docker build --platform linux/amd64 -t altare-stone .
docker run --rm -p 8080:8080 -e TUNNEL_TOKEN=replace-me -v stone-data:/data altare-stone
```
