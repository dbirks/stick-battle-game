# Vendored: pstack (POTETO stack) v0.15.51

Everything in `.agents/` except this file is an unmodified copy of the generated Claude Code tree of
[pstack](https://github.com/cursor/plugins/tree/main/pstack) by Lauren Tan (MIT, see `LICENSE`).

- Source: https://github.com/cursor/plugins, path `harness/pstack/claude-code/`
- Commit: `37a77f767cd0a409a746e00bff005f6a9166d218` (2026-12-18)
- Installed: 2026-12-19
- Discovery: `.agents/skills` (Agent Skills / pi) and `.claude/skills` -> `../.agents/skills`, `.claude/agents` -> `../.agents/agents` (Claude Code).
- Cursor-only steps (bugbot, automations) are mapped or skipped per `docs/harness/claude-code.md`.

Do not edit vendored files by hand. To update, re-copy the tree from a newer commit and update this file.
Project-specific adaptations belong outside `.agents/skills/` (see docs/adr/0003-pstack-vendoring-and-swarm.md).
See ADR-0003 for why this repo vendors the tree instead of using `/plugin install`.
