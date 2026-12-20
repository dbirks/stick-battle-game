"""Shared harness types for protocol v1 (docs/contracts/poc.md). Orchestrator-owned.

Parse at the boundary: everything that crosses the socket becomes one of these types or raises
ProtocolError. Policies and runners only ever see these types.
"""

from __future__ import annotations

from dataclasses import dataclass, field
from enum import Enum
from typing import Any, Literal

PROTOCOL_VERSION = 1
MAX_STEP_TICKS = 600

# Public game constants a player could learn by playing (contract "Game rules"). Policies may use these;
# they must not use privileged state.
WIDTH = 10000
HEIGHT = 10000
PLAYER_SPEED = 120
FALL_SPEED = 100
CATCH_RADIUS = 600
COLLECTIBLES_PER_RUN = 10


class ProtocolError(Exception):
    """The peer sent something that does not match protocol v1, or answered ok:false."""

    def __init__(self, kind: str, message: str) -> None:
        super().__init__(f"{kind}: {message}")
        self.kind = kind
        self.message = message


@dataclass(frozen=True)
class Collectible:
    x: float  # normalized 0..1
    y: float  # normalized 0..1, 0 = player row


@dataclass(frozen=True)
class Observation:
    """Player-visible observation. Never contains privileged state."""

    tick: int
    viewport: tuple[int, int]
    player_x: float
    collectible: Collectible | None
    score: int
    misses: int
    remaining: int
    over: bool

    @staticmethod
    def parse(raw: Any) -> Observation:
        if not isinstance(raw, dict):
            raise ProtocolError("bad_response", "observation is not an object")
        try:
            c = raw["collectible"]
            vw, vh = raw["viewport"]
            return Observation(
                tick=_int(raw["tick"]),
                viewport=(_int(vw), _int(vh)),
                player_x=_unit(raw["player_x"]),
                collectible=None if c is None else Collectible(x=_unit(c["x"]), y=_unit(c["y"])),
                score=_int(raw["score"]),
                misses=_int(raw["misses"]),
                remaining=_int(raw["remaining"]),
                over=_bool(raw["over"]),
            )
        except (KeyError, TypeError, ValueError) as e:
            raise ProtocolError("bad_response", f"malformed observation: {e!r}") from e


@dataclass(frozen=True)
class MoveAction:
    target_x: float  # normalized, validated to [0, 1]
    kind: Literal["move"] = "move"

    def __post_init__(self) -> None:
        if not (isinstance(self.target_x, (int, float)) and 0.0 <= float(self.target_x) <= 1.0):
            raise ValueError(f"target_x out of range: {self.target_x!r}")

    def to_wire(self) -> dict[str, Any]:
        return {"kind": "move", "target_x": round(float(self.target_x), 4)}


@dataclass(frozen=True)
class ReleaseAction:
    kind: Literal["release"] = "release"

    def to_wire(self) -> dict[str, Any]:
        return {"kind": "release"}


Action = MoveAction | ReleaseAction


class Outcome(str, Enum):
    """Result taxonomy (docs/testing-and-agent-workflow.md). Never collapse these into 'bug'."""

    COMPLETED = "completed"
    ASSERTION_FAILED = "assertion_failed"
    POLICY_FAILED = "policy_failed"
    MODEL_UNAVAILABLE = "model_unavailable"
    TIMEOUT = "timeout"
    UNSUPPORTED = "unsupported"
    INFRASTRUCTURE_ERROR = "infrastructure_error"
    CRASH = "crash"


@dataclass(frozen=True)
class StepResult:
    observation: Observation
    events: list[dict[str, Any]]
    state_hash: str


@dataclass(frozen=True)
class Capabilities:
    state: bool
    exact_step: bool
    reset: bool
    touch: bool
    pixels: bool


@dataclass
class Decision:
    """What a policy returns: the action plus an audit record for the trace."""

    action: Action
    hold_ticks: int
    info: dict[str, Any] = field(default_factory=dict)


def _int(v: Any) -> int:
    if isinstance(v, bool) or not isinstance(v, int):
        raise ValueError(f"expected int, got {v!r}")
    return v


def _bool(v: Any) -> bool:
    if not isinstance(v, bool):
        raise ValueError(f"expected bool, got {v!r}")
    return v


def _unit(v: Any) -> float:
    if isinstance(v, bool) or not isinstance(v, (int, float)) or not 0.0 <= float(v) <= 1.0:
        raise ValueError(f"expected number in [0,1], got {v!r}")
    return float(v)

POC_SCENE = "res://scenes/poc.tscn"
BATTLE_SCENE = "res://scenes/battle.tscn"
