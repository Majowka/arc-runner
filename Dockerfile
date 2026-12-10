# Wersja runnera przypieta - aktualizuje ja Renovate (PR po kazdym release actions/runner).
# GitHub odrzuca zbyt stare runnery (ARC: faza Outdated), wiec obraz musi nadazac za release'ami.
FROM ghcr.io/actions/actions-runner:2.338.2

# renovate: datasource=github-releases depName=docker/compose
ARG DOCKER_COMPOSE_VERSION=v5.8.1

USER root

# Install gh CLI, jq, python3 (used by workflows for GitHub API access, JSON parsing, scripting)
# libatomic1: Node.js 26+ jest dynamicznie linkowany z libatomic.so.1 (Node 22 nie). Bez niej `node` z actions/setup-node konczy sie kodem 127.
RUN apt-get update \
    && apt-get install -y --no-install-recommends curl ca-certificates \
    && curl -fsSL -o /usr/share/keyrings/githubcli-archive-keyring.gpg \
       https://cli.github.com/packages/githubcli-archive-keyring.gpg \
    && chmod go+r /usr/share/keyrings/githubcli-archive-keyring.gpg \
    && echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
       | tee /etc/apt/sources.list.d/github-cli.list > /dev/null \
    && apt-get update \
    && apt-get install -y --no-install-recommends gh jq python3 libatomic1 \
    && rm -rf /var/lib/apt/lists/*

RUN mkdir -p /usr/local/lib/docker/cli-plugins \
    && curl -fSL "https://github.com/docker/compose/releases/download/${DOCKER_COMPOSE_VERSION}/docker-compose-linux-x86_64" \
       -o /usr/local/lib/docker/cli-plugins/docker-compose \
    && chmod +x /usr/local/lib/docker/cli-plugins/docker-compose

# Wrapper buildx — injects --config for org-wide registry mirror
# Docker calls plugin as: docker-buildx buildx create ... ($1=buildx, $2=create)
RUN mv /usr/local/lib/docker/cli-plugins/docker-buildx \
       /usr/local/lib/docker/cli-plugins/docker-buildx.real
RUN printf '#!/bin/sh\nREAL=/usr/local/lib/docker/cli-plugins/docker-buildx.real\nCONFIG=/home/runner/.docker/buildx/buildkitd.toml\nif [ "$2" = "create" ] && [ -f "$CONFIG" ]; then\n    has_config=0\n    for arg in "$@"; do [ "$arg" = "--config" ] && has_config=1 && break; done\n    [ "$has_config" = "0" ] && exec "$REAL" "$@" --config "$CONFIG"\nfi\nexec "$REAL" "$@"\n' > /usr/local/lib/docker/cli-plugins/docker-buildx \
    && chmod +x /usr/local/lib/docker/cli-plugins/docker-buildx
# Local GitHub Actions cache (gitops cache-pack, actions-cache-<zone>, github-actions-cache-server). A second copy of
# Runner.Worker.dll in which the UTF-16 name ACTIONS_RESULTS_URL is changed to ACTIONS_RESULTS_ORL: the runner then
# leaves our ACTIONS_RESULTS_URL alone. scripts/run-with-cache.sh swaps it in only when the local cache answers;
# the stock binary stays otherwise. The build fails if a runner release changes the string.
RUN cd /home/runner/bin \
    && cp Runner.Worker.dll Runner.Worker.dll.local-cache \
    && sed -i 's/\x41\x00\x43\x00\x54\x00\x49\x00\x4F\x00\x4E\x00\x53\x00\x5F\x00\x52\x00\x45\x00\x53\x00\x55\x00\x4C\x00\x54\x00\x53\x00\x5F\x00\x55\x00\x52\x00\x4C\x00/\x41\x00\x43\x00\x54\x00\x49\x00\x4F\x00\x4E\x00\x53\x00\x5F\x00\x52\x00\x45\x00\x53\x00\x55\x00\x4C\x00\x54\x00\x53\x00\x5F\x00\x4F\x00\x52\x00\x4C\x00/g' Runner.Worker.dll.local-cache \
    && [ "$(sha256sum < Runner.Worker.dll)" != "$(sha256sum < Runner.Worker.dll.local-cache)" ] \
    && chown runner:docker Runner.Worker.dll Runner.Worker.dll.local-cache
COPY --chmod=0755 scripts/run-with-cache.sh /home/runner/run-with-cache.sh

USER runner

ENTRYPOINT ["/home/runner/run-with-cache.sh"]
