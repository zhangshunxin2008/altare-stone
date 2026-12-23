# 基石 Stone on Altare

这个镜像把以下组件放在同一个容器里：

- 基石 Stone `v0.18.1`
- Beszel Hub 与 Agent `0.21.1`，用于监控当前容器可见的资源
- Cloudflare Tunnel 连接器
- 针对容器磁盘配额和 cgroup 交换空间的 Agent 补丁

镜像通过内置 Nginx 监听 `8080`，Stone 控制面只监听容器回环地址，状态保存在 `/data/stone`。首次启动会生成独立的持久密钥。管理员完成初始化后，会清除一次性初始化令牌。

Cloudflare Tunnel 继续使用 Altare 环境中已有的 `TUNNEL_TOKEN`。`STONE_SETUP_TOKEN` 可作为首次启动的一次性初始化令牌输入，之后的启动只读取持久化数据。

Altare 的磁盘配额由容器外部执行，普通 `statfs` 只能看到宿主机的 13.8 TB。镜像从 Beszel Agent `v0.21.1` 的固定提交编译，并用 `BESZEL_AGENT_DISK_QUOTA_BYTES` 指定实例配额，用 `BESZEL_AGENT_DISK_USAGE_PATH=/data` 统计实际分配的数据目录占用量。默认值对应当前实例的 15 GiB 配额；修改 Altare 资源分配时，可覆盖这个变量后重新部署。CI 会验证总量为 15 GiB，并验证已用量小于配额。

交换空间同样优先读取容器自己的 cgroup 限额和用量。普通 `/proc/meminfo` 展示的是宿主机交换空间，不代表当前容器。CI 会把容器的交换空间上限设为 256 MiB，并验证 Stone 读取到同一限额。

本地构建与运行：

```bash
docker build --platform linux/amd64 -t altare-stone .
docker run --rm -p 8080:8080 -e TUNNEL_TOKEN=replace-me -v stone-data:/data altare-stone
```
