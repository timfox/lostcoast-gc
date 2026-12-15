#!/usr/bin/env bash
# Dolphin CapFaces smoke probe for out/lostcoastgc.iso
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1091
source "$SCRIPT_DIR/env.sh"

ISO="${1:-$LCGC_ISO}"
[[ -f "$ISO" ]] || { echo "error: missing ISO $ISO" >&2; exit 1; }

DOLPHIN_USER="${LCGC_DOLPHIN_USER:-$HOME/.local/share/lostcoast-gc/dolphin}"
NOTE_DIR="$LCGC_NOTES"
STAMP="$(date +%Y%m%d-%H%M%S)"
mkdir -p "$DOLPHIN_USER" "$NOTE_DIR" "$LCGC_SHOTS"
LOGDIR="$(mktemp -d "$NOTE_DIR/dolphin-probe-$STAMP.XXXXXX")"

lcgc_pkill_own_dolphin "$DOLPHIN_USER"

if [[ -z "${DOLPHIN_BIN:-}" ]]; then
	if [[ -x "$LCGC_ENGINE/3rdparty/dolphin/build/Binaries/xash-gc-dolphin" ]]; then
		DOLPHIN_BIN="$LCGC_ENGINE/3rdparty/dolphin/build/Binaries/xash-gc-dolphin"
	elif [[ -x "$LCGC_ENGINE/3rdparty/dolphin/build/Binaries/dolphin-emu" ]]; then
		DOLPHIN_BIN="$LCGC_ENGINE/3rdparty/dolphin/build/Binaries/dolphin-emu"
	elif command -v dolphin-emu >/dev/null 2>&1; then
		DOLPHIN_BIN="$(command -v dolphin-emu)"
	elif command -v dolphin-emu-nogui >/dev/null 2>&1; then
		DOLPHIN_BIN="$(command -v dolphin-emu-nogui)"
	else
		echo "error: no Dolphin found (build engine/3rdparty/dolphin or set DOLPHIN_BIN)" >&2
		exit 1
	fi
fi

# Ensure OSReport lands in Logs/dolphin.log for batch probes.
mkdir -p "$DOLPHIN_USER/Config" "$DOLPHIN_USER/Logs"
if [[ ! -f "$DOLPHIN_USER/Config/Logger.ini" ]]; then
	cat > "$DOLPHIN_USER/Config/Logger.ini" <<'EOF'
[Options]
WriteToFile = True
WriteToConsole = True
Verbosity = 4
[Logs]
OSREPORT = True
BOOT = True
OSREPORT_HLE = True
EOF
fi

TIMEOUT="${DOLPHIN_TIMEOUT:-90}"
BATCH_ARGS=()
# Headless Null video avoids GUI segfaults on this host; OSReport still flows.
# Set DOLPHIN_VIDEO=OGL (and DOLPHIN_BATCH=0) for DumpFramesAsImages stills.
VIDEO_BACKEND="${DOLPHIN_VIDEO:-Null}"
if [[ "${DOLPHIN_BATCH:-1}" != "0" ]]; then
	BATCH_ARGS=(-b -v "$VIDEO_BACKEND")
else
	BATCH_ARGS=(-v "$VIDEO_BACKEND")
fi
echo "==> Dolphin CapFaces smoke ($TIMEOUT s) bin=$(basename "$DOLPHIN_BIN") user=$DOLPHIN_USER ${BATCH_ARGS[*]}"
: > "$DOLPHIN_USER/Logs/dolphin.log"
touch "$LOGDIR/probe-start"
set +e
timeout --signal=KILL "$TIMEOUT" "$DOLPHIN_BIN" -u "$DOLPHIN_USER" "${BATCH_ARGS[@]}" -e "$ISO" \
	>"$LOGDIR/stdout.log" 2>"$LOGDIR/stderr.log"
RC=$?
set -e

# Collect Dolphin Logger output if present
if [[ -f "$DOLPHIN_USER/Logs/dolphin.log" ]]; then
	cp -f "$DOLPHIN_USER/Logs/dolphin.log" "$LOGDIR/dolphin.log"
fi

# DumpFrames / framedumps (also honor GFX.ini DumpPath redirect)
DUMP_DIRS=(
	"$DOLPHIN_USER/Screenshots"
	"$DOLPHIN_USER/Dump/Frames"
	"$DOLPHIN_USER/Dump"
)
if [[ -f "$DOLPHIN_USER/Config/GFX.ini" ]]; then
	dump_path="$(awk -F' *= *' '/^DumpPath *=/{print $2; exit}' "$DOLPHIN_USER/Config/GFX.ini" || true)"
	if [[ -n "$dump_path" ]]; then
		DUMP_DIRS+=("$dump_path" "$(dirname "$dump_path")")
	fi
fi
for dir in "${DUMP_DIRS[@]}"; do
	[[ -d "$dir" ]] || continue
	find "$dir" -type f -newer "$LOGDIR/probe-start" \( -name '*.png' -o -name '*.jpg' -o -name '*.bmp' -o -name '*.avif' -o -name '*.tga' \) \
		-printf '%T@ %p\n' 2>/dev/null \
		| sort -nr | head -40 | while read -r _ p; do
			cp -f "$p" "$LCGC_SHOTS/" 2>/dev/null || true
			cp -f "$p" "$LOGDIR/" 2>/dev/null || true
		done || true	# head closes the pipe early; pipefail then killed the probe
done

PASS=0
# Older discs log the CapFaces pack. The world-DL route never does: it draws
# the map and keeps presenting. Boot flag alone is not enough, and a skyline
# line is not enough either (that prints before the second-frame hang).
if grep -Eiq 'CapFaces pack loaded.*faces=[1-9]|CapFaces pack loaded faces=[1-9]' \
	"$LOGDIR/dolphin.log" "$LOGDIR/stderr.log" "$LOGDIR/stdout.log" 2>/dev/null; then
	PASS=1
fi
if grep -Eiq 'newgame frame 2 HUD done|frame heartbeat .*world_ready=1([[:space:]]|$)' \
	"$LOGDIR/dolphin.log" "$LOGDIR/stderr.log" "$LOGDIR/stdout.log" 2>/dev/null; then
	PASS=1
fi
# A successful guest marker can precede an emulator crash. The probe
# normally ends when timeout kills Dolphin (137 or 124).
case "$RC" in
	0|124|137) ;;
	*) echo "error: Dolphin exited with status $RC" >&2; PASS=0 ;;
esac
# Hard fail markers override.
if grep -Eiq 'FATAL: Cannot initialize game data path|MISSING GAME DATA|boot fatal|Xash3D GameCube: PANIC exception [0-9]+|Exception [(](DSI|ISI|Program)[)] occurred|CapFaces pack reject|CapFaces pack open miss|Xash3D GameCube: TAS load failed path=' \
	"$LOGDIR/dolphin.log" "$LOGDIR/stderr.log" "$LOGDIR/stdout.log" 2>/dev/null; then
	PASS=0
fi

# A disc that asks for a replay but never reaches the point where the engine
# loads it (the fixed-eye smoke boot does not) proves nothing about the replay.
REPLAY_NOTE=""
if grep -Eq 'disc boot override tas ' "$LOGDIR/dolphin.log" 2>/dev/null \
	&& ! grep -Eq 'probe tas begin|TAS load failed path=' "$LOGDIR/dolphin.log" 2>/dev/null; then
	REPLAY_NOTE="NOTE: replay requested by the disc but never loaded in this run; replay not exercised"
fi
# Loaded is not the same as played: the pad poll waits for the client to finish
# sign-on, and the fixed-eye boot stops at signon=2.
if grep -Eq 'probe tas begin' "$LOGDIR/dolphin.log" 2>/dev/null \
	&& ! grep -Eq 'probe tas frame=' "$LOGDIR/dolphin.log" 2>/dev/null; then
	REPLAY_NOTE="NOTE: replay loaded but no pad segment ran (client never finished sign-on); replay not exercised"
fi

# A replay that begins but never completes, or whose look sticks leave the
# camera where it started, is not proof the pad path works.
if grep -Eq 'probe tas frame=' "$LOGDIR/dolphin.log" 2>/dev/null; then
	if ! grep -Eq 'probe tas complete' "$LOGDIR/dolphin.log" 2>/dev/null; then
		REPLAY_NOTE="NOTE: replay started but did not complete in this run"
	elif grep -Eq 'probe tas look axes yaw=-?[1-9]' "$LOGDIR/dolphin.log" 2>/dev/null \
		&& [[ "$(grep -Eo 'probe tas look axes .* view=[-0-9.,]+' "$LOGDIR/dolphin.log" | sed 's/.*view=//' | sort -u | wc -l)" -lt 2 ]]; then
		REPLAY_NOTE="NOTE: replay look sticks were nonzero but the view never changed"
	elif grep -Eq 'probe tas walk offset=-?[1-9]' "$LOGDIR/dolphin.log" 2>/dev/null \
		&& [[ "$(grep -Eo 'probe tas walk offset=.* eye=[-0-9,]+' "$LOGDIR/dolphin.log" | sed 's/.*eye=//' | sort -u | wc -l)" -lt 2 ]]; then
		REPLAY_NOTE="NOTE: replay walk offset was nonzero but the eye never moved"
	fi
fi

{
	echo "# CapFaces smoke $STAMP"
	echo "iso=$ISO"
	echo "rc=$RC pass=$PASS"
	echo "logdir=$LOGDIR"
	echo "dolphin=$DOLPHIN_BIN"
	for stream in dolphin.log stderr.log stdout.log; do
		heartbeat="$(grep -i 'frame heartbeat ' "$LOGDIR/$stream" | tail -1 || true)"
		if [[ -n "$heartbeat" ]]; then
			echo "last_heartbeat=$heartbeat"
			break
		fi
	done
	grep -Eih 'CapFaces|gcmap|MAP_READY|SOUNDSCAPE|soundscape|audio telemetry|world texture pack|gamecube.cfg|gamedir|fatal|Exception [(]|DSI|gccapfacessmoke|linked gamedir|TAS load failed path=|base path|DVD boot|Xash3D GameCube: PANIC exception' \
		"$LOGDIR/dolphin.log" "$LOGDIR/stderr.log" "$LOGDIR/stdout.log" 2>/dev/null | tail -80 || true
} | tee "$LOGDIR/summary.txt"

if (( PASS )); then
	[[ -z "$REPLAY_NOTE" ]] || echo "$REPLAY_NOTE"
	echo "CAPFACES_SMOKE: PASS"
	exit 0
fi
echo "CAPFACES_SMOKE: FAIL (see $LOGDIR)"
exit 1
