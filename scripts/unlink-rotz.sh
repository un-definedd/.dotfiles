#!/usr/bin/env bash
# Removes symlinks under $HOME that point into this repo (rotz leftovers) so chezmoi
# can write real files. Only the links are removed, never their targets.
set -Eeuo pipefail

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
apply=0
[[ ${1:-} == --apply ]] && apply=1

mapfile -d '' links < <(
    find "$HOME" -maxdepth 6 \
        \( -path "$repo" -o -path "$HOME/.cache" -o -path "$HOME/.local/share/mise" -o -path "$HOME/.local/share/Trash" -o -name node_modules \) -prune \
        -o -type l -print0 2>/dev/null
)

count=0
for link in "${links[@]}"; do
    target=$(readlink -m -- "$link")
    [[ $target == "$repo" || $target == "$repo"/* ]] || continue
    count=$((count + 1))
    if ((apply)); then
        unlink -- "$link"
        echo "removed  ${link/#$HOME/\~} -> ${target/#$HOME/\~}"
    else
        echo "would remove  ${link/#$HOME/\~} -> ${target/#$HOME/\~}"
    fi
done

if ((count == 0)); then
    echo "no links into $repo"
elif ((!apply)); then
    echo "$count link(s); re-run with --apply to remove them"
fi
