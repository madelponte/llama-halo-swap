#!/usr/bin/env bash
# Build and smoke-test both images locally. Only the workflow publishes them.
set -euo pipefail
cd "$(dirname "$0")"

base=${BASE_IMAGE:-ghcr.io/madelponte/llama-halo-swap:unified-vulkan}
image=${DOCKER_IMAGE_TAG:-llama-swap:unified-halo}

# Resolve outside Docker so a cached RUN cannot hide a new upstream release.
# Only the GitHub API request needs the optional CI token.
github_headers=()
if [[ -n ${GH_TOKEN:-} ]]; then
    github_headers=(-H "Authorization: Bearer $GH_TOKEN")
fi
gufo=$(curl -fsS --retry 3 "${github_headers[@]}" \
    https://api.github.com/repos/gufo-org/gufo/releases/latest)
gufo_version=$(jq -er '
    (.tag_name | capture("^v(?<version>[0-9]+[.][0-9]+[.][0-9]+)$").version)
    // error("Unexpected Gufo release tag")
' <<< "$gufo")
gufo_sha=$(jq -r --arg name "gufo-v$gufo_version-linux-x86_64.tar.gz" '
    .assets[] | select(.name == $name) | .digest // "" | capture("^sha256:(?<sha>[0-9a-f]+)$").sha
' <<< "$gufo")

loom=$(curl -fsS --retry 3 https://pypi.org/pypi/hrx-loom/json)
loom_version=$(jq -er '
    (.info.version | select(test("^[0-9]+[.][0-9]+[.][0-9]+([.]post[0-9]+)?$")))
    // error("Unexpected hrx-loom release version")
' <<< "$loom")
loom_sha=$(jq -r --arg prefix "hrx_loom-$loom_version-py3-none-manylinux" '
    .urls[] | select(.yanked == false and
        (.filename | startswith($prefix) and endswith("_x86_64.whl"))) | .digests.sha256
' <<< "$loom")

if [[ ! $gufo_sha =~ ^[0-9a-f]{64}$ || ! $loom_sha =~ ^[0-9a-f]{64}$ ]]; then
    echo "Expected one SHA-256 per Linux x86-64 release (Gufo $gufo_version, Loom $loom_version)" >&2
    exit 1
fi
echo "Building with Gufo $gufo_version and Loom $loom_version"

# The default builder sees the local image store, including the just-built
# Halo image used by upstream's rootless recipe.
build=(docker build --builder default --platform linux/amd64)
"${build[@]}" --build-arg "BASE_IMAGE=$base" \
    --build-arg "GUFO_VERSION=$gufo_version" --build-arg "GUFO_SHA256=$gufo_sha" \
    --build-arg "LOOM_VERSION=$loom_version" --build-arg "LOOM_SHA256=$loom_sha" \
    -t "$image" .
"${build[@]}" --build-arg "BASE_IMAGE=$image" -t "$image-rootless" \
    -f ../unified/rootless.Dockerfile ../unified

verify() {
    local tag=$1 uid=$2
    echo "Checking $tag (UID $uid)"
    docker run --rm --network none --entrypoint sh "$tag" -ec '
        test "$(id -u)" = "$1"
        test -w /models
        test -r /opt/gufo/licenses/SOURCES.md
        /opt/gufo/bin/gufo --version | grep -F "gufo version $2 "
        grep -Fx "gufo: $2 (sha256:$3)" /versions.txt
        grep -Fx "hrx-loom: $4 (sha256:$5)" /versions.txt
        /opt/gufo/bin/gufo serve llm --help >/dev/null
        /opt/loom/bin/loom-serve --version | grep -F "loom-serve $4 "
        /opt/loom/bin/loom-serve --help >/dev/null
    ' sh "$uid" "$gufo_version" "$gufo_sha" "$loom_version" "$loom_sha"
    docker run --rm --network none "$tag" -config /etc/llama-swap/config/config.yaml -validate
    docker run --rm --network none "$tag" -config /etc/llama-swap/halo.example.yaml -validate
}

verify "$image" 0
verify "$image-rootless" 10001
