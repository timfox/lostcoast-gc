# PORT_LOOP - Half-Life 2: Lost Coast (started Dec 10 2026, indefinite)
Tim's goal: keep improving the Half-Life 2: Lost Coast GameCube port in small, verified steps. Priority order: crashes and hangs, memory and performance, rendering/visual correctness, menus, input, audio, then code cleanup. Tim is happy with steady quality over many rounds.

## MUST-DO every round (added Dec 10 2026 12:20 AM, overrides anything weaker below)
- Every round MUST build the DOL/ISO with the repo build scripts AND run it once in Dolphin (or via the repo's probe/playtest script). Until Dec 11 08:00 AM PT, use low-cost rendering (software/low-res settings the scripts allow) because the GPU is busy.
- Every round MUST save at least one before/after screenshot, or one short clip, into `.port-work/captures/<YYYY-MM-DD>/<short-name>/`, full resolution, with a `NOTES.txt` (what it shows, commit hash).
- If the build is broken, fixing the build IS the round's task. Say so in LOG.md.
- A round that only touches host-side code or tools without a DOL/ISO build and a Dolphin run does NOT count as done. Do not end the round that way: add a build and run, or pick a task that can be built and run. Record in LOG.md: build result, Dolphin/probe run result, capture path.

## Where you work
- Your worktree is `/home/tim/gc-port/lostcoast/wt` on branch `lc-grok-loop`. Work ONLY there. Do not edit Tim's other checkouts (`/home/tim/Desktop/lostcoast-gc` and the shared engine at `/run/media/tim/Expansion1/xash3d-gc` are other people's live trees; read them if you need to, do not change them).
- Other agents are working on the other three ports at the same time, each in its own worktree. Keep to yours.
- Run state lives in `/home/tim/gc-port/lostcoast/wt/.port-work/` (a symlink, kept out of git): `SCORECARD.md`, `LOG.md`, `captures/<YYYY-MM-DD>/`, and `STOP_LOOP` (if that file exists the loop ends after your round; never create or delete it yourself).
- Project notes and build/test commands: this worktree is the game repo (lostcoast-gc). Read `CLAUDE.md`, `README.md`, `docs/LOST_COAST_STATUS.md`, `playtests/PROGRESS.md`, `scripts/link-deps.sh`, `scripts/build-lostcoastgc.sh`, `scripts/bake-lostcoast.sh`. It needs an engine checkout: create your own engine worktree (e.g. `git -C /run/media/tim/Expansion1/xash3d-gc worktree add -b lc-grok-engine ~/gc-port/lostcoast/engine-wt lostcoast/cliff-shouts`, or a newer lostcoast/* branch if one is clearly newer) and point the scripts at it with the repo env overrides (see link-deps.sh) instead of the dead `engine` symlink. Retail Lost Coast/Source data is BYOD; locate it via the README.

## Each round (one CLI session = one round, at most 4 hours)
1. Read this file, `.port-work/SCORECARD.md`, the last 20 lines of `.port-work/LOG.md`, and the repo's README/CLAUDE.md/AGENTS.md/docs status files above. First round: create the scorecard (per area: state 1-10, what is wrong, next step).
2. Fetch (`git fetch --no-recurse-submodules origin`) and merge latest `origin/main` into your branch if it is clean to do so.
3. Pick 1-3 concrete, small, verifiable improvements. Prefer ones you can prove with a build plus a Dolphin run (headless or screenshot-driven) over speculative ones. Alternate between player-visible fixes and robustness/cleanup.
4. Verify every change: build the DOL/ISO with the repo scripts, run the repo's probe/playtest scripts (Dolphin is a Flatpak; use the repo's own `play-dolphin`/`playtest`/`probe-*` scripts), and compare memory/frame time where relevant. Never commit unverified work. If a build or run cannot work in this environment (missing game data, missing mount), write down exactly why in LOG.md, and pick a smaller task that can be verified (unit tests, script checks, tool-side checks).
5. Commit small and often, with a clear plain-English commit message that says what the player or developer sees change (Tim bases social video captions on commit messages). Push your branch to origin under its own name (`git push origin lc-grok-loop`); NEVER push to main/master directly, never force-push, never rewrite history.
6. Capture evidence for future videos: before/after screenshots or short clips for every visible change into `.port-work/captures/<YYYY-MM-DD>/<short-name>/` (full resolution, no compression, with a one-line `NOTES.txt` of what it shows and the commit hash). Never publish or schedule anything; Tim approves all posts.
7. End of round: append one line per change to `.port-work/LOG.md` (date, commit, what, evidence path) and update `.port-work/SCORECARD.md`. Also add a short dated entry to `/home/tim/GopexLLC/HANDOFF.md` signed with your CLI name when you merge or push something notable.

## Rules
- Never mention AI, assistants, models, agents, or tools like Claude/Codex/Grok in commits, READMEs, docs, release notes, code comments or anything else public-facing. Write as the project's developer.
- No sudo. If something needs sudo, write the exact command into `.port-work/NEEDS_TIM.md` and continue with other work.
- No retail game data, ISOs or copyrighted assets are ever committed (BYOD). Keep game data out of git.
- No unapproved deletes of Tim's files; only delete build output/logs YOU created. Disk is nearly full (root and /mnt/datasets are >95%): keep builds lean, remove your own probe logs and dumps each round, never leave multi-GB output behind. Do not run builds if free space on / is under 10 GB.
- Do not touch the Zeroline project or its services; do not stop or restart any systemd unit that is not yours.
- Environment: devkitPro is at `/opt/devkitpro` (`export DEVKITPRO=/opt/devkitpro DEVKITPPC=/opt/devkitpro/devkitPPC`). The drive `/run/media/tim/Expansion` is NOT mounted; the live shared engine is `/run/media/tim/Expansion1/xash3d-gc`. Many `engine` symlinks and old worktrees still point at the unmounted path; use your own engine worktree (see below) and the repo's env overrides instead.
- Keep GPU use to a minimum (the GPU is busy with other jobs until Dec 11 08:00 PT); Dolphin runs should use software/low-cost rendering where the scripts allow.
- Lost Coast focus: the playable d2_lostcoast slice: water, lighting, cliffs, NPC/Combine behaviour, memory and frame pacing on GameCube. Lost Coast engine commits go on your engine branch and are pushed to origin under that branch name.

## NON-INTERACTIVE ROUND RULES (Tim, Dec 11 2026, overrides AGENTS.md handoff rules for loop rounds)
- Nobody is watching this run, so there's nobody to answer questions. NEVER end a round by asking permission. Decide and act.
- You are authorized to claim, log and close the round in `.port-work/LOG.md` inside this worktree INSTEAD of ~/GopexLLC/HANDOFF.md or any file outside the worktree. Don't touch files outside the worktree.
- Every round must make one concrete, testable change: edit code, build, run it in Dolphin or the headless test, and capture evidence. A round that only reads or plans is a failed round. If blocked, pick the next item on the list.
- Commit signing times out: if `git commit` hangs or fails on signing, stage the work, note it in LOG.md and keep going (Tim will fix signing). Never force-push.
- Keep capture files small. The disk is nearly full.
- Never turn on Dolphin DumpTextures (or other dump options) in GFX.ini. Tim wants it off.
