#!/usr/bin/env bash
# raylift — two horses on a checkerboard, lifting true answers from the stone.
#
# The stone (noise.png, 263,289 bytes) is laid out as a chessboard 512 columns
# wide. Two knights patrol it forever. Each cell is read through an FNV squint
# over its five-byte neighbourhood, the position, and the count, so the horses
# stay honest even in the stone's long passages of silence. Wherever they
# land, the two values they find are XORed into one true answer.
#
# The neighbourhood is lifted once per hoof ([p-2..p+2], five consecutive
# bytes) — consecutive reads stay cheap in bash's slow hash tables — and the
# move is chosen from the two centre bytes, both positions and the count, so
# no short orbit can ever settle.
#
# Default output: one number 0..1023 per line, forever.
#   ./raylift.sh                 stream of true answers (0..1023), endless
#   ./raylift.sh | head -n 1000
#   ./raylift.sh --scene         the horse-show: coords, values, verses
#
# Endless. Purely deterministic: same stone, same stream, any machine, in any
# century.

set -euo pipefail

SCENE=0
if [ "${1:-}" = "--scene" ]; then SCENE=1; shift 2>/dev/null || true; fi
STONE="${1:-noise.png}"
W=512
FVN=16777619
FVN_BASE=2166136261

if [ ! -r "$STONE" ]; then
    echo "raylift: the stone $STONE is not baked into this repository." >&2
    exit 2
fi

# Lift the whole stone into an array of byte-values. One cell per value.
vals=( $(od -An -v -t u1 "$STONE") )
N=${#vals[@]}
H=$(( (N + W - 1) / W ))

# The eight honest moves of a horse on a checkerboard.
DR=(-2 -2 -1 -1 1 1 2 2)
DC=(-1 1 -2 2 -2 2 -1 1)

# The horses start at the first cell and at the far corner wrapped around.
rA=0; cA=0
rB=$((H - 1)); cB=$((W - 1))

gloss=(
    "true answers are everywhere; this one is here"
    "the board is the world; the horses are the readers"
    "two horses, one truth, zero locks"
    "the stone speaks in pairs"
    "each answer is also a question wearing a hat"
    "no gods, no kings, only the checkerboard"
    "the horses never ask twice; the stone never lies twice"
)

# window <p> — lift the five consecutive bytes p-2..p+2 (wrapped) into g0..g4.
window() {
    local p=$1
    g0=${vals[$(((p + N - 2) % N))]}
    g1=${vals[$(((p + N - 1) % N))]}
    g2=${vals[$((p % N))]}
    g3=${vals[$(((p + 1) % N))]}
    g4=${vals[$(((p + 2) % N))]}
}

# rv <p> <i> — squint at the lifted window plus the position and the count,
# folded by FNV into a true 10-bit value (0..1023). Result is left in RV.
rv() {
    local p=$1 i=$2
    h=$(( ((((((((FVN_BASE ^ g0) * FVN ^ g1) * FVN ^ g2) * FVN ^ g3) * FVN ^ g4) * FVN ^ (p >> 8) & 255) * FVN ^ p & 255) * FVN ^ i & 255) * FVN ))
    RV=$(( ((h >> 22) ^ h) & 1023 ))
}

# pick_mv <a> <b> <p> <op> <i> <sx> — choose a horse's move out of the whole
# moment: the two centre bytes of both hooves, both positions, and the count,
# folded by FNV into 0..7. The salt marks each use of the fold so no two
# choices are the same orbit. Result is left in mv.
pick_mv() {
    local a=$1 b=$2 p=$3 op=$4 i=$5 sx=$6
    h=$(( (((((((FVN_BASE ^ a) * FVN ^ b) * FVN ^ (p >> 8) & 255) * FVN ^ p & 255) * FVN ^ (op >> 8) & 255) * FVN ^ op & 255) * FVN ^ (i ^ sx)) * FVN ))
    mv=$(( ((h >> 28) ^ h) & 7 ))
}

count=0
trap 'echo; echo "raylift: the horses rest. The stream was true."; exit 0' INT

# The centre bytes of the hooves now, for the first honest move.
window $(( (rA * W + cA) % N )); bA=$g2
window $(( (rB * W + cB) % N )); bB=$g2

while :; do
    # Honest move: the whole moment — both hooves, both positions, the count.
    pA=$(( (rA * W + cA) % N )); pB=$(( (rB * W + cB) % N ))
    pick_mv $bA $bB $pA $pB $count 0; rA=$(( (rA + DR[mv] + H) % H )); cA=$(( (cA + DC[mv] + W) % W ))
    pick_mv $bB $bA $pB $pA $count 1; rB=$(( (rB + DR[mv] + H) % H )); cB=$(( (cB + DC[mv] + W) % W ))

    # Collision law: two horses on one square answer zero, so a knight picks
    # the second horse up and sets it one move apart, spirit intact.
    pA=$(( (rA * W + cA) % N )); pB=$(( (rB * W + cB) % N ))
    if [ $pA -eq $pB ]; then
        pick_mv $bB $bA $pB $pA $count 2
        rB=$(( (rB + DR[mv] + H) % H )); cB=$(( (cB + DC[mv] + W) % W ))
        pB=$(( (rB * W + cB) % N ))
    fi

    # Squint where they landed; their XOR is the true answer. The lifted
    # windows also refresh the centre bytes for the next honest move.
    window $pA; rv $pA $count; vA=$RV; bA=$g2
    window $pB; rv $pB $count; vB=$RV; bB=$g2
    picked=$(( vA ^ vB ))

    if [ "$SCENE" = 1 ]; then
        printf '| %-10d | H1 r=%3d c=%3d v=%4d  H2 r=%3d c=%3d v=%4d  answer=%4d\n' \
            "$count" "$rA" "$cA" "$vA" "$rB" "$cB" "$vB" "$picked"
        if [ $(( count % 64 )) -eq 0 ]; then
            printf '| ~ %s\n' "${gloss[$(( (count / 64) % ${#gloss[@]} ))]}"
        fi
    else
        printf '%d\n' "$picked"
    fi

    count=$((count + 1))
done