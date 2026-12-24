"""Player-visible text for the battle gate-choice model (ADR-0012).

The model gets arithmetic consequences, not privileged soldier state.  Panel option ids are
stable positions (``left``, ``right``, and ``middle`` for three panels); each criterion also
includes the panel's visible label, so duplicate labels cannot make an answer ambiguous.
Previews use the protocol's ``ARMY_CAP`` and first-crossing gate math without changing the
text format consumed by policies.
"""

from __future__ import annotations

from harness.protocol import ARMY_CAP, BattleObservation, GatePanelObs, StripObs

# Public battle constants, normalized by BattleObservation.parse().
SPAWN_Z = 60000
VIEW_METRES_PER_SPAWN_Z = SPAWN_Z / 1000.0


def panel_options(strip: StripObs) -> dict[str, GatePanelObs]:
    """Return positional choice ids in left-to-right panel order."""
    if len(strip.panels) == 2:
        keys = ("left", "right")
    elif len(strip.panels) == 3:
        keys = ("left", "middle", "right")
    else:
        keys = tuple(f"panel_{index}" for index in range(len(strip.panels)))
    return dict(zip(keys, strip.panels, strict=True))


def gate_criteria(obs: BattleObservation, strip: StripObs) -> dict[str, str]:
    """Describe each offered panel's visible effect on our army."""
    result: dict[str, str] = {}
    for key, panel in panel_options(strip).items():
        # Keep the cap in protocol.py as the single source for the v2 army limit.
        after = panel.apply(obs.ally_count, ARMY_CAP)
        result[key] = f"{panel.label}: our {obs.ally_count} soldiers would become {after}"
    return result


def render_state(obs: BattleObservation, strip: StripObs | None = None) -> str:
    """Render only information available in a BattleObservation.

    ``strip`` is optional for callers that want the nearest uncrossed strip.  Distances are
    shown in metres as well as normalized z so the model does not need to infer game units.
    """
    if strip is None:
        strip = obs.next_strip()
    lines = [
        f"Battle wave {obs.wave}, tick {obs.tick}; our allies {obs.ally_count} "
        f"at x={obs.ally_x:.4f}; kills {obs.kills}; ally losses {obs.ally_losses}."
    ]
    if strip is None:
        lines.append("No approaching gate strip.")
    else:
        panels = gate_criteria(obs, strip)
        lines.append(f"Gate strip {strip.id} at z={strip.z:.4f}; panels:")
        lines.extend(f"  {key}: {criterion}" for key, criterion in panels.items())
    if obs.groups:
        groups = []
        for group in sorted(obs.groups, key=lambda item: (item.z, item.id)):
            distance = group.z * VIEW_METRES_PER_SPAWN_Z
            groups.append(
                f"id {group.id} count {group.count} distance {distance:.2f} m "
                f"(z={group.z:.4f}, x={group.x:.4f}, engaged={str(group.engaged).lower()})"
            )
        lines.append("Enemy groups: " + "; ".join(groups) + ".")
    else:
        lines.append("Enemy groups: none.")
    if getattr(obs, "clashing", False):
        lines.append("Road stopped: clash in progress.")
    fork = getattr(obs, "fork", None)
    if fork is not None:
        if isinstance(fork, dict):
            fork_z = float(fork["z"])
            routes = tuple(fork["routes"])
        else:
            fork_z = float(fork.z)
            routes = tuple(fork.routes)
        lines.append(
            f"Fork at z={fork_z:.4f}; routes: {', '.join(routes)}."
        )
    route = getattr(obs, "route", None)
    wave_route = getattr(obs, "wave_route", None)
    if route is not None:
        lines.append(f"Picked route: {route}.")
    if wave_route is not None:
        lines.append(f"Current wave route: {wave_route}.")
    if getattr(obs, "bounty", False):
        lines.append("Bounty target alive.")
    return "\n".join(lines)


# Descriptive aliases for callers that prefer battle-specific names.
render_battle_state = render_state
gate_options = panel_options
option_criteria = gate_criteria
