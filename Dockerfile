# syntax=docker/dockerfile:1
FROM node:22-bookworm-slim

ARG OPENCODE_VERSION=2
ARG APP_UID=1000
ARG APP_GID=1000

ENV HOME=/home/node \
    XDG_CONFIG_HOME=/home/node/.config \
    XDG_DATA_HOME=/home/node/.local/share

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        bash ca-certificates curl git jq ripgrep tini unzip \
        python3 python3-venv \
        build-essential cmake ninja-build pkg-config \
    && rm -rf /var/lib/apt/lists/* \
    && npm install --global "@opencode/cli@${OPENCODE_VERSION}" \
    && npm cache clean --force

RUN if [ "$(id -g node)" != "$APP_GID" ]; then \
        if ! getent group "$APP_GID" >/dev/null; then groupadd -g "$APP_GID" project; fi; \
        usermod -g "$APP_GID" node; \
    fi \
    && if [ "$(id -u node)" != "$APP_UID" ]; then usermod -u "$APP_UID" node; fi \
    && install -d /opt/opencode-defaults /workspace /opt/lemonade-socket \
    && install -d -m 0700 -o "$APP_UID" -g "$APP_GID" \
        "$XDG_CONFIG_HOME/opencode" "$XDG_DATA_HOME/opencode" \
    && groupadd --system --gid 1001 agent 2>/dev/null || true \
    && useradd --system --uid 1001 --gid 1001 \
        --home-dir /home/agent --shell /bin/bash --no-create-home agent 2>/dev/null || true \
    && install -d -m 0755 -o agent -g agent /home/agent \
    && install -d -m 0700 -o agent -g agent \
        /home/agent/.config /home/agent/.local/share /home/agent/.cache \
    && chown -R "$APP_UID:$APP_GID" "$HOME" \
    && chown "$APP_UID:$APP_GID" /workspace

COPY --chmod=0755 docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh

WORKDIR /workspace
USER node
ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/docker-entrypoint.sh"]
CMD ["opencode", "--standalone"]
