GODOT := .tools/godot/Godot_v4.7.2-stable_linux.x86_64
PROJECT := --path client

.PHONY: help run editor validate test-sim test-client test-editor test-py test check

help:
	@echo "make run          start the game"
	@echo "make editor       open the map and data editor"
	@echo "make validate     check data and maps (fast)"
	@echo "make test         run every test suite (slow)"
	@echo "make test-sim|test-client|test-editor|test-py   one suite"
	@echo "make check        validate + python tests (fast)"

run:
	./run.sh

editor:
	$(GODOT) $(PROJECT) res://editor/editor_main.tscn

validate:
	python3 tools/validate.py
	python3 tools/validate_maps.py

test-py:
	python3 -m unittest discover -s tools/tests

test-sim:
	$(GODOT) --headless $(PROJECT) -s res://sim/tests/run_tests.gd

test-client:
	$(GODOT) --headless $(PROJECT) -s res://tests/run_tests.gd

test-editor:
	$(GODOT) --headless $(PROJECT) -s res://editor/tests/run_tests.gd

check: validate test-py

test: validate test-py test-sim test-client test-editor
