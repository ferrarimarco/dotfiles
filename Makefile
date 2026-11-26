PACKAGES_DIR = packages
TARGET_DIR = $(HOME)

PACKAGES = $(sort agents editorconfig $(notdir $(patsubst %/,%,$(wildcard $(PACKAGES_DIR)/*/))))

.PHONY: all clean test link unlink check status lint lint-agent-config fix format $(PACKAGES)

all: link

link:
	./scripts/dotfiles.sh link "$(PACKAGES_DIR)" "$(TARGET_DIR)" $(PACKAGES)

check:
	./scripts/dotfiles.sh check "$(PACKAGES_DIR)" "$(TARGET_DIR)" $(PACKAGES)

status: check

test: check

unlink:
	./scripts/dotfiles.sh unlink "$(PACKAGES_DIR)" "$(TARGET_DIR)" $(PACKAGES)

clean:
	rm -f super-linter.log

lint:
	./scripts/lint.sh lint

lint-agent-config:
	./scripts/lint.sh lint-agent-config

fix:
	./scripts/lint.sh fix

format:
	./scripts/lint.sh format

$(PACKAGES):
	./scripts/dotfiles.sh link "$(PACKAGES_DIR)" "$(TARGET_DIR)" $@

link-%:
	./scripts/dotfiles.sh link "$(PACKAGES_DIR)" "$(TARGET_DIR)" $*

check-%:
	./scripts/dotfiles.sh check "$(PACKAGES_DIR)" "$(TARGET_DIR)" $*

status-%: check-%
	@:

unlink-%:
	./scripts/dotfiles.sh unlink "$(PACKAGES_DIR)" "$(TARGET_DIR)" $*
