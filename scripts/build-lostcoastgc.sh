#!/usr/bin/env bash
# Build lostcoastgc.dol + lostcoastgc.iso into this repo's out/ only.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

# Keep a relative replay path anchored to the caller while packaging changes directories.
if [[ -n "${LCGC_TAS:-}" && "$LCGC_TAS" != /* ]]; then
	LCGC_TAS="$PWD/$LCGC_TAS"
fi

usage() {
	cat <<'EOF'
usage: scripts/build-lostcoastgc.sh [options]

  --dol-only     build/link lostcoastgc.dol only
  --iso-only     package out/lostcoastgc.iso from existing DOL + bake
  --skip-bake    reuse cache/bake (default: bake if packs missing)
  --skip-hlsdk   reuse existing OUT/hlsdk-gamecube/lostcoast (or valve copy)
  --menu         retail title menu boot (New Game → d2_lostcoast); not VST/smoke
  -h, --help
EOF
}

DOL_ONLY=0
ISO_ONLY=0
SKIP_BAKE=0
SKIP_HLSDK=0
MENU=0

while [[ $# -gt 0 ]]; do
	case "$1" in
		--dol-only) DOL_ONLY=1 ;;
		--iso-only) ISO_ONLY=1 ;;
		--skip-bake) SKIP_BAKE=1 ;;
		--skip-hlsdk) SKIP_HLSDK=1 ;;
		--menu) MENU=1; export LCGC_MENU=1 ;;
		-h|--help) usage; exit 0 ;;
		*) echo "unknown option: $1" >&2; usage >&2; exit 2 ;;
	esac
	shift
done

if (( DOL_ONLY && ISO_ONLY )); then
	echo "error: choose either --dol-only or --iso-only" >&2
	exit 2
fi

if (( ! DOL_ONLY )) && [[ -n "${LCGC_TAS:-}" ]]; then
	if [[ ! -f "$LCGC_TAS" || ! -r "$LCGC_TAS" ]]; then
		echo "error: requested TAS replay is missing or unreadable: $LCGC_TAS" >&2
		exit 2
	fi
	if [[ ! -s "$LCGC_TAS" ]]; then
		echo "error: requested TAS replay is empty: $LCGC_TAS" >&2
		exit 2
	fi
fi

# shellcheck disable=SC1091
source "$SCRIPT_DIR/env.sh"
lcgc_require_content

BAKE="$LCGC_CACHE/bake"
ENGINE_DOL="$LCGC_ENGINE/OUT/bin/lostcoastgc.dol"
ENGINE_HLSDK_VALVE="$LCGC_ENGINE/OUT/hlsdk-gamecube/valve"
ENGINE_HLSDK_LC="$LCGC_ENGINE/OUT/hlsdk-gamecube/lostcoast"

if (( ! SKIP_BAKE )); then
	if [[ ! -f "$BAKE/media/cf_d2_lostcoast.gcp" ]]; then
		bash "$SCRIPT_DIR/bake-lostcoast.sh"
	else
		echo "==> reusing bake at $BAKE"
	fi
fi

if (( ! ISO_ONLY )); then
	echo "==> [lostcoast-gc] building CapFaces-smoke DOL (profile=lostcoast)"
	# Death tests bind a pad button to "kill". That is fine in a replay build,
	# but a disc someone plays must never have it.
	pad_src="$LCGC_ENGINE/engine/platform/gamecube/in_gamecube.c"
	if [[ -z "${LCGC_TAS:-}" ]] && grep -Eq '\{[[:space:]]*K_[A-Z0-9_]+,[[:space:]]*"kill"' "$pad_src"; then
		echo "error: a controller button is bound to \"kill\" in $pad_src" >&2
		echo "       remove the test bind, or set LCGC_TAS for a replay build" >&2
		exit 2
	fi
	if [[ -z "${XASH_GAMECUBE_OGC_STACK:-}" ]]; then
		if [[ -d /opt/devkitpro/libogc ]]; then
			export XASH_GAMECUBE_OGC_STACK=libogc
		elif [[ -d /home/tim/Desktop/dod-gc/out/network-toolchain/devkitpro/libogc2 ]]; then
			export DEVKITPRO="${DEVKITPRO:-/home/tim/Desktop/dod-gc/out/network-toolchain/devkitpro}"
			export XASH_GAMECUBE_OGC_STACK=libogc2
		else
			export XASH_GAMECUBE_OGC_STACK=auto
		fi
	fi
	export XASH_GAMECUBE_LINK_BBA="${XASH_GAMECUBE_LINK_BBA:-0}"
	# Share the engine flock with dod-gc/HL1 — a private lock lets concurrent
	# configures poison XASH_GAMEDIR into valve/dod while still emitting lostcoastgc.dol.
	export XASH_GAMECUBE_BUILD_LOCK="${XASH_GAMECUBE_BUILD_LOCK:-$LCGC_ENGINE/.ai/build-gamecube.lock}"
	echo "    OGC stack=$XASH_GAMECUBE_OGC_STACK DEVKITPRO=${DEVKITPRO:-/opt/devkitpro}"
	echo "    build lock=$XASH_GAMECUBE_BUILD_LOCK"

	if (( ! SKIP_HLSDK )); then
		if [[ ! -s "$ENGINE_HLSDK_LC/dlls/libhl_gamecube_ppc.a" ]]; then
			if [[ -s "$ENGINE_HLSDK_VALVE/dlls/libhl_gamecube_ppc.a" ]]; then
				echo "==> copying valve HLSDK archives → lostcoast profile"
				mkdir -p "$ENGINE_HLSDK_LC"
				cp -a "$ENGINE_HLSDK_VALVE/." "$ENGINE_HLSDK_LC/"
			else
				echo "==> building valve HLSDK then cloning to lostcoast"
				cd "$LCGC_ENGINE"
				HLSDK_GAMECUBE_GAMEDIR=valve bash scripts/hlsdk-gamecube-build.sh
				mkdir -p "$ENGINE_HLSDK_LC"
				cp -a "$ENGINE_HLSDK_VALVE/." "$ENGINE_HLSDK_LC/"
			fi
		fi
		# An existing archive is only good for the sources it was built from.
		# Compare names and contents, not timestamps: a deleted file, or one
		# restored with an older date, has no file newer than the archive.
		hlsdk_dir="${HLSDK_PORTABLE_DIR:-$LCGC_ENGINE/3rdparty/hlsdk-portable}"
		hlsdk_stamp="$ENGINE_HLSDK_LC/.lostcoast-sources.md5"
		hlsdk_manifest() {
			( cd "$hlsdk_dir" || exit 1
			  dirs=()
			  for d in dlls cl_dll pm_shared game_shared common engine public; do
				[[ -d "$d" ]] && dirs+=("$d")
			  done
			  (( ${#dirs[@]} )) || exit 0
			  find -L "${dirs[@]}" -type f \( -name '*.c' -o -name '*.cpp' -o -name '*.h' \) -print0 \
				| LC_ALL=C sort -z | xargs -0 -r md5sum )
		}
		hlsdk_now="$(hlsdk_manifest)"
		if [[ ! -f "$hlsdk_stamp" || "$hlsdk_now" != "$(cat "$hlsdk_stamp")" ]]; then
			echo "==> game code changed; rebuilding HLSDK"
			(
				cd "$LCGC_ENGINE"
				if git rev-parse --show-toplevel >/dev/null 2>&1; then
					# The engine script checks out this ref: keep the one we are on.
					branch="$(git -C "$hlsdk_dir" symbolic-ref -q --short HEAD \
						|| git -C "$hlsdk_dir" rev-parse HEAD 2>/dev/null || true)"
				else
					# Engine git unreachable: an empty throwaway repository gives the
					# script its root and makes its branch checkout a no-op.
					tmp="$(mktemp -d)"
					trap 'rm -rf "$tmp"' EXIT
					git init -q -b as-is "$tmp"
					git -C "$tmp" -c user.name=build -c user.email=build@localhost \
						-c commit.gpgsign=false commit -q --allow-empty -m as-is
					export GIT_DIR="$tmp/.git" GIT_WORK_TREE="$PWD"
					branch=as-is
				fi
				HLSDK_GAMECUBE_BRANCH="${branch:-as-is}" HLSDK_GAMECUBE_GAMEDIR=lostcoast \
					bash scripts/hlsdk-gamecube-build.sh
			)
			# Only reached when the rebuild succeeded (set -e).
			printf '%s\n' "$hlsdk_now" > "$hlsdk_stamp"
		fi
	fi

	cd "$LCGC_ENGINE"
	# Distclean when the tip DOL still embeds the wrong gamedir (stale .o defines).
	# Avoid `grep -q` under pipefail — early close SIGPIPEs strings → false negative.
	if [[ -f "$ENGINE_DOL" ]] && ! strings "$ENGINE_DOL" | grep 'Need sd:/xash3d/lostcoast' >/dev/null; then
		echo "==> tip DOL gamedir stale; waf distclean before lostcoast rebuild"
		./waf distclean || true
		rm -rf build
	fi
	# The engine build finds its root with git. A linked worktree whose main
	# repository is on an unmounted drive still has all its sources, so give
	# that one command a throwaway git directory instead of failing.
	GIT_FALLBACK=()
	if ! git rev-parse --show-toplevel >/dev/null 2>&1; then
		git_tmp="$(mktemp -d)"
		trap 'rm -rf "$git_tmp"' EXIT
		git init -q "$git_tmp"
		GIT_FALLBACK=(GIT_DIR="$git_tmp/.git" GIT_WORK_TREE="$PWD")
		echo "WARNING: git metadata for $LCGC_ENGINE is unreachable; building its files as they are" >&2
	fi
	env "${GIT_FALLBACK[@]}" \
		XASH3D_GC_SKIP_DISC_BUILD=1 \
		HLSDK_GAMECUBE_GAMEDIR=lostcoast \
		bash scripts/build-gamecube.sh --game-profile=lostcoast

	[[ -f "$ENGINE_DOL" ]] || { echo "error: expected $ENGINE_DOL" >&2; exit 1; }
	if ! strings "$ENGINE_DOL" | grep 'Need sd:/xash3d/lostcoast' >/dev/null; then
		echo "error: $ENGINE_DOL linked without XASH_GAMEDIR=lostcoast (waf race?)" >&2
		strings "$ENGINE_DOL" | grep 'Need sd:/xash3d' >&2 || true
		exit 1
	fi
	mkdir -p "$LCGC_OUT"
	cp -f "$ENGINE_DOL" "$LCGC_DOL"
	echo "DOL → $LCGC_DOL (gamedir=lostcoast verified)"
fi

# The DOL step leaves the shell in the engine checkout. Staging and packaging
# must run from here: packaged from the engine directory the disc comes out
# 1.6 MB larger and the characters' textures load as garbage (577 "dims out
# of range" errors, then the game stops logging), while --iso-only, which
# never changed directory, made a good disc from the same files.
cd "$LCGC_ROOT"

if (( DOL_ONLY )); then
	exit 0
fi

# Keep the requested DOL intact, especially for reproducible --iso-only
# captures. Fall back to the engine artifact only when no DOL exists yet.
if [[ ! -f "$LCGC_DOL" && -f "$ENGINE_DOL" ]] && strings "$ENGINE_DOL" | grep 'Need sd:/xash3d/lostcoast' >/dev/null; then
	mkdir -p "$LCGC_OUT"
	cp -f "$ENGINE_DOL" "$LCGC_DOL"
fi
[[ -f "$LCGC_DOL" ]] || { echo "error: missing $LCGC_DOL (build DOL first)" >&2; exit 1; }
if ! strings "$LCGC_DOL" | grep 'Need sd:/xash3d/lostcoast' >/dev/null; then
	echo "error: $LCGC_DOL is not a lostcoast-linked DOL; rebuild with --dol-only" >&2
	strings "$LCGC_DOL" | grep 'Need sd:/xash3d' >&2 || true
	exit 1
fi

bash "$SCRIPT_DIR/stage-lean-lostcoast.sh" d2_lostcoast
STAGE="${LCGC_STAGE:-$XASH3D_GC_ISO_CACHE/lostcoast-smoke}"

# Minimal GoldSrc boot files the smoke/retail disc tooling expects.
for f in default.cfg config.cfg valve.rc; do
	[[ -f "$STAGE/$f" ]] || echo "" > "$STAGE/$f"
done
# Tiny palette/colormap stubs if absent (engine may soft-fail without them).
mkdir -p "$STAGE/gfx"
if [[ ! -f "$STAGE/gfx/palette.lmp" && -f "$LCGC_ENGINE/OUT/valve/gfx/palette.lmp" ]]; then
	cp -f "$LCGC_ENGINE/OUT/valve/gfx/palette.lmp" "$STAGE/gfx/" 2>/dev/null || true
	cp -f "$LCGC_ENGINE/OUT/valve/gfx/colormap.lmp" "$STAGE/gfx/" 2>/dev/null || true
fi
# Prefer engine valve palette from a known HL1 tree if present.
if [[ ! -f "$STAGE/gfx/palette.lmp" ]]; then
	for cand in \
		"$LCGC_ENGINE/3rdparty/hlsdk-portable/valve/gfx/palette.lmp" \
		/home/tim/snap/steam/common/.local/share/Steam/steamapps/common/Half-Life/valve/gfx/palette.lmp
	do
		if [[ -f "$cand" ]]; then
			cp -f "$cand" "$STAGE/gfx/palette.lmp"
			cp -f "$(dirname "$cand")/colormap.lmp" "$STAGE/gfx/colormap.lmp" 2>/dev/null || true
			break
		fi
	done
fi

# Nest as parent/lostcoast so GC FST is xash3d/lostcoast/... matching boot cfg path.
NEST="$XASH3D_GC_ISO_CACHE/lostcoast-nest"
rm -rf "$NEST"
mkdir -p "$NEST"
cp -a "$STAGE" "$NEST/lostcoast"

# Boot cfg: CapFaces smoke by default, or retail title menu with --menu / LCGC_MENU=1.
if [[ "${LCGC_MENU:-0}" == "1" || "$MENU" -eq 1 ]]; then
	cat > "$NEST/lostcoast/gamecube.cfg" <<'EOF'
# Retail Lost Coast title menu → New Game → d2_lostcoast (LCG-7)
startmap d2_lostcoast
gcworldrender
gcplayerinput
menuauto
EOF
	echo "  + gamecube.cfg: retail menu (startmap d2_lostcoast, menuauto)"
else
	# CapFaces smoke + retail title plaque (Lost Coast background01 in gc_menu).
	# CapFaces eye0 bake angles (HL: +pitch looks down toward waterline).
	cat > "$NEST/lostcoast/gamecube.cfg" <<'EOF'
gccapfacessmoke
gcworldrender
map d2_lostcoast
dumpframes
# Opening eye, turned toward the boats (yaw 304). Yaw 91 looks up the cliff.
# Frame 256 of the reference ride, a third of the way from node 6
# (1458, 1863, 170 yaw 120) to node 7 (764, 3406, 75 yaw 175).
dumpeye 1236 2357 140 0 138
# Optional stress cam: uncomment gcvst to ride ptrack_vst instead of dumpeye.
#gcvst
gcplayerinput
gcplayercam
EOF
	# Optional still-eye override: LCGC_DUMP_EYE="x y z [pitch] [yaw]"
	if [[ -n "${LCGC_DUMP_EYE:-}" ]]; then
		sed -i "s/^dumpeye .*/dumpeye ${LCGC_DUMP_EYE}/" "$NEST/lostcoast/gamecube.cfg"
		echo "  + gamecube.cfg: dumpeye ${LCGC_DUMP_EYE}"
	fi
	# LCGC_VST=1: video-stress-test disc — ride the retail ptrack_vst flythrough
	# (whole-map coverage for render parity). Pair with a private LCGC_ISO and
	# XASH3D_GC_ISO_CACHE so the still-eye disc is left alone (scripts/probe-vst.sh).
	if [[ "${LCGC_VST:-0}" == "1" ]]; then
		sed -i 's/^#gcvst$/gcvst/' "$NEST/lostcoast/gamecube.cfg"
		# Prefer the on-rails ride; leave dumpeye commented so GetArgv does not
		# bake a still-eye path when gcvst wins later.
		sed -i 's/^dumpeye /#dumpeye /' "$NEST/lostcoast/gamecube.cfg"
		echo "  + gamecube.cfg: gcvst (stress flythrough)"
		# LCGC_PROFILE=1: host stage profiler (-gcprofile) for frame-time work.
		if [[ "${LCGC_PROFILE:-0}" == "1" ]]; then
			echo "profile" >> "$NEST/lostcoast/gamecube.cfg"
			echo "  + gamecube.cfg: profile"
		fi
	fi
fi
# LCGC_EXTRA_CFG="word ..." appends lines to the boot file, e.g.
# lcscenetest (read by lostcoast_npcs.cpp) to start the fisherman's intro
# scene in a probe with nobody at the controls.
for w in ${LCGC_EXTRA_CFG:-}; do
	echo "$w" >> "$NEST/lostcoast/gamecube.cfg"
	echo "  + gamecube.cfg: $w"
done
# LCGC_TAS=path/to/name.tas: replay a pad script (engine tas_gamecube.c:
# "frames buttons stickX stickY cstickX cstickY" a line) so a probe can walk
# the player with nobody at the controls.
if [[ -n "${LCGC_TAS:-}" ]]; then
	mkdir -p "$NEST/lostcoast/tas"
	replay_name="${LCGC_TAS##*/}"
	replay_name="${replay_name%.tas}"
	# Disc boot reads one line and stores the replay name in a 32-byte buffer.
	if ! (export LC_ALL=C; [[ "$replay_name" =~ ^[a-zA-Z0-9_-][a-zA-Z0-9_\ -]{0,30}$ ]]); then
		replay_name=replay
	fi
	cp -L -- "$LCGC_TAS" "$NEST/lostcoast/tas/$replay_name.tas"
	echo "tas $replay_name" >> "$NEST/lostcoast/gamecube.cfg"
	echo "  + gamecube.cfg: tas $replay_name"
fi
# Ensure nest liblist carries startmap for menu New Game.
if [[ -f "$NEST/lostcoast/liblist.gam" ]] && ! grep -q '^startmap' "$NEST/lostcoast/liblist.gam"; then
	echo 'startmap "d2_lostcoast"' >> "$NEST/lostcoast/liblist.gam"
fi
# HL1 357: viewmodel.pk3 fails DVD fopen on Flipper (only extras.pk3 mounts).
# Disc builder also swaps nest extras for valve extras — patch every extras we
# can find so CapFaces DumpFrames keep the gun.
VM_MDL=""
for cand in \
	"$LCGC_ENGINE/Half-Life/valve/models/v_357.mdl" \
	/home/tim/snap/steam/common/.local/share/Steam/steamapps/common/Half-Life/valve/models/v_357.mdl
do
	if [[ -f "$cand" ]]; then
		VM_MDL="$cand"
		break
	fi
done
inject_357() {
	local extras="$1"
	[[ -n "$VM_MDL" && -f "$extras" ]] || return 0
	python3 - "$extras" "$VM_MDL" <<'PY'
import sys, zipfile
from pathlib import Path
extras, mdl = Path(sys.argv[1]), Path(sys.argv[2])
bat = mdl.with_name("w_battery.mdl")  # item_battery pickup model, same valve dir
with zipfile.ZipFile(extras, "a", compression=zipfile.ZIP_STORED) as z:
	names = set(z.namelist())
	for arc in ("models/v_357.mdl", "gc_studio/v_357.mdl"):
		if arc not in names:
			z.write(mdl, arc)
			print(f"  + {extras.name} {arc}")
	if bat.is_file():
		for arc in ("models/w_battery.mdl", "gc_studio/w_battery.mdl"):
			if arc not in names:
				z.write(bat, arc)
				print(f"  + {extras.name} {arc}")
PY
}
inject_357 "$NEST/lostcoast/extras.pk3"
# Optional external extras must be selected explicitly; packaging Lost Coast
# must not alter a shared engine's game assets.
if [[ -n "${LCGC_EXTRA_PK3:-}" ]]; then
	inject_357 "$LCGC_EXTRA_PK3"
fi
if [[ -n "$VM_MDL" && ! -f "$NEST/lostcoast/viewmodel.pk3" ]]; then
	vm_tmp="$(mktemp -d)"
	mkdir -p "$vm_tmp/gc_studio" "$vm_tmp/models"
	cp -f "$VM_MDL" "$vm_tmp/gc_studio/v_357.mdl"
	cp -f "$VM_MDL" "$vm_tmp/models/v_357.mdl"
	( cd "$vm_tmp" && zip -0 -r "$NEST/lostcoast/viewmodel.pk3" gc_studio models )
	rm -rf "$vm_tmp"
	echo "  + nest viewmodel.pk3 (sidecar; extras is the Flipper path)"
fi
rm -rf "$NEST/lostcoast/models"
# Characters as studio models (bake_lostcoast_studio.py), loose on the disc
# like media/: models/lc/*.mdl, spawned as cycler entities by the stub BSP.
if [[ -d "$LCGC_CACHE/bake/studio/models/lc" ]]; then
	mkdir -p "$NEST/lostcoast/models/lc"
	cp -f "$LCGC_CACHE/bake/studio/models/lc/"*.mdl "$NEST/lostcoast/models/lc/"
	# Flipper reads studio files from the gc_studio/<name>.mdl mirror into
	# the studio arena (model.c Mod_GCLoadStudioFile), as DoD's do.
	mkdir -p "$NEST/lostcoast/gc_studio"
	cp -f "$LCGC_CACHE/bake/studio/models/lc/"*.mdl "$NEST/lostcoast/gc_studio/"
	# Flipper-skinned characters: display lists + lighting (r_gx_actor.c).
	rm -f "$NEST/lostcoast/gc_studio/"*.gca
	cp -f "$LCGC_CACHE/bake/studio/models/lc/"*.gca "$NEST/lostcoast/gc_studio/" 2>/dev/null || true
	# Face shapes for lip sync (r_gx_face.c), beside the actor mesh.
	rm -f "$NEST/lostcoast/gc_studio/"*.gcf
	cp -f "$LCGC_CACHE/bake/studio/models/lc/"*.gcf "$NEST/lostcoast/gc_studio/" 2>/dev/null || true
	# What the characters do (bake_lostcoast_actors.py): scene scripts, the
	# AI node graph and their voice lines.
	for d in scripts sound sprites; do
		[[ -d "$LCGC_CACHE/bake/studio/$d" ]] && cp -a "$LCGC_CACHE/bake/studio/$d" "$NEST/lostcoast/"
	done
	echo "  + studio NPC models: $(ls "$NEST/lostcoast/models/lc" | tr '\n' ' ')"
fi
# Suit battery pickup model (item_battery in the stub BSP), loose like the NPCs.
BAT_MDL="$(dirname "${VM_MDL:-/nonexistent}")/w_battery.mdl"
if [[ -n "$VM_MDL" && -f "$BAT_MDL" ]]; then
	mkdir -p "$NEST/lostcoast/models" "$NEST/lostcoast/gc_studio"
	cp -f "$BAT_MDL" "$NEST/lostcoast/models/w_battery.mdl"
	cp -f "$BAT_MDL" "$NEST/lostcoast/gc_studio/w_battery.mdl"
	echo "  + w_battery.mdl (item_battery)"
fi
# Ensure title bake lands in the nest even if stage was reused without it.
TITLE_MENU="${LCGC_CACHE}/title/gc_menu"
if [[ ! -f "$TITLE_MENU/background.tga" ]]; then
	bash "$SCRIPT_DIR/bake-lostcoast-title.sh" "$TITLE_MENU"
fi
mkdir -p "$NEST/lostcoast/resource/gc_menu"
cp -a "$TITLE_MENU/." "$NEST/lostcoast/resource/gc_menu/"

echo "==> packaging $LCGC_ISO"
# Retail packaging re-bakes CapFaces/WT from the GoldSrc stub BSP (→ 0 faces).
# We still use it for hybrid DOL+ISO9660 layout, then reinject Source→GX packs.

python3 "$LCGC_ENGINE/scripts/build-gamecube-disc.py" \
	--dol "$LCGC_DOL" \
	--data "$NEST/lostcoast" \
	--gamedir lostcoast \
	--no-auto-extra-gamedirs \
	--output "$LCGC_ISO"

# Verify single-session ISO kept host-prebaked packs (disc builder preserves them).
export LCGC_MENU="${LCGC_MENU:-0}"
export MENU
python3 - <<'PY'
from pathlib import Path
import filecmp
import os
import re
import subprocess
import tempfile

iso = Path(os.environ["LCGC_ISO"])
# The GameCube header stores the boot DOL offset at 0x420 (big endian).
dol = Path(os.environ["LCGC_DOL"])
with iso.open("rb") as disc, dol.open("rb") as expected:
    disc.seek(0x420)
    offset = int.from_bytes(disc.read(4), "big")
    if offset < 0x2440 or offset + dol.stat().st_size > iso.stat().st_size:
        raise SystemExit(f"invalid boot DOL offset: {offset:#x}")
    disc.seek(offset)
    while chunk := expected.read(64 * 1024):
        if disc.read(len(chunk)) != chunk:
            raise SystemExit("embedded boot DOL differs from build input")
print(f"verified embedded boot DOL: {dol.stat().st_size} bytes at {offset:#x}")

menu = os.environ.get("LCGC_MENU", "0") == "1" or os.environ.get("MENU", "0") == "1"
vtd = Path(tempfile.mkdtemp(prefix="lcgc-iso-verify-"))
try:
    checks = {
        "lostcoast/gamecube.cfg": 20,
        "lostcoast/liblist.gam": 20,
        "lostcoast/maps/d2_lostcoast.bsp": 124,
        "lostcoast/media/cf_d2_lostcoast.gcp": 40_000,
        "lostcoast/media/wt_d2_lostcoast.gct": 100_000,
        "lostcoast/media/vis_d2_lostcoast.gcv": 10_000,
        "lostcoast/media/eye_d2_lostcoast.gce": 16,
        "lostcoast/media/vst_d2_lostcoast_path.bin": 200,
        "lostcoast/media/cf_d2_lostcoast.cls": 100,
        "lostcoast/media/cf_d2_lostcoast_cls.pak": 1000,
        "lostcoast/resource/gc_menu/background.tga": 8_000,
        "lostcoast/resource/gc_menu/SOURCE.txt": 20,
    }
    for side in ("rt", "bk", "lf", "ft", "up", "dn"):
        checks[f"lostcoast/media/sky_sky_lostcoast_hdr{side}.cmp"] = 8192
    for rel, min_sz in checks.items():
        dest = vtd / Path(rel).name
        subprocess.check_call(
            ["xorriso", "-indev", str(iso), "-osirrox", "on", "-extract", f"/xash3d/{rel}", str(dest)],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        sz = dest.stat().st_size
        print(f"verify /xash3d/{rel}: {sz} bytes")
        if sz < min_sz:
            raise SystemExit(f"ISO pack too small: /xash3d/{rel} ({sz} < {min_sz})")
    baked_map = Path(os.environ["LCGC_CACHE"]) / "bake/maps/d2_lostcoast.bsp"
    if not filecmp.cmp(vtd / baked_map.name, baked_map, shallow=False):
        raise SystemExit("packaged d2_lostcoast.bsp differs from the baked map")
    print("verified packaged d2_lostcoast.bsp matches the baked map")
    cfg = (vtd / "gamecube.cfg").read_text()
    print(cfg)
    lib = (vtd / "liblist.gam").read_text()
    startmaps = re.findall(r'^\s*startmap[ \t]+([^\r\n]+)', lib, re.MULTILINE | re.IGNORECASE)
    if len(startmaps) != 1 or not re.fullmatch(
        r'(?:"d2_lostcoast"|d2_lostcoast)[ \t]*(?://.*)?', startmaps[0]
    ):
        raise SystemExit("liblist.gam must declare exactly one startmap targeting d2_lostcoast")
    cfg_lines = [ln.strip() for ln in cfg.splitlines() if ln.strip() and not ln.strip().startswith("#")]
    if menu:
        # "map d2_lostcoast" must not appear as a token line; startmap contains "map ".
        if any(ln == "map d2_lostcoast" or ln.startswith("map d2_lostcoast ") for ln in cfg_lines):
            raise SystemExit("menu ISO gamecube.cfg still has smoke/VST map boot")
        if any(tok in cfg for tok in ("gccapfacessmoke", "gcvst")):
            raise SystemExit("menu ISO gamecube.cfg still has smoke/VST map boot")
        if "startmap d2_lostcoast" not in cfg:
            raise SystemExit("menu ISO gamecube.cfg missing startmap d2_lostcoast")
        if "menuauto" not in cfg:
            raise SystemExit("menu ISO gamecube.cfg missing menuauto")
        if "gcworldrender" not in cfg:
            raise SystemExit("menu ISO gamecube.cfg missing gcworldrender")
    else:
        if "gccapfacessmoke" not in cfg:
            raise SystemExit("gamecube.cfg missing gccapfacessmoke")
    for name, magic in (("cf_d2_lostcoast.gcp", b"GCcf"), ("wt_d2_lostcoast.gct", b"GCWT")):
        with (vtd / name).open("rb") as pack:
            if pack.read(len(magic)) != magic:
                raise SystemExit(f"bad pack magic: {name}")
    src = (vtd / "SOURCE.txt").read_text()
    if "Lost Coast" not in src:
        raise SystemExit("gc_menu SOURCE.txt is not Lost Coast retail title bake")
    print(src.strip())
    for side in ("rt", "bk", "lf", "ft", "up", "dn"):
        sky = vtd / f"sky_sky_lostcoast_hdr{side}.cmp"
        if sky.stat().st_size != 8192:
            raise SystemExit(f"sky side {side} size {sky.stat().st_size} != 8192")
    print("skybox: 6 x 128 CMPR (sky_sky_lostcoast_hdr*)")
finally:
    for p in vtd.iterdir():
        p.unlink(missing_ok=True)
    vtd.rmdir()
PY

echo "ISO → $LCGC_ISO ($(du -h "$LCGC_ISO" | awk '{print $1}'))"
