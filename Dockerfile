# syntax=docker/dockerfile:1.7

FROM --platform=$BUILDPLATFORM golang:1.27.2-bookworm AS beszel-agent-builder

ARG BESZEL_VERSION=v0.21.1
ARG BESZEL_COMMIT=e2ed147a5aa6472e6462521632ccc7101668132c
ARG TARGETOS
ARG TARGETARCH

RUN git clone --branch "${BESZEL_VERSION}" --depth 1 \
        https://github.com/henrygd/beszel.git /src/beszel
COPY patches/beszel-agent-container-metrics.patch /tmp/beszel-agent-container-metrics.patch
RUN set -eux \
    && test "$(git -C /src/beszel rev-parse HEAD)" = "${BESZEL_COMMIT}" \
    && git -C /src/beszel apply /tmp/beszel-agent-container-metrics.patch \
    && cd /src/beszel \
    && mkdir -p /out \
    && CGO_ENABLED=0 GOOS="${TARGETOS}" GOARCH="${TARGETARCH}" \
        go build -trimpath -ldflags="-s -w" -o /out/beszel-agent ./internal/cmd/agent

FROM debian:bookworm-slim

ARG STONE_VERSION=v0.18.1
ARG STONE_SHA256=45cf44403cfdaf34e397522505cfe5c82c733cbb35725660f100893c778d2e6a
ARG BESZEL_VERSION=0.21.1
ARG BESZEL_SHA256=70857d0489cf790224167815c82f8807cc28134d27f209b58b1cd36e4082931a
ARG CLOUDFLARED_VERSION=2026.12.2
ARG CLOUDFLARED_SHA256=758796d8fdea3c095a6899865e50a7a80b99d12d63a6e0e881ac14dcb1da51c2
ARG TAILSCALE_VERSION=1.106.6
ARG TAILSCALE_SHA256=c5913f5e0ffe507759df6bdc318c6668b808dd798dd48ccdb085403c3b702eb7

ENV DEBIAN_FRONTEND=noninteractive \
    TZ=Asia/Shanghai \
    LANG=C.UTF-8

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        jq \
        nginx-light \
        socat \
        supervisor \
        tini \
        tzdata \
    && rm -rf /var/lib/apt/lists/*

RUN set -eux \
    && mkdir -p /opt/stone /opt/beszel /tmp/stone-build \
    && curl -fsSL "https://stone.kelab.fun/releases/${STONE_VERSION}/stoned-linux-amd64" \
        -o /tmp/stone-build/stoned \
    && echo "${STONE_SHA256}  /tmp/stone-build/stoned" | sha256sum -c - \
    && install -m 0755 /tmp/stone-build/stoned /opt/stone/stoned \
    && curl -fsSL "https://github.com/henrygd/beszel/releases/download/v${BESZEL_VERSION}/beszel_linux_amd64.tar.gz" \
        -o /tmp/stone-build/beszel.tar.gz \
    && echo "${BESZEL_SHA256}  /tmp/stone-build/beszel.tar.gz" | sha256sum -c - \
    && tar -xzf /tmp/stone-build/beszel.tar.gz -C /opt/beszel beszel \
    && curl -fsSL "https://github.com/cloudflare/cloudflared/releases/download/${CLOUDFLARED_VERSION}/cloudflared-linux-amd64" \
        -o /tmp/stone-build/cloudflared \
    && echo "${CLOUDFLARED_SHA256}  /tmp/stone-build/cloudflared" | sha256sum -c - \
    && install -m 0755 /tmp/stone-build/cloudflared /usr/local/bin/cloudflared \
    && curl -fsSL "https://pkgs.tailscale.com/stable/tailscale_${TAILSCALE_VERSION}_amd64.tgz" \
        -o /tmp/stone-build/tailscale.tgz \
    && echo "${TAILSCALE_SHA256}  /tmp/stone-build/tailscale.tgz" | sha256sum -c - \
    && tar -xzf /tmp/stone-build/tailscale.tgz -C /tmp/stone-build \
    && install -m 0755 "/tmp/stone-build/tailscale_${TAILSCALE_VERSION}_amd64/tailscaled" /opt/stone/tailscaled \
    && install -m 0755 "/tmp/stone-build/tailscale_${TAILSCALE_VERSION}_amd64/tailscale" /opt/stone/tailscale \
    && chmod 0755 /opt/beszel/beszel \
    && rm -rf /tmp/stone-build

COPY --from=beszel-agent-builder /out/beszel-agent /opt/beszel/beszel-agent
COPY rootfs/ /

RUN chmod 0755 /usr/local/bin/entrypoint.sh \
        /usr/local/bin/run-stoned.sh \
        /usr/local/bin/run-beszel-hub.sh \
        /usr/local/bin/run-beszel-agent.sh \
        /usr/local/bin/run-cloudflared.sh \
        /usr/local/bin/run-tailscaled.sh \
        /usr/local/bin/run-tailscale-bootstrap.sh \
        /usr/local/bin/run-tailscale-auth.sh \
        /usr/local/bin/run-oppo-tunnel.sh \
        /usr/local/bin/stone-cleanup.sh \
    && mkdir -p /data/stone

EXPOSE 8080
VOLUME ["/data"]

HEALTHCHECK --interval=30s --timeout=6s --start-period=90s --retries=3 \
    CMD curl -fsS -m 5 http://127.0.0.1:8080/v1/setup/status >/dev/null || exit 1

LABEL org.opencontainers.image.title="基石 Stone on Altare" \
      org.opencontainers.image.description="Stone v0.18.1 with local Beszel monitoring, Cloudflare Tunnel, and private Tailscale access" \
      org.opencontainers.image.source="https://github.com/zhangshunxin2008/altare-stone" \
      org.opencontainers.image.version="stone-0.18.1-beszel-0.21.1-tailscale-1.106.6"

ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/entrypoint.sh"]
