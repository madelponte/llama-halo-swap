# Extend the finished amd64 image without changing the unified build graph.
ARG BASE_IMAGE=ghcr.io/madelponte/llama-halo-swap:unified-vulkan
FROM ${BASE_IMAGE}
ARG BASE_IMAGE

# Gufo's launcher finds its private ROCm runtime relative to itself. Keep the
# complete tree (including licenses and source offers) off the system PATH.
ARG GUFO_VERSION
ARG GUFO_SHA256
RUN : "${GUFO_VERSION:?Use docker/strix-halo/build-image.sh to resolve releases}" "${GUFO_SHA256:?}" && \
    curl -fsSL --retry 5 --retry-all-errors \
      "https://github.com/gufo-org/gufo/releases/download/v${GUFO_VERSION}/gufo-v${GUFO_VERSION}-linux-x86_64.tar.gz" \
      -o /tmp/gufo.tar.gz && \
    echo "${GUFO_SHA256}  /tmp/gufo.tar.gz" | sha256sum -c - && \
    mkdir /opt/gufo && \
    tar -xzf /tmp/gufo.tar.gz --no-same-owner --strip-components=1 -C /opt/gufo && \
    rm /tmp/gufo.tar.gz

# The manylinux x86_64 wheel includes the native compiler, runtime and server.
ARG LOOM_VERSION
ARG LOOM_SHA256
RUN : "${LOOM_VERSION:?}" "${LOOM_SHA256:?}" && \
    uv venv --no-cache --python /usr/bin/python3 /opt/loom && \
    echo "hrx-loom==${LOOM_VERSION} --hash=sha256:${LOOM_SHA256}" | \
      uv pip install --no-cache --python /opt/loom/bin/python \
        --only-binary :all: --require-hashes -r -

# Keep the Vulkan starter config active unless the operator opts in.
COPY config.example.yaml /etc/llama-swap/halo.example.yaml
RUN printf '%s\n' \
      "halo base: ${BASE_IMAGE}" \
      "gufo: ${GUFO_VERSION} (sha256:${GUFO_SHA256})" \
      "hrx-loom: ${LOOM_VERSION} (sha256:${LOOM_SHA256})" >> /versions.txt
