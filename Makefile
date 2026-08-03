GODOT := ~/Downloads/Godot.app/Contents/MacOS/Godot
PROJECT := $(CURDIR)/project.godot
LOG := $(CURDIR)/godot.log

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

validate: ## Headless import + brief run to surface errors
	@echo "=== Importing resources ==="
	$(GODOT) --path $(CURDIR) --headless --import 2>&1
	@echo ""
	@echo "=== Running headless (5s) ==="
	perl -e 'alarm 5; exec @ARGV' $(GODOT) --path $(CURDIR) --headless 2>&1 || true
