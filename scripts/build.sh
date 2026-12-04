#!/bin/sh

finish() {
    STATUS=$?
    sleep 1
    echo "[build] Process finish with status: $STATUS"
}

trap finish EXIT

echo "[build] Starting build for targets: arm64, amd64 and armhf..."

for arch in arm64 amd64 armhf; do
    echo "[build] Building for $arch..."
    if ! clickable build --arch "$arch"; then
        echo "[build] Build failed for $arch!"
        exit 1
    fi
done

echo "[build] All builds succeeded!"
sleep 1
echo "[build] Moving files to 'build/click/'..."

mkdir -p build/click

if mv build/*/app/*.click build/click/; then
    echo "[build] Files moved successfully to 'build/click/'!"
    exit 0
else
    echo "[build] Failed to move .click files!"
    exit 1
fi
