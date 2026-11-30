TF ?= terraform
.DEFAULT_GOAL := check
.PHONY: init check plan deploy destroy verify cost
init:
	$(TF) init

check:
	$(TF) fmt -recursive -check
	$(TF) init -backend=false
	$(TF) validate
	$(TF) test
	$(TF) -chdir=organization init -backend=false
	$(TF) -chdir=organization validate
	python3 -m unittest discover -s tests -p 'test_*.py'

plan: init
	$(TF) plan

deploy: init
	$(TF) apply

destroy: init
	$(TF) destroy

verify:
	python3 scripts/verify.py

cost:
	infracost breakdown --path . --show-skipped
