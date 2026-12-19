"""Policy interface shared by playtest policies (docs/contracts/poc.md, ADR-0007).

Policies see only player-visible observations and return a validated Action plus an audit record.
"""

from __future__ import annotations

from typing import Protocol, runtime_checkable

from harness.protocol import Decision, Observation

# Fixed action chunk in ticks: 10 decisions per simulated second (ADR-0007).
DEFAULT_HOLD_TICKS = 6


@runtime_checkable
class Policy(Protocol):
    """One authoritative decision source for a game instance."""

    name: str

    def reset(self, seed: int) -> None: ...

    def decide(self, obs: Observation) -> Decision: ...
