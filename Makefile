GODOT ?= $(CURDIR)/.tools/godot/4.7.2/godot
UV ?= uv
PY = $(UV) run --project harness python -m
SEEDS ?= 1-20

.PHONY: branding setup import test-gd test-py test scenarios replay-check export-web test-web perf-web policies battle-policies check
setup:                ## pinned Godot 4.7.2 + web templates (ADR-0004), harness venv
	./tools/install-godot.sh
	$(UV) sync --project harness
import:
	$(GODOT) --headless --path game --import
test-gd: import       ## GDScript unit tests (ADR-0005)
	$(GODOT) --headless --path game -s res://tests/run_tests.gd
test-py:              ## harness unit + real-Godot integration tests
	$(UV) run --project harness pytest -q harness/tests
test: test-gd test-py
scenarios:            ## POC and battle scenario fixtures, twice each, identical hashes required
	$(PY) harness.scenario examples/scenarios/poc_*.json --repeat 2 --out artifacts/scenarios/latest
	$(PY) harness.battle_scenario examples/scenarios/battle_*.json --repeat 2 --out artifacts/scenarios/battle
replay-check:         ## record a scripted run and replay it
	$(PY) harness.runner --policy scripted --seeds 1-3 --out artifacts/runs/replay-check
	$(PY) harness.replay artifacts/runs/replay-check/trace.jsonl
	rm -rf artifacts/runs/battle-replay-check
	$(PY) harness.battle_runner --policy scripted --seeds 1-3 --max-ticks 3000 --out artifacts/runs/battle-replay-check
	$(PY) harness.battle_replay artifacts/runs/battle-replay-check
export-web: import    ## single-threaded release export (dev/ and tests/ excluded)
	mkdir -p artifacts/web
	$(GODOT) --headless --path game --export-release Web ../artifacts/web/index.html
	cp art/social.png artifacts/web/index.social.png
test-web: export-web  ## mobile Chromium touch smoke (WebKit when host libs exist)
	$(UV) run --project harness pytest -q -rs harness/web/test_web_smoke.py
perf-web: export-web  ## heavy scenario FPS in mobile Chromium on the host GPU (ADR-0011); not part of check
	$(UV) run --project harness python -m harness.web.perf
battle-policies:      ## 3D battle: random, random-gate, scripted, decision gate-chooser (ADR-0012)
	for p in random random-gate scripted decision; do $(PY) harness.battle_runner --policy $$p --seeds $(SEEDS) --out artifacts/runs/battle-$$p || exit 1; done
policies:             ## random vs scripted vs decision (needs LLMC_API_KEY for the model; falls back without)
	$(PY) harness.runner --policy random --seeds $(SEEDS) --out artifacts/runs/random
	$(PY) harness.runner --policy scripted --seeds $(SEEDS) --out artifacts/runs/scripted
	$(PY) harness.runner --policy decision --seeds $(SEEDS) --out artifacts/runs/decision
branding:             ## re-render the icon, boot splash and link preview from art/gen_art.py (needs rsvg-convert)
	python3 art/gen_art.py
	rsvg-convert -w 512 -h 512 art/icon.svg -o game/branding/icon.png
	rsvg-convert -w 144 -h 144 art/icon.svg -o game/branding/icon_144.png
	rsvg-convert -w 180 -h 180 art/icon.svg -o game/branding/icon_180.png
	rsvg-convert art/splash.svg -o game/branding/splash.png
	rsvg-convert art/social.svg -o art/social.png
check: test scenarios replay-check test-web
