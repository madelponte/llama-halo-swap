#!/usr/bin/env bash
# Build and smoke-test both images locally. Only the workflow publishes them.
set -euo pipefail
cd "$(dirname "$0")"

base=${BASE_IMAGE:-ghcr.io/madelponte/llama-halo-swap:unified-vulkan}
image=${DOCKER_IMAGE_TAG:-llama-swap:unified-halo}

# The default builder sees the local image store, including the just-built
# Halo image used by upstream's rootless recipe.
build=(docker build --builder default --platform linux/amd64)
"${build[@]}" --build-arg "BASE_IMAGE=$base" -t "$image" .
"${build[@]}" --build-arg "BASE_IMAGE=$image" -t "$image-rootless" \
    -f ../unified/rootless.Dockerfile ../unified

verify() {
    local tag=$1 uid=$2
    echo "Checking $tag (UID $uid)"
    docker run --rm --network none --entrypoint sh "$tag" -ec '
        test "$(id -u)" = "$1"
        test -w /models
        test -r /opt/gufo/licenses/SOURCES.md
        /opt/gufo/bin/gufo --version >/dev/null
        /opt/gufo/bin/gufo serve llm --help >/dev/null
        /opt/loom/bin/loom-serve --version
        /opt/loom/bin/loom-serve --help >/dev/null
    ' sh "$uid"
    docker run --rm --network none "$tag" -config /etc/llama-swap/config/config.yaml -validate
    docker run --rm --network none "$tag" -config /etc/llama-swap/halo.example.yaml -validate
}

verify "$image" 0
verify "$image-rootless" 10001
