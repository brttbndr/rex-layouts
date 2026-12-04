# Lint, type-check, and test tools, so `just check` needs only Docker.
# amd64 because selene publishes Linux builds for x86_64 only.
FROM --platform=linux/amd64 debian:bookworm-slim

ARG STYLUA_VERSION=2.6.0
ARG SELENE_VERSION=0.33.0
ARG LUALS_VERSION=3.19.2
ARG BUSTED_VERSION=2.2.0-1
ARG LUACOV_VERSION=0.16.0-1

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        build-essential ca-certificates curl git liblua5.1-0-dev lua5.1 luajit luarocks unzip \
    && rm -rf /var/lib/apt/lists/*

RUN luarocks --lua-version=5.1 install busted "$BUSTED_VERSION" \
    && luarocks --lua-version=5.1 install luacov "$LUACOV_VERSION"

RUN curl -fsSL -o /tmp/stylua.zip \
        "https://github.com/JohnnyMorganz/StyLua/releases/download/v${STYLUA_VERSION}/stylua-linux-x86_64.zip" \
    && curl -fsSL -o /tmp/selene.zip \
        "https://github.com/Kampfkarren/selene/releases/download/${SELENE_VERSION}/selene-${SELENE_VERSION}-linux.zip" \
    && unzip -o -d /usr/local/bin /tmp/stylua.zip \
    && unzip -o -d /usr/local/bin /tmp/selene.zip \
    && chmod +x /usr/local/bin/stylua /usr/local/bin/selene \
    && mkdir -p /opt/luals \
    && curl -fsSL "https://github.com/LuaLS/lua-language-server/releases/download/${LUALS_VERSION}/lua-language-server-${LUALS_VERSION}-linux-x64.tar.gz" \
        | tar -xz -C /opt/luals \
    && ln -s /opt/luals/bin/lua-language-server /usr/local/bin/lua-language-server \
    && rm /tmp/*.zip

WORKDIR /src
