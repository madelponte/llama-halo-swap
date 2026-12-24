# Strix Halo container

This fork publishes only the amd64 Vulkan unified image:

```text
ghcr.io/madelponte/llama-halo-swap:unified-vulkan
```

It is based on llama-swap's upstream `unified-vulkan` image, but its
`llama-server`, `llama-cli`, `llama-tts`, and `llama-bench` binaries are built
from the latest `master` commit of
[`halo-box/strix-llama.cpp`](https://github.com/halo-box/strix-llama.cpp).
The other GPU-capable unified-image tools (whisper.cpp,
stable-diffusion.cpp, audio.cpp, and llama-swap) remain included. ik_llama.cpp
is intentionally omitted because this image targets Strix Halo Vulkan
inference; skipping its CPU-oriented build saves CI time and registry space.

The scheduled workflow resolves every moving ref to a commit before building,
then publishes the image and its date-qualified tag. `/versions.txt` in the
image records both the strix-llama.cpp repository and exact commit.

`llama.cpp` is built with Strix Halo–specific CMake flags (set through
`LLAMA_CMAKE_ARGS` in `.github/workflows/unified-docker-backend.yml`):

- `-DLLAMA_USE_PREBUILT_UI=OFF`: avoids downloading ggml-org's `latest` prebuilt
  UI, which can change its file layout before the fork's asset check catches up
  and fail the build. llama-swap's own UI and the `llama-server` API are
  unaffected; only the chat page `llama-server` serves itself (e.g. at
  `/upstream/<model>/`) is absent.
- `-DGGML_EXL3=ON`: enables `strix-llama.cpp`'s EXL3 (ExLlamaV3 trellis)
  decoder, its RADV RDNA 3 (`gfx1151`) Vulkan kernels, and direct loading of
  ExLlamaV3 directories (`-m <dir>`). Standard GGUF models are unaffected.
- `-DGGML_RPC=ON`: enables the RPC backend for multi-node inference, matching
  `strix-llama.cpp`'s Vulkan release builds.
- `-DCMAKE_C_FLAGS=-march=znver5 -DCMAKE_CXX_FLAGS=-march=znver5`: compiles
  host and CPU-backend code for Strix Halo's Zen 5 cores (AVX-512F/VBMI/VNNI/BF16,
  AVX-VNNI, and Zen 5 scheduling, using the Ubuntu 26.04 builder's GCC 15).
  Because of this, the published `llama-*` binaries require a Zen 5 CPU.

CUDA variants are hard-disabled in `.github/workflows/unified-docker.yml`. The
legacy workflow in `.github/workflows/containers.yml` is also skipped outside
the upstream `mostlygeek/llama-swap` repository. This avoids paying to build or
store images this fork does not use while retaining upstream workflow structure
to reduce merge conflicts.

## Build locally

The shared unified build script still defaults to upstream's llama.cpp source
(`mostlygeek/mg-llama.cpp`) so it remains reusable after upstream syncs. Select
the Strix Halo source and flags explicitly:

```bash
LLAMA_REPO=https://github.com/halo-box/strix-llama.cpp.git \
INCLUDE_IK_LLAMA=false \
LLAMA_CMAKE_ARGS="-DLLAMA_USE_PREBUILT_UI=OFF -DGGML_EXL3=ON -DGGML_RPC=ON -DCMAKE_C_FLAGS=-march=znver5 -DCMAKE_CXX_FLAGS=-march=znver5" \
  ./docker/unified/build-image.sh --vulkan
```

The resulting local image is `llama-swap:unified-vulkan`, built on Ubuntu 26.04
(Mesa 26+ RADV and Vulkan 1.4). Vulkan does not use a compile-time `gfx1151`
target (unlike ROCm/HIP); the Strix Halo GPU optimizations are provided by the
fork's Vulkan sources and selected for the GPU/driver at runtime, while
`-march=znver5` targets Strix Halo's Zen 5 CPU.

## Registry retention

CI publishes to three packages: the image itself, `llama-halo-swap-build`
(builder bases and per-project artifacts), and `llama-halo-swap-ccache`
(per-project compiler caches that seed the next build). The last two are set by
`ARTIFACT_REPO` and `CCACHE_REPO` in
`.github/workflows/unified-docker-backend.yml`; without them the build script
would target upstream's `mostlygeek` packages.

`.github/workflows/strix-halo-container-cleanup.yml` runs every Sunday. It
removes images older than 60 days from the published image package and the
build-artifact package, and deletes every untagged (superseded) compiler cache.
The current cache tag for each project is kept so the next build stays warm.
The moving `unified-vulkan`, rootless, and amd64 tags are always preserved. A manual run defaults to dry-run mode so
its deletion plan can be reviewed first; scheduled runs perform the cleanup.
