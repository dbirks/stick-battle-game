# ADR-0008: Ship the web build as a static nginx image on GHCR

- Status: Accepted (2026-12-19)
- Date: 2026-12-19
- Owner: Orchestrator
- Implementation verification: Verified: built in CI, deployed on home-k8s, mobile touch smoke passes against the live URL.

## Context

The owner wants the game deployed to their home Kubernetes cluster, built by a GitHub Action into a GHCR image. The web export is static files (HTML, JS, WASM, PCK). It is single-threaded, so it needs no COOP/COEP headers (ADR-0002).

## Decision

- `.github/workflows/image.yml` runs on pushes to main, `v*` tags, pull requests and manual dispatch. It installs the pinned Godot with `tools/install-godot.sh`, so SHA-512 is checked every time and downloads are cached. It then runs `make test-gd`, makes the release web export, and fails if the PCK contains harness or test code. Last, it builds `deploy/Dockerfile`.
- Image: `nginxinc/nginx-unprivileged:1.29-alpine`, pinned by digest. It runs as UID 101 on port 8080 and serves only `artifacts/web/index.*`; logs, screenshots and test output are excluded. `/healthz` returns `ok`. `index.html` is sent with `no-cache`, and the other files are cached for one hour.
- Tags: `ghcr.io/dbirks/stick-battle-game:sha-<7>` for every main build, plus `latest`, and `vX` for release tags. Pull requests build but do not push. Deployments should pin a `sha-` tag.
- Actions are pinned to commit SHAs. The job gets `packages: write` and nothing more.

## Alternatives

- Build Godot inside the Dockerfile: this repeats a 1.3 GB template download in every build cache and mixes engine install with the runtime image. Rejected.
- GitHub Pages: does not meet the request for a k8s deployment.

## Consequences and risks

- The image holds no model endpoint, credentials, debug bridge or harness (the export excludes `dev/` and `tests/`, and CI checks this).
- The browser smoke test needs Playwright plus Chromium, so it is not in CI yet. It runs locally against any URL with `SBG_WEB_URL=<url> uv run --project harness pytest harness/web/test_web_smoke.py`.
- New GHCR packages may start private. If the cluster cannot pull, make the package public or add a pull secret.

## Verification

- [x] Local: `docker build -f deploy/Dockerfile .`; the container serves `/healthz`, `.wasm` comes back as `application/wasm`, and the mobile Chromium touch smoke passes against it (`SBG_WEB_URL=http://127.0.0.1:18080`).
- [x] CI run 50573325431 on 26a6ca8: all steps green, pushed `sha-26a6ca8` and `latest` (digest `sha256:6329c7d0…0477`). Anonymous pull works (package is public). The pulled image passes `/healthz` and the mobile Chromium touch smoke.
- [x] home-k8s (commits 8545d648, 5f6040e8): `https://stick-battle-game.beluga-wyvern.ts.net` (tailnet only), image `sha-26a6ca8` pinned by digest. Checked independently by the orchestrator: `/healthz` ok, `.wasm` served as `application/wasm` over HTTP/2, and `SBG_WEB_URL=<url> pytest harness/web/test_web_smoke.py` gives 1 passed, 1 skipped (WebKit).
