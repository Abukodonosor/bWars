GODOT_REL := .tools/godot/Godot_v4.7.2-stable_linux.x86_64
# A git worktree has no .tools of its own: fall back to the main checkout's.
MAIN_ROOT := $(abspath $(shell git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)/..)
GODOT ?= $(firstword $(wildcard $(GODOT_REL) $(MAIN_ROOT)/$(GODOT_REL)) $(GODOT_REL))
# Release version = latest tag without the leading v (v0.3.1-alpha -> 0.3.1-alpha).
VERSION ?= $(patsubst v%,%,$(shell git describe --tags --abbrev=0 2>/dev/null || echo v0.0.0))
PROJECT := --path client

.PHONY: help run editor build build-linux build-windows dist site install validate test-sim test-client test-editor test-py test check

help:
	@echo "make run          start the game"
	@echo "make editor       open the map and data editor"
	@echo "make build        release binary for Linux x86_64 -> build/bugwars"
	@echo "make build-windows  release exe for Windows x86_64 -> build/BAG_WARS.exe"
	@echo "make dist         both builds packed into dist/ with SHA256SUMS"
	@echo "make site         site data, icons and downloads into web-site/ (after make dist)"
	@echo "make install      build, then install it for you: bugwars command + app menu entry"
	@echo "make validate     check data and maps (fast)"
	@echo "make test         run every test suite (slow)"
	@echo "make test-sim|test-client|test-editor|test-py   one suite"
	@echo "make check        validate + python tests (fast)"

run:
	./run.sh

editor:
	$(GODOT) $(PROJECT) res://editor/editor_main.tscn

# Needs the 4.7.2 export templates in ~/.local/share/godot/export_templates/4.7.2.stable/.
# --import first so a fresh checkout (no client/.godot cache) exports complete.
build:
	mkdir -p build
	$(GODOT) --headless $(PROJECT) --import
	$(GODOT) --headless $(PROJECT) --export-release "Linux" ../build/bugwars
	@ls -lh build/bugwars

build-linux: build

# Embedded pck, no console wrapper: one BAG_WARS.exe. Cross-exported, untested on Windows.
build-windows:
	mkdir -p build
	$(GODOT) --headless $(PROJECT) --import
	$(GODOT) --headless $(PROJECT) --export-release "Windows" ../build/BAG_WARS.exe
	@ls -lh build/BAG_WARS.exe

dist: build-linux build-windows
	rm -rf dist
	python3 tools/dist/make_dist.py $(VERSION) build/bugwars build/BAG_WARS.exe

# Generated parts of web-site/: race data, icons, downloads (from dist/),
# roadmap and changelog. Preview: python3 -m http.server 8780 --directory web-site
site:
	python3 tools/export_site_data.py
	python3 tools/site_fill.py

# Per-user install of the play build. REPO is where the `bugwars` command falls
# back to running from source if the installed binary is ever missing.
DATA_DIR := $(HOME)/.local/share/bugwars
BIN_DIR := $(HOME)/.local/bin
APPS_DIR := $(HOME)/.local/share/applications
REPO ?= $(CURDIR)

install: build
	install -Dm755 build/bugwars $(DATA_DIR)/bugwars
	install -Dm644 client/assets/icons/units/ant_soldier.svg $(DATA_DIR)/icon.svg
	mkdir -p $(BIN_DIR) $(APPS_DIR)
	sed 's#@REPO@#$(REPO)#' tools/bugwars_launcher.sh > $(BIN_DIR)/bugwars
	chmod 755 $(BIN_DIR)/bugwars
	sed -e 's#@BIN_DIR@#$(BIN_DIR)#' -e 's#@DATA_DIR@#$(DATA_DIR)#' tools/bugwars.desktop > $(APPS_DIR)/bugwars.desktop
	if [ -d $(HOME)/Desktop ]; then install -m755 $(APPS_DIR)/bugwars.desktop $(HOME)/Desktop/bugwars.desktop; fi
	@echo "installed: $(DATA_DIR)/bugwars, $(BIN_DIR)/bugwars, $(APPS_DIR)/bugwars.desktop"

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
