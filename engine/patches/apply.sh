#!/usr/bin/env bash
# Applies engine/patches/<prefix>*.patch to a source tree (a git checkout at the pinned commit).
#   engine/patches/apply.sh <source dir> voxel_   # the voxel module (modules/voxel)
#   engine/patches/apply.sh <source dir> godot_   # Godot itself
# Patches overlap (voxel_collision_merge builds on voxel_greedy_merge), so one can't be checked on its own
# against a patched tree. The set applied is stamped in <source dir>/.void_patches_<prefix>: the same set
# again does nothing; another set resets the tree's tracked files and applies them all, in passes until
# every patch is in (a patch that never applies stops the build).
set -Eeuo pipefail
SRC="$1"
PREFIX="$2"
HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
patches=()
for patch in "$HERE/$PREFIX"*.patch; do [[ -e "$patch" ]] && patches+=("$patch"); done
STAMP="$SRC/.void_patches_$PREFIX"
want="$(cat /dev/null "${patches[@]}" | sha256sum | cut -d' ' -f1)"
if [[ -f "$STAMP" && "$(cat "$STAMP")" == "$want" ]]; then
    echo "$PREFIX patches up to date (${#patches[@]})"
    exit 0
fi
if ! git -C "$SRC" diff --quiet; then
    echo "resetting $SRC to its commit before applying the $PREFIX patches"
    git -C "$SRC" checkout -q -- .
fi
pending=("${patches[@]}")
while ((${#pending[@]})); do
    left=()
    for patch in "${pending[@]}"; do
        if git -C "$SRC" apply "$patch" 2>/dev/null; then
            echo "applied $(basename "$patch")"
        else
            left+=("$patch")
        fi
    done
    if ((${#left[@]} == ${#pending[@]})); then
        for patch in "${left[@]}"; do
            echo "does not apply: $(basename "$patch")" >&2
            git -C "$SRC" apply --check "$patch" >&2 || true
        done
        exit 1
    fi
    pending=("${left[@]}")
done
echo "$want" > "$STAMP"
