"""Decision policy over the LLM Collective System One endpoint (ADR-0007).

Discretized choice over precomputed options. Strict offline behavior: missing key, timeouts,
HTTP errors, invalid JSON or invalid choices lead to one retry and then the declared fallback
policy. After 3 consecutive failed decisions a circuit skips the network for 50 decisions.
The API key is never logged.
"""

from __future__ import annotations

import hashlib
import json
import os
import time
import urllib.request
from typing import Any, Callable, Literal

from harness.observation_text import option_criteria, options, render_state
from harness.policies.base import DEFAULT_HOLD_TICKS, Policy
from harness.policies.scripted import ScriptedPolicy
from harness.protocol import Decision, MoveAction, Observation, ReleaseAction

PostFn = Callable[[str, dict, dict, float], dict]  # url, headers, body, timeout -> parsed JSON

TIMEOUT_S = 3.0
RETRIES = 1  # one retry after the first failure
CIRCUIT_OPEN_DECISIONS = 50
CIRCUIT_FAILURE_THRESHOLD = 3

INSTRUCTIONS = "Which move best catches the falling coin? Pick an option that would catch it if one exists."
RAW_INSTRUCTIONS = "Which move best catches the falling coin?"


def _default_post(url: str, headers: dict[str, str], body: dict[str, Any], timeout: float) -> dict[str, Any]:
    req = urllib.request.Request(
        url, data=json.dumps(body).encode("utf-8"), headers=headers, method="POST"
    )
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode("utf-8"))


class DecisionPolicy:
    """Chooses among offered options via the decision model; falls back deterministically."""

    name = "decision"

    def __init__(
        self,
        fallback: Policy | None = None,
        post: PostFn | None = None,
        api_key: str | None = None,
        url: str | None = None,
        model: str | None = None,
        variant: Literal["guided", "raw"] = "guided",
    ) -> None:
        self.variant = variant
        self.name = "decision-raw" if variant == "raw" else "decision"
        self.api_key: str | None = api_key if api_key is not None else os.environ.get("LLMC_API_KEY")
        self.url = url or os.environ.get(
            "SYSTEMONE_URL", "https://llm-collective.e-gineering.com/v1/systemone"
        )
        self.model = model or os.environ.get("SYSTEMONE_MODEL", "david-birks/nemotron-3-5-decision-8b")
        self._post: PostFn = post if post is not None else _default_post
        self.fallback: Policy = fallback if fallback is not None else ScriptedPolicy()
        self.stats: dict[str, Any] = {"calls": 0, "failures": 0, "fallbacks": 0, "latencies": []}
        self._consecutive_failures = 0
        self._circuit_remaining = 0

    def reset(self, seed: int) -> None:
        self._consecutive_failures = 0
        self._circuit_remaining = 0
        self.fallback.reset(seed)

    def decide(self, obs: Observation) -> Decision:
        verdicts = self.variant == "guided"
        opts = options(obs, offer_track=verdicts)
        if not self.api_key:
            return self._fallback_decision(obs, "no_api_key", count_failure=False)
        if self._circuit_remaining > 0:
            self._circuit_remaining -= 1
            return self._fallback_decision(obs, "circuit_open", count_failure=False)

        body = {
            "model": self.model,
            "state": render_state(obs, opts, verdicts=verdicts),
            "questions": {
                "move": {
                    "type": "choice",
                    "instructions": INSTRUCTIONS if verdicts else RAW_INSTRUCTIONS,
                    "criteria": option_criteria(opts, verdicts=verdicts),
                }
            },
        }
        headers = {"Authorization": f"Bearer {self.api_key}", "Content-Type": "application/json"}
        last_error = "unknown"
        for _ in range(1 + RETRIES):
            self.stats["calls"] += 1
            started = time.perf_counter()
            try:
                answer = self._post(self.url, headers, body, TIMEOUT_S)
            except (OSError, ValueError) as exc:  # TimeoutError/URLError/HTTPError; JSON decode
                last_error = type(exc).__name__
                self.stats["failures"] += 1
                continue
            latency_ms = (time.perf_counter() - started) * 1000.0
            self.stats["latencies"].append(latency_ms)
            try:
                choice, move = self._parse_choice(answer, opts)
            except ValueError as exc:
                last_error = str(exc)
                self.stats["failures"] += 1
                continue
            self._consecutive_failures = 0
            action: MoveAction | ReleaseAction = (
                ReleaseAction() if choice == "stay" else MoveAction(target_x=opts[choice].target_x or 0.0)
            )
            info: dict[str, Any] = {
                "policy": self.name,
                "variant": self.variant,
                "source": "model",
                "choice": choice,
                "probabilities": move.get("probabilities"),
                "confidence": move.get("confidence"),
                "latency_ms": round(latency_ms, 1),
                "request_sha256": hashlib.sha256(json.dumps(body, sort_keys=True).encode()).hexdigest(),
            }
            return Decision(action=action, hold_ticks=DEFAULT_HOLD_TICKS, info=info)
        return self._fallback_decision(obs, last_error, count_failure=True)

    @staticmethod
    def _parse_choice(answer: Any, opts: dict[str, Any]) -> tuple[str, dict[str, Any]]:
        if not isinstance(answer, dict):
            raise ValueError("response is not an object")
        try:
            move = answer["answers"]["move"]
            choice = move["choice"]
        except (KeyError, TypeError) as exc:
            raise ValueError(f"missing answers.move.choice: {exc!r}") from exc
        if not isinstance(choice, str) or choice not in opts:
            raise ValueError(f"invalid choice: {choice!r}")
        return choice, move if isinstance(move, dict) else {}

    def _fallback_decision(self, obs: Observation, error: str, *, count_failure: bool) -> Decision:
        decision = self.fallback.decide(obs)
        decision.info = {
            **decision.info,
            "source": "fallback",
            "error": error,
            "variant": self.variant,
        }
        self.stats["fallbacks"] += 1
        if count_failure:
            self._consecutive_failures += 1
            if self._consecutive_failures >= CIRCUIT_FAILURE_THRESHOLD:
                self._circuit_remaining = CIRCUIT_OPEN_DECISIONS
                self._consecutive_failures = 0
        return decision
