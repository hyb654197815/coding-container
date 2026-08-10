# syntax=docker/dockerfile:1.7

ARG CODING_BASE_IMAGE=maven:3.9-eclipse-temurin-17

FROM node:22-bookworm AS node-runtime

FROM ${CODING_BASE_IMAGE}

COPY --from=node-runtime /usr/local /usr/local

ARG ORCA_APPIMAGE_URL=https://github.com/stablyai/orca/releases/latest/download/orca-linux.AppImage
ARG ORCA_SHA256=
ARG CLAUDE_CODE_VERSION=latest
ARG CODEX_VERSION=latest

ENV DEBIAN_FRONTEND=noninteractive \
    HOME=/home/coder \
    USER=coder \
    CODEX_HOME=/home/coder/.codex \
    CLAUDE_CONFIG_DIR=/home/coder/.claude \
    XDG_CONFIG_HOME=/home/coder/.config \
    XDG_CACHE_HOME=/home/coder/.cache \
    XDG_DATA_HOME=/home/coder/.local/share \
    GIT_CONFIG_GLOBAL=/home/coder/.config/git/config \
    ORCA_USER_DATA_PATH=/home/coder/.config/orca \
    ORCA_PORT=6768 \
    ORCA_PAIRING_ADDRESS=127.0.0.1 \
    ORCA_PROJECT_ROOT=/workspace \
    LIBGL_ALWAYS_SOFTWARE=1

RUN apt-get update \
  && apt-get install -y --no-install-recommends \
    bash \
    ca-certificates \
    curl \
    dbus-x11 \
    file \
    fonts-liberation \
    git \
    jq \
    libasound2t64 \
    libatk-bridge2.0-0 \
    libatspi2.0-0 \
    libdrm2 \
    libgbm1 \
    libgtk-3-0 \
    libnss3 \
    libsecret-1-0 \
    libxcomposite1 \
    libxdamage1 \
    libxfixes3 \
    libxkbcommon0 \
    libxrandr2 \
    libxss1 \
    procps \
    python3 \
    python3-pip \
    python3-venv \
    ripgrep \
    xvfb \
    zlib1g \
  && rm -rf /var/lib/apt/lists/*

RUN npm install --global \
      "@anthropic-ai/claude-code@${CLAUDE_CODE_VERSION}" \
      "@openai/codex@${CODEX_VERSION}" \
  && npm cache clean --force

RUN userdel --remove node 2>/dev/null || true \
  && groupadd --gid 1001 coder \
  && useradd --create-home --uid 1001 --gid 1001 --shell /bin/bash coder \
  && mkdir -p /opt/orca /workspace /home/coder/.codex /home/coder/.claude /home/coder/.config/orca /home/coder/.config/git /home/coder/.cache /home/coder/.local/share /mnt/host-config \
  && chown -R coder:coder /opt/orca /workspace /home/coder /mnt/host-config

WORKDIR /workspace

# Docker has no FUSE device by default, so extract the AppImage during build.
RUN curl --fail --location --retry 3 --retry-delay 2 \
      "${ORCA_APPIMAGE_URL}" -o /tmp/orca-linux.AppImage \
  && chmod +x /tmp/orca-linux.AppImage \
  && if [ -n "${ORCA_SHA256}" ]; then \
       echo "${ORCA_SHA256}  /tmp/orca-linux.AppImage" | sha256sum --check --strict -; \
     fi \
  && cd /opt/orca \
  && /tmp/orca-linux.AppImage --appimage-extract >/dev/null \
  && chmod -R a+rX /opt/orca/squashfs-root \
  && rm -f /tmp/orca-linux.AppImage

COPY entrypoint.sh /usr/local/bin/coding-container-entrypoint
RUN chmod 0755 /usr/local/bin/coding-container-entrypoint

USER root
ENTRYPOINT ["/usr/local/bin/coding-container-entrypoint"]
