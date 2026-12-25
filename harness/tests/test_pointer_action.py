from __future__ import annotations

import pytest

from harness.protocol import PointerAction


def test_pointer_action_wire_shape() -> None:
    assert PointerAction("down", 0.5, 0.81234567).to_wire() == {"kind": "pointer", "phase": "down", "x": 0.5, "y": 0.8123}


@pytest.mark.parametrize("phase,x,y", [("press", 0.5, 0.5), ("down", -0.1, 0.5), ("up", 0.5, 1.01), ("move", True, 0.5)])
def test_pointer_action_rejects_bad_values(phase: str, x: float, y: float) -> None:
    with pytest.raises(ValueError):
        PointerAction(phase, x, y)  # type: ignore[arg-type]
