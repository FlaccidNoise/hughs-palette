# Godot 4.6 binary. Uses `godot` from PATH; override for a non-PATH install:
#   make run GODOT=~/Downloads/Godot.app/Contents/MacOS/Godot
GODOT ?= godot
PROJECT := $(CURDIR)/project.godot
LOG := $(CURDIR)/godot.log
VALIDATE_LOG := $(CURDIR)/validate.log

.PHONY: help run run-log editor import validate screenshot

help: ## Show available targets
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | sort | awk 'BEGIN {FS = ":.*?## "}; {printf "  %-15s %s\n", $$1, $$2}'

run: ## Run the game (stdout)
	$(GODOT) --path $(CURDIR) 2>&1

run-log: ## Run the game, capture output to godot.log
	$(GODOT) --path $(CURDIR) 2>&1 | tee $(LOG)

dev-run: ## Run with the DevTools bridge armed (tools/devctl.py drives it)
	HUGH_DEVTOOLS=1 $(GODOT) --path $(CURDIR) 2>&1 | tee $(LOG)

run-headless: ## Run headless for 5 seconds to check for parse/load errors
	perl -e 'alarm 5; exec @ARGV' $(GODOT) --path $(CURDIR) --headless 2>&1 || true

editor: ## Open the Godot editor
	$(GODOT) --path $(CURDIR) --editor &

import: ## Import project resources (no editor UI)
	$(GODOT) --path $(CURDIR) --headless --import 2>&1

screenshot: ## Capture the game window to screenshot.png
	@screencapture -l $$(osascript -e 'tell app "System Events" to get id of first window of (first process whose name contains "Hugh")') $(CURDIR)/screenshot.png 2>/dev/null || screencapture -w $(CURDIR)/screenshot.png
	@echo "Saved to $(CURDIR)/screenshot.png"

validate: ## Headless import + brief run to surface errors (fails on error)
	@echo "=== Importing resources ==="
	$(GODOT) --path $(CURDIR) --headless --import 2>&1
	@echo ""
	@echo "=== Running headless (5s) ==="
	@perl -e 'alarm 5; exec @ARGV' $(GODOT) --path $(CURDIR) --headless > $(VALIDATE_LOG) 2>&1; \
	status=$$?; \
	cat $(VALIDATE_LOG); \
	if [ $$status -ne 142 ] && [ $$status -ne 0 ]; then \
		echo "FAIL: headless run exited $$status before the 5s alarm (142 = SIGALRM = survived)"; \
		exit 1; \
	fi; \
	if grep -qE 'SCRIPT ERROR|ERROR:' $(VALIDATE_LOG); then \
		echo "FAIL: Godot reported errors during the headless run:"; \
		grep -nE 'SCRIPT ERROR|ERROR:' $(VALIDATE_LOG); \
		exit 1; \
	fi; \
	echo "OK: 5s headless run, no errors"
