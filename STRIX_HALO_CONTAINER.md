# Strix Halo container

This fork builds two amd64 images under `ghcr.io/madelponte/llama-halo-swap`:

- `unified-vulkan`: the general-purpose Strix Halo image.
- `unified-halo` (experimental): the same image plus [Gufo and Loom](#gufo-and-loom).

Both have `-rootless` variants (UID 10001) and `-YYYY-MM-DD` tags.
The Vulkan image is based on llama-swap's upstream `unified-vulkan`, but its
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

`sd-cli` and `sd-server` use upstream
[stable-diffusion.cpp](https://github.com/leejet/stable-diffusion.cpp).
`whisper-cli` and `whisper-server` use upstream
[whisper.cpp](https://github.com/ggml-org/whisper.cpp). Both retain their
bundled GGML Vulkan backends. `SD_CMAKE_ARGS` and `WHISPER_CMAKE_ARGS` apply
the same `-march=znver5` flags to their C and C++ code. All three projects
keep `GGML_NATIVE=OFF` to avoid targeting the CI runner's CPU.

For [audio.cpp](https://github.com/0xShug0/audio.cpp), the workflow sets
`AUDIO_CMAKE_ARGS="-DAUDIO_CPU_ARCH=znver5"`. This applies `-march=znver5`
only to the static `ggml-cpu` backend. Other C and C++ code uses
`-mtune=znver5` so the build runner can execute the eSpeak data packer and
the `audiocpp_server --help` smoke test without Zen 5 instructions.
`ENGINE_ENABLE_NATIVE_CPU` stays off.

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
SD_CMAKE_ARGS="-DCMAKE_C_FLAGS=-march=znver5 -DCMAKE_CXX_FLAGS=-march=znver5" \
WHISPER_CMAKE_ARGS="-DCMAKE_C_FLAGS=-march=znver5 -DCMAKE_CXX_FLAGS=-march=znver5" \
AUDIO_CMAKE_ARGS="-DAUDIO_CPU_ARCH=znver5" \
  ./docker/unified/build-image.sh --vulkan
```

The resulting local image is `llama-swap:unified-vulkan`, built on Ubuntu 26.04
(Mesa 26+ RADV and Vulkan 1.4). Vulkan does not use a compile-time `gfx1151`
target (unlike ROCm/HIP); the Strix Halo GPU optimizations are provided by the
respective Vulkan backends and selected for the GPU/driver at runtime, while
`-march=znver5` targets Strix Halo's Zen 5 CPU.

## Trying audio.cpp on CPU

The example server configuration uses Vulkan. To try CPU inference while
the GPU runs another model, pass `--backend cpu --backend-impl optimized_v1`
to `audiocpp_cli` or `audiocpp_server`. For the server, you can instead set
these fields in a copy of the [example configuration](docker/unified/audiocpp-server.example.json):

```json
{
  "backend": "cpu",
  "backend_impl": "optimized_v1",
  "threads": 8
}
```

This opt-in CPU implementation selects AVX-512 on Strix Halo. Compare it
with the default CPU backend at the same thread count for your model;
not every workload is faster. It does not tune Vulkan inference.

## Gufo and Loom

The [Halo Dockerfile](docker/strix-halo/Dockerfile) adds two optional servers,
not replacements for `llama-server`. [Gufo](https://github.com/gufo-org/gufo)
ships its own ROCm libraries under `/opt/gufo`. [Loom](https://github.com/ROCm/hrx-system)
ships a native server and compiler in a Python environment under `/opt/loom`.
Neither changes the system library path. The image contains no weights and
starts with the same config as `unified-vulkan`.

Build locally with Docker, `curl` and `jq`. The script uses the published
Vulkan image by default, or set `BASE_IMAGE` to use an image you just built:

```bash
# Omit BASE_IMAGE to use GHCR.
BASE_IMAGE=llama-swap:unified-vulkan bash docker/strix-halo/build-image.sh
```

This builds `llama-swap:unified-halo` and `llama-swap:unified-halo-rootless`
and checks both engines and configs offline. It uses Docker's default builder
so the rootless build sees the local image. No GPU is needed to build.

### Try Qwen4 on Strix Halo

The [example config](docker/strix-halo/config.example.yaml) lists two models.
Prepare just the one you want to run, or both to compare. Each needs tens of
GB of disk. The examples target a 128 GB machine. Gufo supports specific
weights, not arbitrary GGUFs. Loom needs a model card with executable programs;
use trusted, pinned packages and keep the whole directory together.

```bash
image=llama-swap:unified-halo  # or ghcr.io/madelponte/llama-halo-swap:unified-halo
mkdir -p models/.halo/{gufo,loom}

# qwen4-gufo: download ahead of time, outside the model startup timeout.
docker run --rm --user "$(id -u):$(id -g)" -v "$PWD/models:/models" \
  -e HOME=/models/.halo/gufo -e GUFO_MODELS_DIR=/models/gufo \
  --entrypoint /opt/gufo/bin/gufo "$image" model install qwen4-35b-a3b-q4

# Match the optional Hugging Face downloader to the installed Loom release.
loom_version=$(docker run --rm --entrypoint /opt/loom/bin/python "$image" \
  -c 'from importlib.metadata import version; print(version("hrx-loom"))')
uvx --from "hrx-loom[hf]==$loom_version" loom-fetch \
  'huggingface:loom-fun/Qwen4-35B-A3B-UD-Q4_K_XL-loom:vision-mtp@da3648458a5fd85b7e354a98f38bb69aec30bc90' \
  --materialize=copy --output="$PWD/models/qwen4-loom"
```

Both examples use native AMD compute. In addition to the Vulkan device,
pass `/dev/kfd` and the numeric groups that own the devices. Adjust the
render node if necessary. For `-rootless`, ensure UID 10001 can read the
models and write the cache directories and Gufo catalog on the bind mount.

```bash
docker run --rm -p 127.0.0.1:8080:8080 \
  --device /dev/kfd --device /dev/dri \
  --group-add "$(stat -c %g /dev/kfd)" \
  --group-add "$(stat -c %g /dev/dri/renderD128)" \
  --ulimit memlock=-1:-1 -v "$PWD/models:/models" \
  -e LLAMA_SWAP_CONFIG=/etc/llama-swap/halo.example.yaml "$image"
```

Send a request to load the model (substitute `qwen4-loom` for Loom):

```bash
curl -fsS http://127.0.0.1:8080/v1/chat/completions \
  -H 'Content-Type: application/json' \
  -d '{"model":"qwen4-gufo","messages":[{"role":"user","content":"Say hello"}],"max_tokens":64}'
```

If Gufo reports a missing model, check the mounted `GUFO_MODELS_DIR`; the
example disables automatic downloads. For a different Loom package, set
`useModelName` to its `model.json` **model.id**. A successful `/v1/models`
request to llama-swap lists configured models, not proof they fit in memory.

### Publishing and updates

[Build Strix Halo Engine Images](.github/workflows/strix-halo-engines.yml)
runs after a successful **scheduled** Vulkan build. It resolves that day's
Vulkan tag to a digest before building and tests both images before pushing.
A failed Halo build does not block Vulkan publication. Manual Vulkan runs do
not trigger it: dispatch the Halo workflow separately to use the current
`unified-vulkan` tag. Manual runs only publish if `push_to_ghcr` is selected.

On every local or CI build, [build-image.sh](docker/strix-halo/build-image.sh)
resolves the latest stable Gufo release on GitHub and `hrx-loom` release on
PyPI **before** Docker checks its layer cache. Both variants use the same
Linux x86-64 archive and wheel, verified against the SHA-256 digests published
by GitHub and PyPI. Missing artifacts or mismatched hashes fail the build
rather than falling back to older releases. Inspect `/versions.txt` for the
exact versions, digests and Vulkan base. Use a dated image tag to stay on a
previously tested build.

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
The moving `unified-vulkan` and `unified-halo` tags, their rootless variants,
and the Vulkan amd64 tags are always preserved. A manual run defaults to
dry-run mode so its deletion plan can be reviewed first; scheduled runs
perform the cleanup.
