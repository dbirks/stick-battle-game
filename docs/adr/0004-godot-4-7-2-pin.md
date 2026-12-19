# ADR-0004: Pin Godot 4.7.2-stable with web nothreads templates

- Status: Accepted (2026-12-19)
- Date: 2026-12-19
- Owner / reviewers: orchestrator; owner
- Related: ADR-0002, `tools/install-godot.sh`, `docs/contracts/poc.md`
- Implementation verification: Verified, see [M0 test report](../evidence/m0-test-report.md)

## Context and problem

AGENTS.md requires a pinned Godot 4 stable with matching export templates. Godot was not installed. Candidates on 2026-12-19: 4.8-stable (released 2026-12-10) and 4.7.2-stable (2026-08-18, second patch of 4.7).

## Options considered

- 4.8-stable: newest features, but a .0 release nine days old with no patch yet. MCP candidates in docs/research.md may lag it.
- 4.7.2-stable: four months of patching, likely what third-party bridges target. Misses 4.8 features we have no identified need for.
- System package (pacman): version moves under us, and the templates are not packaged to match.

## Decision and rationale

Pin 4.7.2-stable, official Linux x86_64 build, installed into the git-ignored `.tools/godot/4.7.2/` by `tools/install-godot.sh`. The script verifies SHA-512 sums against the release's `SHA512-SUMS.txt` and extracts only `web_nothreads_debug.zip` and `web_nothreads_release.zip` (single-threaded web export, ADR-0002) into `~/.local/share/godot/export_templates/4.7.2.stable/`. Revisit for 4.8.x once a patch release ships and a need appears.

## Consequences and risks

- The full template archive (1.28 GB) is cached at `~/.cache/stick-battle-game/godot-dl` so reruns are offline. It can be deleted to reclaim disk.
- No `unzip` on this host, so extraction uses Python's `zipfile`.
- Determinism claims hold only for this build (ADR-0002).

## Verification and acceptance criteria

- [x] `godot --version` prints `4.7.2.stable.official.ed1daf0bf`; checksums verified; rerun is a no-op (0.4 s).
- [x] `make test-gd` runs headless and exits 0; a deliberately failing test exits 1.
- [x] Web export with these templates boots in mobile Chromium: `make test-web`, console "Godot Engine v4.7.2.stable.official.ed1daf0bf ... Emscripten 4.0.20, single-threaded". Required enabling `import_etc2_astc` for the mobile preset.
