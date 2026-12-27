#!/usr/bin/env bash
# Build Waywallen (daemon + Vui UI) cleanly inside a Fedora 45 Podman container.
# Keeps the host Fedora 45 system completely clean (zero -devel packages installed).
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IMAGE="waywallen-builder:f45-v07"

if ! podman image exists "$IMAGE"; then
    echo "==> Building container image $IMAGE (one-time)..."
    podman build -f "$REPO_DIR/Containerfile.fedora45" -t "$IMAGE" "$REPO_DIR"
fi

echo "==> Building Waywallen inside $IMAGE..."
mkdir -p "$REPO_DIR/.podman-cache/cargo" "$REPO_DIR/.podman-cache/lito" "$REPO_DIR/.podman-cache/home"

podman run --rm \
    --userns=keep-id \
    -v "$REPO_DIR:/src:Z" \
    -v "$REPO_DIR/.podman-cache/cargo:/cache/cargo:Z" \
    -v "$REPO_DIR/.podman-cache/lito:/cache/lito:Z" \
    -v "$REPO_DIR/.podman-cache/home:/cache/home:Z" \
    -e HOME=/cache/home \
    -e CARGO_HOME=/cache/cargo \
    -e LITO_HOME=/cache/lito \
    -w /src \
    "$IMAGE" \
    bash -lc '
        set -euo pipefail
        echo "lito: $(lito --version)"
        echo "clang++: $(clang++ --version | head -n 1)"
        echo "rustc: $(rustc --version)"

        # Clean lito C++20 module cache if compiler version changed (e.g. Clang 23 -> 22)
        CLANG_VER="$(clang++ --version | head -n 1)"
        STAMP_FILE="/src/build/release/.clang-version"
        if [[ -d /src/build/release ]] && [[ ! -f "$STAMP_FILE" || "$(cat "$STAMP_FILE")" != "$CLANG_VER" ]]; then
            echo "==> Compiler changed, cleaning stale /src/build/release..."
            rm -rf /src/build/release
        fi
        mkdir -p /src/build/release
        printf "%s\n" "$CLANG_VER" > "$STAMP_FILE"

        cargo test --lib model::filter::tests
        cargo test --lib system::audio::playback::tests
        cargo test --lib wallframe::routing::router::tests::auto_replay_web_pause_mutes_and_unmutes_audio
        cargo test --lib wallframe::routing::router::tests::auto_replay_pause_to_mute_restores_playback
        cargo test --lib wallframe::routing::router::tests::auto_replay_mute_to_pause_clears_mute_before_resume
        lito build -p waywallen-ui --profile release --no-default-features
        lito install -p waywallen-ui --prefix install --profile release --no-default-features
        echo "==> Building waywallen Rust daemon binary via cargo"
        cargo build --release --bin waywallen
        mkdir -p install/bin
        cp -f target/release/waywallen install/bin/waywallen
    '

# Link system Waywallen plugins and renderer/helper binaries
# because waywallen and plugin.toml resolve paths relative to <exec>/../
bash "$REPO_DIR/scripts/sync-system-links.sh"

echo "==> Done! Binaries staged at:"
ls -lh "$REPO_DIR/install/bin/"
