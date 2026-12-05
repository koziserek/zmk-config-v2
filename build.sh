#!/usr/bin/env bash
# Local ZMK build for this config.
#
# Usage: ./build.sh [-u] [-p] [shield ...]
#   -u        run `west update` first (needed after editing config/west.yml)
#   -p        pristine build (clean rebuild)
#   shield    build only these shields (default: every shield in build.yaml)
#
# Env: ZMK_WS  west workspace (default: ../zmk-workspace next to this repo)
# Output: firmware/<shield>-<board>.uf2
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WS="${ZMK_WS:-$(dirname "$REPO")/zmk-workspace}"

# Re-run inside the Nix toolchain shell if west/arm-gcc aren't available.
if [[ -z "${IN_ZMK_NIX_SHELL:-}" ]] && ! command -v west >/dev/null; then
    exec env IN_ZMK_NIX_SHELL=1 nix-shell "$REPO/shell.nix" --run "$(printf '%q ' "$0" "$@")"
fi

update=0
pristine=auto
while getopts "up" opt; do
    case $opt in
        u) update=1 ;;
        p) pristine=always ;;
        *) sed -n '2,10p' "$0"; exit 1 ;;
    esac
done
shift $((OPTIND - 1))

# First run: create the workspace, with config/ linked to this repo.
if [[ ! -d "$WS/.west" ]]; then
    echo "==> Creating west workspace in $WS"
    mkdir -p "$WS"
    ln -sfn "$REPO/config" "$WS/config"
    (cd "$WS" && west init -l config)
    update=1
fi

cd "$WS"
if [[ $update -eq 1 ]]; then
    echo "==> west update"
    west update --narrow -o=--depth=1
    west zephyr-export >/dev/null
fi

# board/shield pairs from build.yaml (uncommented `- board:` / `shield:` lines)
mapfile -t targets < <(awk '
    /^[[:space:]]*#/ { next }
    /^[[:space:]]*- board:/ { if (b != "") print b " " s; b = $3; s = "" }
    /^[[:space:]]*shield:/  { s = $2 }
    END { if (b != "") print b " " s }
' "$REPO/build.yaml")

mkdir -p "$REPO/firmware"
built=()
for t in "${targets[@]}"; do
    board="${t%% *}"
    shield="${t#* }"
    if [[ $# -gt 0 ]] && [[ ! " $* " == *" $shield "* ]]; then
        continue
    fi
    # one build dir per board+shield: the dongle shield is built for two boards
    bdir="build/${shield}-${board%%/*}"
    echo "==> Building $shield ($board)"
    west build -s zmk/app -d "$bdir" -b "$board" -p "$pristine" -- \
        -DSHIELD="$shield" \
        -DZMK_CONFIG="$REPO/config" \
        -DZMK_EXTRA_MODULES="$REPO"
    out="$REPO/firmware/${shield}-${board%%/*}.uf2"
    cp "$bdir/zephyr/zmk.uf2" "$out"
    built+=("$out")
done

if [[ ${#built[@]} -eq 0 ]]; then
    echo "No matching shields in build.yaml for: $*" >&2
    exit 1
fi
echo
echo "Done:"
printf '  %s\n' "${built[@]}"
