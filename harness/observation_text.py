"""Player-visible state as text with precomputed option consequences (ADR-0007).

The decision model must never do arithmetic: every option states its own consequence, computed
here from player-visible values and public constants only.
"""

from __future__ import annotations

import math
from dataclasses import dataclass

from harness.protocol import (
    CATCH_RADIUS,
    FALL_SPEED,
    HEIGHT,
    PLAYER_SPEED,
    WIDTH,
    Observation,
)

# Named move lanes; "stay" is always offered, "track" only when a collectible is visible.
LANES = {"far_left": 0.1, "left": 0.3, "center": 0.5, "right": 0.7, "far_right": 0.9}


@dataclass(frozen=True)
class OptionInfo:
    """One offered option with its precomputed reachability."""

    option_id: str
    target_x: float | None  # None for "stay"
    ticks_to_reach: int
    ticks_until_landing: int | None  # None when no collectible is visible
    would_catch: bool | None  # None when no collectible is visible


def _ticks_to_reach(target_x: float, player_x: float) -> int:
    return math.ceil(abs(target_x - player_x) * WIDTH / PLAYER_SPEED)


def _would_catch(
    target_x: float, obs: Observation, landing: int | None, reach: int
) -> bool | None:
    if obs.collectible is None or landing is None:
        return None
    in_range = abs(target_x - obs.collectible.x) * WIDTH <= CATCH_RADIUS
    return bool(in_range and reach <= landing)


def options(obs: Observation) -> dict[str, OptionInfo]:
    """All offered options for this observation, with consequences precomputed."""
    landing: int | None = None
    if obs.collectible is not None:
        landing = math.ceil(obs.collectible.y * HEIGHT / FALL_SPEED)
    opts: dict[str, OptionInfo] = {}
    for oid, tx in LANES.items():
        reach = _ticks_to_reach(tx, obs.player_x)
        opts[oid] = OptionInfo(oid, tx, reach, landing, _would_catch(tx, obs, landing, reach))
    opts["stay"] = OptionInfo(
        "stay", None, 0, landing, _would_catch(obs.player_x, obs, landing, 0)
    )
    if obs.collectible is not None:
        tx = obs.collectible.x
        reach = _ticks_to_reach(tx, obs.player_x)
        opts["track"] = OptionInfo(
            "track", tx, reach, landing, _would_catch(tx, obs, landing, reach)
        )
    return opts


def render_state(obs: Observation, opts: dict[str, OptionInfo]) -> str:
    """Short plain-English state for the model. Always under 400 characters."""
    pos = f"Player at x={obs.player_x:.2f} (0 left, 1 right)."
    if obs.collectible is None:
        coin = "No coin falling."
    else:
        assert opts["stay"].ticks_until_landing is not None
        coin = f"Coin falling at x={obs.collectible.x:.2f}, lands in {opts['stay'].ticks_until_landing} ticks."
    tally = f"Score {obs.score}, missed {obs.misses}, {obs.remaining} coins left."
    summary = " ".join(
        f"{oid}={'catch' if o.would_catch else 'miss' if o.would_catch is False else 'n/a'}"
        for oid, o in opts.items()
    )
    return f"Catch game. {pos} {coin} {tally} Options: {summary}"


def option_criteria(opts: dict[str, OptionInfo]) -> dict[str, str]:
    """One plain-English consequence line per option id, keyed by option id."""
    out: dict[str, str] = {}
    for oid, o in opts.items():
        if o.ticks_until_landing is None:
            if o.option_id == "stay":
                out[oid] = "Stay put: no coin falling; releasing is safe but scores nothing."
            else:
                out[oid] = f"Move to x={o.target_x:.2f}: arrive in {o.ticks_to_reach} ticks; no coin falling."
            continue
        landing = o.ticks_until_landing
        if o.would_catch:
            verdict = "would catch it"
        elif o.ticks_to_reach > landing:
            verdict = "would miss it (arrives after the coin lands)"
        else:
            verdict = "would miss it (outside catch range)"
        if oid == "stay":
            out[oid] = f"Stay put where you are: coin lands in {landing} ticks, {verdict}."
        elif oid == "track":
            out[oid] = (
                f"Track the coin at x={o.target_x:.2f}: arrive in {o.ticks_to_reach} ticks, "
                f"coin lands in {landing} ticks, {verdict}."
            )
        else:
            out[oid] = (
                f"Move to x={o.target_x:.2f}: arrive in {o.ticks_to_reach} ticks, "
                f"coin lands in {landing} ticks, {verdict}."
            )
    return out
