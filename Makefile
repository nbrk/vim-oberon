VIM ?= vim
OBNC ?= obnc

.PHONY: test test-vim test-obnc

test: test-obnc test-vim

test-obnc:
	@set -eu; \
	tmp=$$(mktemp -d); \
	trap 'rm -rf "$$tmp"' EXIT; \
	cp test/fixtures/*.obn "$$tmp/"; \
	cd "$$tmp"; \
	"$(OBNC)" FixtureMain.obn; \
	./FixtureMain >/dev/null

test-vim:
	@"$(VIM)" -Nu /dev/null -i NONE -n -es -S test/run.vim
