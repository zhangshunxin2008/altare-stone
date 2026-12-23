# 基石 Stone on Altare

这个镜像把以下组件放在同一个容器里：

- 基石 Stone `v0.18.1`
- Beszel Hub 与 Agent `0.21.1`，用于监控当前容器可见的资源
- Cloudflare Tunnel 连接器

镜像通过内置 Nginx 监听 `8080`，Stone 控制面只监听容器回环地址，状态保存在 `/data/stone`。首次启动会生成独立的持久密钥。管理员完成初始化后，会清除一次性初始化令牌。

Cloudflare Tunnel 继续使用 Altare 环境中已有的 `TUNNEL_TOKEN`。`STONE_SETUP_TOKEN` 可作为首次启动的一次性初始化令牌输入，之后的启动只读取持久化数据。

本地构建与运行：

```bash
docker build --platform linux/amd64 -t altare-stone .
docker run --rm -p 8080:8080 -e TUNNEL_TOKEN=replace-me -v stone-data:/data altare-stone
```
