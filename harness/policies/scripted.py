"""Scripted 'competent player' baseline: track the visible coin, release otherwise."""

from __future__ import annotations

from harness.policies.base import DEFAULT_HOLD_TICKS
from harness.protocol import Decision, MoveAction, Observation, ReleaseAction


class ScriptedPolicy:
    """Moves under the collectible when one is visible, releases the gate otherwise."""

    name = "scripted"

    def reset(self, seed: int) -> None:  # deterministic policy; seed unused
        pass

    def decide(self, obs: Observation) -> Decision:
        if obs.collectible is not None:
            action = MoveAction(target_x=obs.collectible.x)
        else:
            action = ReleaseAction()
        return Decision(action=action, hold_ticks=DEFAULT_HOLD_TICKS, info={"policy": self.name})
