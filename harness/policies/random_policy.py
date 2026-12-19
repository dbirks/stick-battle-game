"""Random baseline policy: moves to a uniform-random lane position most of the time."""

from __future__ import annotations

import random

from harness.policies.base import DEFAULT_HOLD_TICKS
from harness.protocol import Decision, MoveAction, Observation, ReleaseAction


class RandomPolicy:
    """80% move to a uniform random target in [0, 1], 20% release. Deterministic given the seed."""

    name = "random"

    def __init__(self, seed: int) -> None:
        self._seed = seed
        self._rng = random.Random(seed)

    def reset(self, seed: int) -> None:
        self._seed = seed
        self._rng = random.Random(seed)

    def decide(self, obs: Observation) -> Decision:
        if self._rng.random() < 0.8:
            action = MoveAction(target_x=self._rng.random())
        else:
            action = ReleaseAction()
        return Decision(action=action, hold_ticks=DEFAULT_HOLD_TICKS, info={"policy": self.name})
