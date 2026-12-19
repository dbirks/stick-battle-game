GODOT ?= $(CURDIR)/.tools/godot/4.7.2/godot
UV ?= uv

.PHONY: setup import test-gd test-py test check
setup:
	./tools/install-godot.sh
import:
	$(GODOT) --headless --path game --import
test-gd: import
	$(GODOT) --headless --path game -s res://tests/run_tests.gd
test-py:
	$(UV) run --project harness pytest -q harness/tests
test: test-gd test-py
check: test
