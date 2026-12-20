# Game design: Stick Battle Game

## Intent

Original arcade survival shooter with quick mathematical decisions. Inspiration is the general crowd/gate shooter genre; the game must actually deliver the play shown in its own advertising, and must not reproduce another game's assets, levels, characters, distinctive interface or name. Working title previously suggested: Crowd Shift (not final; repo name governs).

### Confirmed creative decisions

- Portrait, mobile browser, colorful original stick figures; readable team colors and shape cues. Presentation is 3D: superseded "2D stick figures" (owner, 2026-12-20), see [ADR-0009](adr/0009-3d-presentation.md).
- One finger only for gameplay: slide left/right near bottom of the screen; the squad shoots automatically. No independent aim stick or formation commands in the first version.
- Enemies march toward the player from above; allies grow or shrink and incoming enemies are subject to the same rules.
- Positive/negative arithmetic gates can amplify or diminish either army. **Do not implement shooting gates to flip them:** rejected as too easy. The challenge comes from routing and timing.
- When forces meet, individuals visibly engage in melee and both sides lose troops based on individual health, offensive strength and attack behavior.
- Challenging roguelite progression, not an effortless power fantasy. Weapon types and power stacking are acceptable, but choices and survival should stay meaningful.
- No runtime language model, model-generated encounters or API requirement. Procedural content and difficulty should be deterministic.

## Proposed first gameplay rules (tune after testing)

1. Start a run with a small squad (e.g., 5 soldiers, provisional).
2. Drag the squad laterally; the target is clamped to arena bounds. A speed limit means reaching a gate requires anticipation; holding position is allowed. Shooting begins automatically.
3. Enemies spawn in telegraphed formations and advance. Bullets resolve hits, then eligible engaged individuals fight in real time, with clear death/impact feedback.
4. Shared gate strips travel through the arena more slowly than some incoming enemy groups, making it possible for both sides to encounter them. Player squad and enemy groups have independent position and crossing history. A group applies a particular gate once per crossing opportunity, not once per frame; avoid repeated-trigger exploits. Gate effects are scoped to an eligible group. An enemy's altered size is visible before it fights.
5. Gate math: +N adds N, -N subtracts N, xN multiplies, /N divides (floor suggested; no negative counts; define behavior at zero). Multipliers have a tunable cap or bounded encounter budget to prevent runaway numbers. All arithmetic uses explicit integer rules. Avoid misleading displayed numbers.
6. Narrow timing windows and positions create real choices (e.g., +12 is better than x2 for a 5-soldier squad; x2 is better for 20). Bad outcomes should be telegraphed, not unavoidable due to unfair generation. A zero army ends the run; loss should be understandable.
7. Waves continue as long as the army survives. Between waves, present a small number of deterministic seeded weapon/upgrade choices; carry surviving troops and losses forward. Early target: a few minutes per run, tune later.
8. No mandatory base building, ads, timers, online services, account, or permanent power unlocks in the initial prototype. Start/retry swiftly.

## Candidate original twists (experiments, not all MVP requirements)

- Bait enemy squads by their telegraphed partial pursuit of player x; exploit negative gates without crossing them yourself.
- Limited-use or timed gates create a race for opportunity. Indicate remaining uses clearly; test fairness.
- Large groups occupy more width and potentially maneuver less nimbly; elite smaller squads may be competitive. Avoid opaque penalties and make changes readable.
- Quality-versus-quantity weapon or perk tradeoffs: slower armored fighters, close-range specialists, rapid but weaker fire, recruits of lower strength, support medics. Start with two weapons and only a few perks.
- Mid-run reinforcement choices that trade immediate survival against later strength; retain attrition so victory with heavy losses matters.
- Optional late experiments: split a group, temporary ceasefire gate, convert quantity into elite units, negative effects that can be routed around. Don't add extra controls or gates that break clear one-finger play without review.

## Game feel and readability

Distinct silhouettes, high-contrast readable labels, counts for both armies, short hit flashes, sound/haptics (if supported and enabled), responsive movement, visible individual melee impacts and satisfying but clear particles. Avoid excessive camera shake and clutter. Use original visuals. Balance large crowd rendering against the phone budget; cap visual effects, not the displayed truth. Layout fits portrait phone screens and accommodates browser safe areas. Include clear Start, pause/retry, result, and upgrade selection. No filler UI.

## Open design decisions and experiments

- Exact gate geometry, lifetime, group membership and whether enemy pursuit or limited uses is the signature twist. Validate scripted and human scenarios.
- Whether motion directly steers the squad or indirectly steers firing direction; default to direct horizontal squad steering until comparison.
- Exact melee stats, individual spacing, collision resolution, troop caps, difficulty and reinforcements; data-driven, no assumed final values.
- Weapons/upgrades: balance two distinct simple types first. Choose between competing builds using playtesting, not speculation.
- Run length, difficulty curve, seed selection, progression and final art/identity are provisional.
- Device performance targets: aim for smooth 60 fps on representative mobile devices, gracefully support 30 fps; establish measured limits early. Don't confuse fast simulation with rendered performance.

## Early examples of fairness and testable behavior

- 10 allies crossing x2 -> 20, once; 40 enemies crossing /2 -> 20, once.
- 5 allies with +12 -> 17 vs x2 -> 10; for 20 allies the same choices yield 32 vs 40.
- Surviving a melee with 12 troops means 12 carry forward, unless a clearly visible reinforcement effect applies.
- An avoidable gate must be reachable/avoidable under movement constraints when telegraphed. Test both bad and good routes. No hidden forced loss.
