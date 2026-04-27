.PHONY: lint

lint:
	shellcheck ./bin/mfds ./audit/audit.sh ./modules/scripts/*.sh

