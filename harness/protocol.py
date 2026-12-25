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


@dataclass(frozen=True)
class PointerAction:
    """One-finger action anywhere on the screen, in viewport fractions (ADR-0024 modes)."""

    phase: Literal["down", "move", "up"]
    x: float
    y: float
    kind: Literal["pointer"] = "pointer"

    def __post_init__(self) -> None:
        if self.phase not in ("down", "move", "up"):
            raise ValueError(f"phase must be down, move or up: {self.phase!r}")
        for name, value in (("x", self.x), ("y", self.y)):
            if isinstance(value, bool) or not (isinstance(value, (int, float)) and 0.0 <= float(value) <= 1.0):
                raise ValueError(f"{name} out of range: {value!r}")

    def to_wire(self) -> dict[str, Any]:
        return {"kind": "pointer", "phase": self.phase, "x": round(float(self.x), 4), "y": round(float(self.y), 4)}


Action = MoveAction | ReleaseAction | PointerAction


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

# --- Battle (docs/contracts/battle.md "Battle observation") ---------------------------------

GATE_OPS = ("add", "sub", "mul", "div")


@dataclass(frozen=True)
class ShellObs:
    x: float
    z: float
    fuse: int


@dataclass(frozen=True)
class GatePanelObs:
    x0: float
    x1: float
    op: str
    n: int
    flip: bool = False
    golden: bool = False
    claimed: int = -1

    def apply(self, count: int, cap: int) -> int:
        """Preview a first crossing with the whole army in this panel.

        The decision observation does not contain per-soldier positions, so this is a
        planning preview rather than the event oracle's exact per-crosser calculation.
        With ``seen == 0`` and every soldier crossing, division keeps the first of each
        group and therefore rounds up, not down.
        """
        if self.op == "add":
            return min(cap, count + self.n)
        if self.op == "sub":
            return max(0, count - self.n)
        if self.op == "mul":
            return min(cap, count * self.n)
        return (count + self.n - 1) // self.n

    @property
    def center(self) -> float:
        return (self.x0 + self.x1) / 2

    @property
    def label(self) -> str:
        return {"add": "+", "sub": "-", "mul": "x", "div": "/"}[self.op] + str(self.n)


@dataclass(frozen=True)
class StripObs:
    id: int
    z: float
    panels: tuple[GatePanelObs, ...]
    ally_crossed: bool
    sliding: bool = False


@dataclass(frozen=True)
class GroupObs:
    id: int
    count: int
    x: float
    z: float
    engaged: bool
    kind: str = "grunt"


def _branch(raw: Any) -> tuple[float, float] | None:
    if raw is None:
        return None
    if not isinstance(raw, list) or len(raw) != 2:
        raise ValueError(f"branch {raw!r}")
    x0, x1 = _unit(raw[0]), _unit(raw[1])
    if not x0 < x1:
        raise ValueError(f"branch {raw!r}")
    return (x0, x1)


ROUTE_NAMES = ("safe", "rich", "armory", "ambush", "bounty")


@dataclass(frozen=True)
class ForkObs:
    z: float
    routes: tuple[str, ...]


def _route(v: Any) -> str | None:
    if v is None:
        return None
    if v not in ROUTE_NAMES:
        raise ValueError(f"route {v!r}")
    return str(v)


@dataclass(frozen=True)
class BattleObservation:
    """Player-visible battle observation (normalized). Never contains soldier-level state."""

    tick: int
    viewport: tuple[int, int]
    phase: str
    wave: int
    kills: int
    ally_losses: int
    over: bool
    ally_count: int
    ally_x: float
    ally_half_width: float
    groups: tuple[GroupObs, ...]
    strips: tuple[StripObs, ...]
    shells: tuple[ShellObs, ...] = ()
    streak: int = 0
    frenzy_ticks: int = 0
    # ADR-0022 Crossroads (player-visible): the road is stopped by a clash, the fork ahead
    # (normalized z and route names, left to right), the picked and running routes, a bounty target.
    clashing: bool = False
    fork: ForkObs | None = None
    route: str | None = None
    wave_route: str | None = None
    bounty: bool = False
    # ADR-0023: the branch road the army is on, (x0, x1) normalized; the army cannot leave it.
    branch: tuple[float, float] | None = None
    # How far ahead (normalized z) the branch rejoins the main road; None on the main road.
    branch_z: float | None = None

    @staticmethod
    def parse(raw: Any) -> BattleObservation:
        if not isinstance(raw, dict):
            raise ProtocolError("bad_response", "observation is not an object")
        try:
            vw, vh = raw["viewport"]
            a = raw["allies"]
            groups = tuple(
                GroupObs(
                    id=_int(g["id"]), count=_int(g["count"]), x=float(g["x"]),
                    z=float(g["z"]), engaged=_bool(g["engaged"]),
                    kind=_kind(g.get("kind", "grunt")),
                )
                for g in raw["groups"]
            )
            strips = tuple(
                StripObs(
                    id=_int(st["id"]),
                    z=float(st["z"]),
                    ally_crossed=_bool(st["ally_crossed"]),
                    sliding=_bool(st.get("sliding", False)),
                    panels=tuple(
                        GatePanelObs(
                            x0=_unit(p["x0"]), x1=_unit(p["x1"]),
                            op=_op(p["op"]), n=_int(p["n"]),
                            flip=_bool(p.get("flip", False)),
                            golden=_bool(p.get("golden", False)),
                            claimed=_int(p.get("claimed", -1)),
                        )
                        for p in st["panels"]
                    ),
                )
                for st in raw["strips"]
            )
            shells = tuple(
                ShellObs(x=_unit(s["x"]), z=_unit(s["z"]), fuse=_int(s["fuse"]))
                for s in raw.get("shells", ())
            )
            fork_raw = raw.get("fork")
            fork = None
            if fork_raw is not None:
                routes = tuple(_route(r) or "" for r in fork_raw["routes"])
                if not 2 <= len(routes) <= 3:
                    raise ValueError(f"fork routes {routes!r}")
                fork = ForkObs(z=float(fork_raw["z"]), routes=routes)
            phase = raw["phase"]
            if phase not in ("running", "defeat"):
                raise ValueError(f"phase {phase!r}")
            return BattleObservation(
                tick=_int(raw["tick"]), viewport=(_int(vw), _int(vh)), phase=phase, wave=_int(raw["wave"]),
                kills=_int(raw["kills"]), ally_losses=_int(raw["ally_losses"]), over=_bool(raw["over"]),
                ally_count=_int(a["count"]), ally_x=_unit(a["x"]), ally_half_width=float(a["half_width"]),
                groups=groups, strips=strips, shells=shells,
                streak=_int(raw.get("streak", 0)), frenzy_ticks=_int(raw.get("frenzy_ticks", 0)),
                clashing=_bool(raw.get("clashing", False)), fork=fork,
                route=_route(raw.get("route")), wave_route=_route(raw.get("wave_route")),
                bounty=_bool(raw.get("bounty", False)),
                branch=_branch(raw.get("branch")),
                branch_z=(None if raw.get("branch_z") is None else float(raw["branch_z"])),
            )
        except (KeyError, TypeError, ValueError) as e:
            raise ProtocolError("bad_response", f"malformed battle observation: {e!r}") from e

    def next_strip(self) -> StripObs | None:
        """The nearest strip the allies have not crossed yet."""
        ahead = [s for s in self.strips if not s.ally_crossed]
        return min(ahead, key=lambda s: (s.z, s.id)) if ahead else None


ARMY_CAP = 1000
GROUP_CAP = 200
MAX_ALIVE_ENEMIES = 600  # ADR-0013: most enemies alive at once

# Enemy kinds (ADR-0016/0021/0023, contract "Rules"), indexed by kind id 0..6.
KIND_NAMES = ("grunt", "brute", "giant", "boss", "gunner", "shield", "bomber")
KIND_GROUP_CAP = (200, 48, 12, 4, 4, 16, 6)  # most soldiers in one group of this kind


def _op(v: Any) -> str:
    if v not in GATE_OPS:
        raise ValueError(f"op {v!r}")
    return str(v)


def _kind(v: Any) -> str:
    if v not in KIND_NAMES:
        raise ValueError(f"kind {v!r}")
    return str(v)
