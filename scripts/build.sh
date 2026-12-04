#!/bin/sh

finish() {
    STATUS=$?
    sleep 1
    echo "[build] Process finished with status: $STATUS"
}

trap finish EXIT

if ! command -v clickable > /dev/null 2>&1; then
    echo "[build] Error: Clickable is not installed!"
    exit 1
fi

if ! command -v find > /dev/null 2>&1; then
    echo "[build] Error: find is not available!"
    exit 1
fi

echo "[build] Starting build for targets: arm64, amd64 and armhf..."

STAGING_DIR=$(mktemp -d "${TMPDIR:-/tmp}/youtouch-build.XXXXXX") || {
    echo "[build] Error: Could not create temporary directory!"
    exit 1
}

cleanup() {
    rm -rf "$STAGING_DIR"
}

trap 'cleanup' EXIT

for ARCH in arm64 amd64 armhf; do
    echo "[build] Building for $ARCH..."

    if ! clickable build --arch "$ARCH"; then
        echo "[build] Build failed for $ARCH!"
        exit 1
    fi

    PACKAGE=$(find build -type f -name "*_${ARCH}.click" -print | head -n 1)

    if [ -z "$PACKAGE" ]; then
        echo "[build] Error: No .click package generated for $ARCH!"
        exit 1
    fi

    if ! cp "$PACKAGE" "$STAGING_DIR/"; then
        echo "[build] Failed to stage package for $ARCH!"
        exit 1
    fi

    echo "[build] Build completed for $ARCH!"
done

echo "[build] All builds succeeded!"

mkdir -p build/click || {
    echo "[build] Failed to create build/click/!"
    exit 1
}

echo "[build] Collecting generated packages..."

COUNT=0

for FILE in "$STAGING_DIR/"*.click; do
    if [ ! -f "$FILE" ]; then
        continue
    fi

    if ! mv "$FILE" build/click/; then
        echo "[build] Failed to move $FILE!"
        exit 1
    fi

    COUNT=$((COUNT + 1))
done

if [ "$COUNT" -ne 3 ]; then
    echo "[build] Error: Expected 3 packages, collected $COUNT!"
    exit 1
fi

echo "[build] Successfully collected $COUNT packages in build/click/!"
exit 0
