"""GPU web performance check (ADR-0011).

Plays the release web export's fixed `heavy` scenario in mobile Chromium on the host GPU
(ANGLE gl-egl) and records the game's per-second PERF lines. Exit 0 at or above target,
1 below target, 2 when the result is invalid (no GPU renderer, no PERF lines).

    uv run --project harness python -m harness.web.perf [--seconds 30] [--target 50]
"""

from __future__ import annotations

import argparse
import json
import os
import re
import statistics
import subprocess
import sys
import time
from pathlib import Path

from playwright.sync_api import sync_playwright

from harness.web.serve import serve_dir

_ROOT = Path(__file__).resolve().parents[2]
_WEB = _ROOT / "artifacts/web"
_GPU_ARGS = ["--enable-gpu", "--ignore-gpu-blocklist", "--use-angle=gl-egl"]
_PERF = re.compile(r"PERF fps=([\d.]+) sim_ms=([\d.]+) allies=(\d+) enemies=(\d+)(?: view_ms=([\d.]+))?")
_RENDERER_JS = """() => { const c = document.createElement('canvas').getContext('webgl2');
  const d = c && c.getExtension('WEBGL_debug_renderer_info');
  return d ? c.getParameter(d.UNMASKED_RENDERER_WEBGL) : (c ? 'unknown' : 'no-webgl2'); }"""


def _git_sha() -> str:
    out = subprocess.run(["git", "rev-parse", "HEAD"], cwd=_ROOT, capture_output=True, text=True, check=False)
    dirty = subprocess.run(["git", "status", "--porcelain", "--untracked-files=no"], cwd=_ROOT, capture_output=True, text=True, check=False)
    return out.stdout.strip() + ("-dirty" if dirty.stdout.strip() else "")


def measure(seconds: float, scenario: str, warmup: float) -> dict[str, object]:
    samples: list[dict[str, float]] = []
    errors: list[str] = []
    with serve_dir(_WEB) as url, sync_playwright() as pw:
        browser = pw.chromium.launch(headless=True, args=_GPU_ARGS)
        ctx = browser.new_context(viewport={"width": 390, "height": 844}, device_scale_factor=3, is_mobile=True, has_touch=True)
        page = ctx.new_page()
        started = time.monotonic()

        def on_console(msg: object) -> None:
            text = getattr(msg, "text", "")
            m = _PERF.search(text)
            if m:
                samples.append({"t": time.monotonic() - started, "fps": float(m[1]), "sim_ms": float(m[2]), "allies": int(m[3]), "enemies": int(m[4]), "view_ms": float(m[5]) if m[5] else -1.0})
            elif getattr(msg, "type", "") == "error":
                errors.append(text)

        page.on("console", on_console)
        page.on("pageerror", lambda exc: errors.append(str(exc)))
        page.goto(f"{url}?scenario={scenario}", wait_until="domcontentloaded", timeout=60000)
        renderer = page.evaluate(_RENDERER_JS)
        deadline = time.monotonic() + warmup + seconds + 20
        while time.monotonic() < deadline and len([s for s in samples if s["t"] >= warmup]) < seconds:
            page.wait_for_timeout(500)
        version = browser.version
        browser.close()
    window = [s for s in samples if s["t"] >= warmup][: int(seconds)]
    fps = [s["fps"] for s in window]
    result: dict[str, object] = {
        "scenario": scenario, "renderer": renderer, "chromium": version, "git_sha": _git_sha(),
        "load_avg": os.getloadavg(), "viewport": "390x844@3", "warmup_s": warmup, "samples": window, "errors": errors[:10],
    }
    if fps:
        ordered = sorted(fps)
        result |= {
            "fps_mean": round(statistics.fmean(fps), 1),
            "fps_p5": ordered[max(0, int(len(ordered) * 0.05) - 1)] if len(ordered) >= 20 else ordered[0],
            "fps_worst": ordered[0],
            "sim_ms_mean": round(statistics.fmean(s["sim_ms"] for s in window), 3),
            "sim_ms_max": max(s["sim_ms"] for s in window),
            "view_ms_mean": round(statistics.fmean(s["view_ms"] for s in window), 3),
            "allies_range": [min(s["allies"] for s in window), max(s["allies"] for s in window)],
            "enemies_range": [min(s["enemies"] for s in window), max(s["enemies"] for s in window)],
        }
    return result


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--seconds", type=float, default=30.0)
    parser.add_argument("--warmup", type=float, default=5.0)
    parser.add_argument("--target", type=float, default=50.0)
    parser.add_argument("--scenario", default="heavy")
    parser.add_argument("--out", type=Path, default=_ROOT / "artifacts/perf")
    args = parser.parse_args(argv)
    if not (_WEB / "index.html").exists():
        print("web export missing: run make export-web", file=sys.stderr)
        return 2
    result = measure(args.seconds, args.scenario, args.warmup)
    args.out.mkdir(parents=True, exist_ok=True)
    path = args.out / f"perf-{time.strftime('%Y%m%dT%H%M%S')}.json"
    path.write_text(json.dumps(result, indent=2))
    renderer = str(result["renderer"])
    gpu = "intel" in renderer.lower() and "swiftshader" not in renderer.lower()
    if not gpu or "fps_mean" not in result:
        verdict, code = "INVALID", 2
    elif float(result["fps_mean"]) >= args.target:  # type: ignore[arg-type]
        verdict, code = "PASS", 0
    else:
        verdict, code = "BELOW-TARGET", 1
    print(f"PERF-RESULT {verdict} mean={result.get('fps_mean')} p5={result.get('fps_p5')} worst={result.get('fps_worst')} "
          f"sim_ms_mean={result.get('sim_ms_mean')} view_ms_mean={result.get('view_ms_mean')} allies={result.get('allies_range')} enemies={result.get('enemies_range')} "
          f"renderer={renderer!r} load={tuple(round(x, 1) for x in result['load_avg'])} -> {path.relative_to(_ROOT)}")  # type: ignore[union-attr]
    return code


if __name__ == "__main__":
    raise SystemExit(main())
