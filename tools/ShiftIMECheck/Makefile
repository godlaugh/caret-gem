SWIFTC ?= swiftc
BIN_DIR := $(HOME)/.local/bin
RULE_DIR := $(HOME)/.config/karabiner/assets/complex_modifications
CLI := /Library/Application Support/org.pqrs/Karabiner-Elements/bin/karabiner_cli

.PHONY: all check probe install

all: .build/switch-ime

.build/switch-ime: Toggle.swift
	mkdir -p .build
	$(SWIFTC) -O $< -o $@

probe: .build/probe

.build/probe: Probe.swift
	mkdir -p .build
	$(SWIFTC) $< -o $@

check: all probe
	"$(CLI)" --lint-complex-modifications "$(CURDIR)/shift-direct.json"
	.build/switch-ime --check

install: check
	@test ! -e "$(BIN_DIR)/switch-ime" && test ! -L "$(BIN_DIR)/switch-ime" || { echo "Existing switch-ime. No files installed."; exit 1; }
	@test ! -e "$(RULE_DIR)/shift-ime-check.json" && test ! -L "$(RULE_DIR)/shift-ime-check.json" || { echo "Existing rule. No files installed."; exit 1; }
	mkdir -p "$(BIN_DIR)" "$(RULE_DIR)"
	install -m 755 .build/switch-ime "$(BIN_DIR)/switch-ime"
	install -m 644 shift-direct.json "$(RULE_DIR)/shift-ime-check.json"
	@echo "Enable ShiftIMECheck in Karabiner-Elements → Complex Modifications."
