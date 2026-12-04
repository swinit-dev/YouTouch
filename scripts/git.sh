#!/bin/sh

finish() {
    STATUS=$?
    sleep 1
    echo "[git] Process finished with status: $STATUS"
}

trap finish EXIT

if ! git rev-parse --is-inside-work-tree > /dev/null 2>&1; then
    echo "[git] Error: Not inside a Git repository!"
    exit 1
fi

echo "[git] Staging all changes..."
if ! git add .; then
    echo "[git] Failed to stage files!"
    exit 1
fi

echo "[git] Files to be committed:"
git status -s

printf "[git] Do you want to continue? (Y/n): "
read -r CONFIRM

case "$CONFIRM" in
    ""|[yY]|[yY][eE][sS])
        ;;
    *)
        echo "[git] Aborted by user."
        git reset -q
        exit 1
        ;;
esac

printf "[git] Set commit message: "
read -r COMMIT_MSG

if [ -z "$COMMIT_MSG" ]; then
    echo "[git] Error: Commit message cannot be empty!"
    git reset -q
    exit 1
fi

CURRENT_BRANCH=$(git branch --show-current)

if [ -z "$CURRENT_BRANCH" ]; then
    echo "[git] Error: Detached HEAD. Checkout a branch first."
    git reset -q
    exit 1
fi

printf "[git] Set branch (default: %s): " "$CURRENT_BRANCH"
read -r BRANCH

if [ -z "$BRANCH" ]; then
    BRANCH="$CURRENT_BRANCH"
fi

if [ "$BRANCH" != "$CURRENT_BRANCH" ]; then
    echo "[git] Error: Selected branch differs from current branch."
    echo "[git] Current branch: $CURRENT_BRANCH"
    echo "[git] Selected branch: $BRANCH"
    git reset -q
    exit 1
fi

if ! git check-ref-format --branch "$BRANCH" > /dev/null 2>&1; then
    echo "[git] Error: Invalid branch name!"
    git reset -q
    exit 1
fi

if ! git commit -m "$COMMIT_MSG"; then
    echo "[git] Commit failed."
    git reset -q
    exit 1
fi

echo "[git] Pushing to origin/$BRANCH..."

if git push origin "$BRANCH"; then
    echo "[git] Commit successful!"
    exit 0
else
    echo "[git] Push failed. Commit remains local."
    exit 1
fi
