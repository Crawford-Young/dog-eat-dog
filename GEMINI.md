# GEMINI.md — workspace standards for the Gemini pilot arm

Repo rules are in `AGENTS.md` (loaded beside this file through `.gemini/settings.json`). This file carries the workspace rules Claude Code gets by walking up to `~/code/CLAUDE.md` and `~/code/games/CLAUDE.md`; Gemini CLI stops at the git root, so they are copied here. Source of truth: `claude-config/workspace/CLAUDE.md` and `workspace/games/CLAUDE.md` as of 2026-12-01. Harness-specific rules (hooks, skills, subagent routing, model switching) are left out on purpose. Delete this file when the pilot ends.

## Philosophy

1. Least overhead. Minimize, in this order: my interruptions, the tokens injected into the agent, the steps per workflow.
2. Impact per effort. Pick the most valuable change, not the easiest or the most familiar one. It's usually the simple one.
3. Leave it better. Fix what's broken in the code path you touched when the same review covers it; otherwise file an issue.

## Tracking

GitHub issues, via plain `gh`.

- **Issue = spec:** body `## Goal` / `## Done when` (checkboxes) / `## Out of scope`. PRs carry `Closes #N`.
- **Order:** issue (user approves its Done-when) → plan if the shape is open → execute without per-change approval → pause only when done, blocked, or the plan needs revision.
- **Resume state = commit bodies:** `What:` / `Verified:` (cmd → rc) / `Next:` / `Ruled out:`. A cold session resumes from the last `Next:` plus Done-when.
- **Bugs and wrong assumptions** found mid-task → a comment on the issue, or a new `bug` issue.
- Unfixed debt → a `debt` issue naming its files.

## Git

- **Push, PR create, PR merge need explicit user approval.** Commits need none. No hook enforces this on the Gemini side, so it holds by this rule alone.
- Conventional Commits. Rebase only, no merge commits.
- After every push to a PR branch: watch checks until green. Zero check runs ≠ passing — may mean conflicts.

## Security

- Never commit secrets. Secrets never in request URLs — token params go in POST bodies.

## Response shape

- Simplest form that loses nothing — cut preamble, restatement, and narration of what a tool result already shows; never cut a fact, a caveat, or a number the user needs to act.
- The user's action items go last, under their own heading. Nothing for them to do is itself one line, not silence.

> **Hand-load `~/code/docs/games/DIAGNOSTICS.md`** before any work touching movement, physics, or game feel — probe discipline and the tuning loop are wave-shape decisions.
> **Hand-load `~/code/docs/games/EXPORT.md`** before any export, export-preset or web-build work — the export gotchas that pass a green exit code.

## Stack

| Concern | Tool |
|---|---|
| Engine | Godot 4.x |
| Language | GDScript |
| Testing | GUT (Godot Unit Test) — addon-based, runs headlessly |
| VCS | git + Git LFS for binary assets |
| Task runner | Justfile — required in every repo |
| Error monitoring | Sentry — shipped builds only |
| Commits | Conventional Commits — enforced by commitlint |

## Version Control

- `export_presets.cfg` can carry signing secrets — gitignore it, or scrub before sharing.
- `*.import` files are generated per-asset metadata — never hand-edit; they regenerate on reimport.
- `.gitattributes` routes binary assets through LFS: `*.png *.jpg *.wav *.ogg *.glb *.blend filter=lfs diff=lfs merge=lfs -text`.

## Architecture Principles

- **Logic in plain `RefCounted`/`Resource` scripts, not `Node._process`** — node-free scripts unit-test headlessly in GUT; logic in per-frame callbacks needs the whole scene tree.

## Godot Gotchas

- New `class_name` scripts are invisible to headless GUT until the global script-class cache rebuilds — run `godot --headless --editor --quit --path .` after adding one; `--import` does NOT rebuild it.
- Reimport after every `.tscn`/asset edit before any headless run: `godot --headless --path . --import` (wrap as `just import`).
- **On every GUT gate read, check the `Scripts N` count didn't drop AND grep for "could not find script"** — GUT 9.7.1 drops a test file that fails to PARSE and exits 0, so the suite shrinks instead of failing.
- **Size a GUT window that must NOT elapse far beyond await drift (e.g. 100s)** — real frames tick during `await wait_for_signal`, so a tight window can pass by drift alone, and only an absurd one leaves the mechanism under test as the sole cause.
- **Assert DRAW ORDER (`hud.get_index() > host.get_index()`), not just visibility, for any HUD element over an opaque-painting scene** — sibling order is the whole mechanism, and a correct node drawn behind an opaque sibling passes every assertion and the playtest gate.
- **Clamp an invariant structurally when it rests on two independently-tuned numbers** — tunables whose product must stay under a bound drift apart at the next feel retune; write the bound as a clamp (e.g. `clampf(v, top*0.05, top*0.95)` for a speed ratio that must stay bounded).
- **Keep a feel lever's literal in player-facing docs, and re-grep every doc for the old value in the same batch that ships the new one** — prose should name the number, so the literal drifts every time the lever moves.

## Geometry & Docs Invariants

- **Any wave changing floor geometry re-verifies the FULL marker/respawn set live against the FINAL state, including every erosion/degradation loop** — markers land early and holes later, in tasks no single review pairs, and a respawn over a hole is a softlock that passes every gate. Raycast down from each marker in the running physics space at each loop, and report the sample count every run so a drifting probe window can't shrink coverage silently.
- **Live-test doc claims about CONTROLS and INPUT in one probe, never review them by reading** — the line a design ruling touches is the line most likely false, because editing it under the ruling feels like verifying it.

## TDD Scope

Full TDD with 100% coverage applies to **pure logic**: state machines, damage/score calculation, inventory, save/load — anything expressible as a plain script with no node-tree dependency. Scene/node-tree tests are smoke-level (instantiates, `_ready` runs clean). **There is no coverage gate on visual scenes** — state this explicitly in reviews and issues so it's never mistaken for an oversight.

## Playtest Gate (mandatory)

Coverage, GUT and a clean headless run do not catch what a human playing the game catches — missing HUD elements, copy bugs and contrast regressions pass a fully green suite. Every games task ends with driving the running build; a rework wave rides each game at its step, since a ride can delete what later steps built on. Playtest verdicts can be design rulings, not just bug reports — treat them as spec input.

**Known blind spot: the gate cannot see ABSENCE.** A player reads a missing element as unbuilt, not broken — it returns as a feature request rounds later or never. Anything whose failure mode is "isn't there" needs an assertion; the human gate is not the backstop for it.

## Definition of Done

- [ ] GUT — all suites green
- [ ] Headless export builds succeed for each target platform
- [ ] Clean run with no `push_error`/`push_warning` output
- [ ] Manual playtest — the mandatory gate above

