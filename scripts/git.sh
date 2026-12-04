#!/bin/sh

finish() {
    STATUS=$?
    sleep 1
    echo "[git] Process finish with status: $STATUS"
}

trap finish EXIT

echo "[git] Staging all changes..."
if ! git add .; then
    echo "[git] Failed to stage files!"
    exit 1
fi

echo "[git] Files to be committed:"
git status -s

printf "[git] Do you want to continue? (Y/n): "
read -r CONFIRM

# Aceita vazio (Enter direto), 'y' ou 'Y'
case "$CONFIRM" in
    ""|[yY]|[yY][eE][sS])
        ;;
    *)
        echo "[git] Aborted by user. Unstaging files..."
        git reset > /dev/null
        exit 1
        ;;
esac

printf "[git] Set commit name: "
read -r COMMIT_MSG

if [ -z "$COMMIT_MSG" ]; then
    echo "[git] Failed: Commit message cannot be empty!"
    exit 1
fi

if ! git commit -m "$COMMIT_MSG"; then
    echo "[git] Failed"
    exit 1
fi

# Pega a branch atual para sugerir como padrão
CURRENT_BRANCH=$(git branch --show-current 2>/dev/null || echo "main")

printf "[git] Set branch (default: %s): " "$CURRENT_BRANCH"
read -r BRANCH

# Se o usuário apenas apertar Enter, usa a branch atual
if [ -z "$BRANCH" ]; then
    BRANCH="$CURRENT_BRANCH"
fi

echo "[git] Pushing to origin/$BRANCH..."
if git push origin "$BRANCH"; then
    echo "[git] Sucess commit"
    exit 0
else
    echo "[git] Failed"
    exit 1
fi
