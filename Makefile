# Balerica Bank operations.
# Requires GNU make and bash (Git Bash on Windows is fine).
# Account and tenant checks live in the scripts. Export them before deploy or cleanup:
#   export EXPECTED_ACCOUNT_ID=123456789012
#   export EXPECTED_TENANT_ID=<entra-tenant-guid>

# Chocolatey's Windows GNU make runs recipes in cmd.exe unless SHELL names a
# Unix shell it recognizes (a path ending in sh.exe or bash.exe). Git Bash is
# not usually on PATH; System32\bash.exe is only the WSL launcher.
ifeq ($(OS),Windows_NT)
  GIT_BASH := $(wildcard C:/Program\ Files/Git/bin/bash.exe)
  ifneq ($(strip $(GIT_BASH)),)
    SHELL := $(GIT_BASH)
  else
    SHELL := bash.exe
  endif
else
  SHELL := bash
endif
.SHELLFLAGS := -eu -o pipefail -c
.DEFAULT_GOAL := help

ROOT := $(abspath $(dir $(lastword $(MAKEFILE_LIST))))
export AWS_PAGER :=
export MSYS_NO_PATHCONV := 1
export MSYS2_ARG_CONV_EXCL := *

AWS_REGION ?= us-east-1
export AWS_REGION
OPERATOR_PROFILE ?= balerica-operator
REPORT_DIR := $(ROOT)/reports

.PHONY: help deploy role cleanup teardown check check-foundations check-revoked test _require-target _require-upn

help:
	@printf '%s\n' \
	  'Balerica Bank' \
	  '  make deploy                          Build or resume the lab' \
	  '  make role                            Create or update the EC2 workload role only' \
	  '  make cleanup                         Stop billing; keep the network and connections' \
	  '  make teardown                        Stop billing and remove the network and EC2 role too' \
	  '  make check USER_UPN=user@domain      Gates 01-12' \
	  '  make check-foundations USER_UPN=...  Gates 01-05' \
	  '  make check-revoked USER_UPN=...      Gate 12 sign-off' \
	  '  make test                            Offline checker unit tests' \
	  '' \
	  'Required for deploy, cleanup and teardown: EXPECTED_ACCOUNT_ID, EXPECTED_TENANT_ID' \
	  'Optional: AWS_REGION (default us-east-1), ALLOWED_CIDR, OPERATOR_PROFILE, SKIP_REMOTE=1'

deploy: _require-target
	bash "$(ROOT)/scripts/deploy.sh"

role:
	bash "$(ROOT)/scripts/iam_role.sh"

cleanup: _require-target
	bash "$(ROOT)/scripts/cleanup.sh"

teardown: _require-target
	bash "$(ROOT)/scripts/cleanup.sh" --full

check: _require-upn
	mkdir -p "$(REPORT_DIR)"
	python "$(ROOT)/python/Final_All_Gates_Checker.py" \
	  --user-upn "$(USER_UPN)" \
	  --operator-profile "$(OPERATOR_PROFILE)" \
	  $(if $(SKIP_REMOTE),--skip-remote-windows,) \
	  --report "$(REPORT_DIR)/balerica_all_gates_report.json"

check-foundations: _require-upn
	mkdir -p "$(REPORT_DIR)"
	python "$(ROOT)/python/1-5GatesChecker.py" \
	  --user-upn "$(USER_UPN)" \
	  --skip-remote-windows \
	  --report "$(REPORT_DIR)/gates_1_5_report.json"

check-revoked: _require-upn
	mkdir -p "$(REPORT_DIR)"
	python "$(ROOT)/python/Final_All_Gates_Checker.py" \
	  --user-upn "$(USER_UPN)" \
	  --operator-profile "$(OPERATOR_PROFILE)" \
	  --expect-revoked \
	  --skip-remote-windows \
	  --report "$(REPORT_DIR)/balerica_all_gates_report.json"

test:
	python -m unittest discover -s "$(ROOT)/python/tests" -v

_require-target:
	@test -n "$(EXPECTED_ACCOUNT_ID)" || { printf '%s\n' 'Set EXPECTED_ACCOUNT_ID to the 12-digit lab account.' >&2; exit 1; }
	@test -n "$(EXPECTED_TENANT_ID)" || { printf '%s\n' 'Set EXPECTED_TENANT_ID to the Entra tenant ID.' >&2; exit 1; }

_require-upn:
	@test -n "$(USER_UPN)" || { printf '%s\n' 'Set USER_UPN to the test user, for example: make check USER_UPN=user@domain' >&2; exit 1; }
