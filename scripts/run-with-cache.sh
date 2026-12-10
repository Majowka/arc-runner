#!/bin/sh
# Entrypoint: local GitHub Actions cache in the runner's location (gitops cache-pack, actions-cache-<zone>).
# The gitops init container writes the cache URL to $URL_FILE. When the file exists and the server answers,
# the runner uses the patched Runner.Worker.dll (it keeps our ACTIONS_RESULTS_URL instead of the one from the
# job message) and actions/cache goes to the local server; the server forwards everything else (artifacts,
# logs) to GitHub. Otherwise the stock binary stays and nothing changes (fail-open).
URL_FILE=/home/runner/.docker/buildx/actions-cache-url
BIN=/home/runner/bin
if [ -s "$URL_FILE" ]; then
    url=$(head -n1 "$URL_FILE")
    case "$url" in */) ;; *) url="$url/" ;; esac
    if curl -fsS -m 3 -o /dev/null "${url}health" 2>/dev/null; then
        cp "$BIN/Runner.Worker.dll.local-cache" "$BIN/Runner.Worker.dll"
        export ACTIONS_RESULTS_URL="$url"
        echo "actions-cache: $url"
    else
        echo "actions-cache: $url does not answer, using GitHub's cache"
    fi
fi
exec /home/runner/run.sh "$@"
