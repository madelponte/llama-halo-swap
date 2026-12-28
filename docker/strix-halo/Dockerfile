# Extend the finished amd64 image without changing the unified build graph.
ARG BASE_IMAGE=ghcr.io/madelponte/llama-halo-swap:unified-vulkan
FROM ${BASE_IMAGE}
ARG BASE_IMAGE

# Gufo's launcher finds its private ROCm runtime relative to itself. Keep the
# complete tree (including licenses and source offers) off the system PATH.
ARG GUFO_VERSION=0.45.0
ARG GUFO_SHA256=0983b368452b3c059b829af66a261968bb8e4488b11944a1659922d830108c0b
RUN curl -fsSL --retry 5 --retry-all-errors \
      "https://github.com/gufo-org/gufo/releases/download/v${GUFO_VERSION}/gufo-v${GUFO_VERSION}-linux-x86_64.tar.gz" \
      -o /tmp/gufo.tar.gz && \
    echo "${GUFO_SHA256}  /tmp/gufo.tar.gz" | sha256sum -c - && \
    mkdir /opt/gufo && \
    tar -xzf /tmp/gufo.tar.gz --no-same-owner --strip-components=1 -C /opt/gufo && \
    rm /tmp/gufo.tar.gz

# The manylinux x86_64 wheel includes the native compiler, runtime and server.
ARG LOOM_VERSION=0.3.0
ARG LOOM_SHA256=6252bb0df262351175bdb2c4aaca22ffa63d80d791659aa4d2fa5c92a0af426f
RUN uv venv --no-cache --python /usr/bin/python3 /opt/loom && \
    echo "hrx-loom==${LOOM_VERSION} --hash=sha256:${LOOM_SHA256}" | \
      uv pip install --no-cache --python /opt/loom/bin/python \
        --only-binary :all: --require-hashes -r -

# Keep the Vulkan starter config active unless the operator opts in.
COPY config.example.yaml /etc/llama-swap/halo.example.yaml
RUN printf '%s\n' \
      "halo base: ${BASE_IMAGE}" \
      "gufo: ${GUFO_VERSION} (sha256:${GUFO_SHA256})" \
      "hrx-loom: ${LOOM_VERSION} (sha256:${LOOM_SHA256})" >> /versions.txt
