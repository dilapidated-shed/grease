# Linux bootstrap boundary. GNU Make invokes the pinned Icky D compiler.
# Once built, Grease itself runs the package checks and writes the receipt.
# A caller uses the exit code to decide whether it can reuse a binary.
override short_flags := $(filter-out -%,$(firstword $(MAKEFLAGS)))
ifneq (,$(strip $(foreach flag,n i t,$(findstring $(flag),$(short_flags)))))
$(error Refusing dry-run, ignore-errors or touch mode for package checks)
endif
include host/toolchain.mk
.DEFAULT_GOAL := package
.PHONY: package preflight
export OUTPUT
override OUTPUT := $(value OUTPUT)
override grease_revision := $(shell git rev-parse --verify HEAD)
override oils_revision := $(shell git rev-parse --verify HEAD:source)
override host_dmd := $(shell command -v ldmd2)
JOBS ?= 4

# The bootstrap uses a fresh directory to keep all generated objects out
# of the checkout. Every source is checked out by object ID, never by tip.
define fetch
	git -C $(work) init -q $(1)
	git -C $(work)/$(1) fetch -q --no-tags --depth=1 https://github.com/$(2).git $(3)
	git -C $(work)/$(1) checkout -q --detach $(3)
	test "$$(git -C $(work)/$(1) rev-parse HEAD)" = "$(3)"
endef

preflight: identity
	test -n "$(host_dmd)" || { echo 'Install ldc for the Icky DMD bootstrap' >&2; exit 2; }
	mkdir -p -- "$$OUTPUT"
	test -z "$$(ls -A -- "$$OUTPUT")" || { echo 'OUTPUT must be empty' >&2; exit 2; }

.PHONY: verify identity
identity:
	test "$$(uname -sm)" = "Linux x86_64"
	getconf GNU_LIBC_VERSION >/dev/null
	test -n "$(grease_revision)" && test -n "$(oils_revision)"
	test "$$(git -C source rev-parse --show-toplevel)" = "$$(realpath source)"
	test "$$(git -C source rev-parse HEAD)" = "$(oils_revision)"
	git diff --quiet --ignore-submodules=none HEAD --
	git ls-files --error-unmatch host/linux-d.mk host/package.grease host/toolchain.mk >/dev/null
	test -z "$$(git -C source status --porcelain --untracked-files=all)"
	grep -Fqx '          ref: $(ICK_REVISION)' source/.github/workflows/ysh-d.yml
	grep -Fqx '          ref: $(DRUNTIME_REVISION)' source/.github/workflows/ysh-d.yml
	grep -Fqx '          ref: $(PHOBOS_REVISION)' source/.github/workflows/ysh-d.yml
	test -n "$$OUTPUT" && test "$$(realpath -m -- "$$OUTPUT")" = "$$OUTPUT"

override dmd = $(work)/runtime/generated/linux/release/64/dmd
override phobos = $(work)/phobos/generated/linux/release/64/libphobos2.a
# D embeds import paths in diagnostics. Keep them relative both when building
# Phobos and when compiling from the sibling Oils archive.
override flags = -conf= -fPIC -w -Iysh/d/source -Jstdlib -J. \
	-I../runtime/druntime/import -I../phobos $(phobos) \
	-defaultlib= -debuglib= -L-lpthread -L-lm -L-ldl

package: preflight
	$(eval override work := $(shell test -z "$$(printf '%s' "$$TMPDIR" | LC_ALL=C tr -d 'a-zA-Z0-9_./-')" && mktemp -d --tmpdir grease-d.XXXXXXXXXX))
	test -d "$(work)" && test "$(words $(work))" = 1 && test "$$(realpath -- "$(work)")" = "$(work)"
	@echo "Icky DMD bootstrap directory $(work)"
	$(call fetch,ick,dilapidated-shed/ick,$(ICK_REVISION))
	$(call fetch,runtime,dlang/dmd,$(DRUNTIME_REVISION))
	$(call fetch,phobos,dlang/phobos,$(PHOBOS_REVISION))
	cd $(work)/ick/dmd/compiler/src && "$(host_dmd)" -run ./build.d dmd HOST_DMD="$(host_dmd)"
	install -D -m 755 $(work)/ick/dmd/generated/linux/release/64/dmd $(dmd)
	$(dmd) --version
	$(MAKE) -C $(work)/runtime/druntime -j$(JOBS) MODEL=64 OS=linux BUILD=release SHARED=0 DMD=$(dmd)
	$(MAKE) -C $(work)/phobos -j$(JOBS) MODEL=64 OS=linux BUILD=release SHARED=0 \
		USE_IMPORTC=1 DMD_DIR=../runtime DMD=$(dmd)
	# Compile only committed material, including standard library imports.
	git -C source archive -o $(work)/source.tar $(oils_revision) ysh/d/source stdlib oils-version.txt LICENSE.txt
	mkdir $(work)/oils
	tar -xf $(work)/source.tar -C $(work)/oils
	cd $(work)/oils && find ysh/d/source/yshd -name '*.d' -type f -print > ../modules
	LC_ALL=C sort $(work)/modules -o $(work)/modules
	test -s $(work)/modules
	cd $(work)/oils && $(dmd) $(flags) ysh/d/source/app.d @../modules -of=../ysh-d
	$(work)/ysh-d host/package.grease "$(grease_revision)" "$(oils_revision)" "$(work)" "$$OUTPUT"
	rm -rf -- $(work)

# Inspect a cached build without executing it, contacting the network or
# trusting a list of paths read from the package. Compare the complete receipt.
verify: identity
	test -x "$$OUTPUT/bin/grease" && test "$$OUTPUT/bin/grease" -ef "$$OUTPUT/bin/ysh"
	test -z "$$(find "$$OUTPUT" ! -type d ! -type f -print -quit)"
	test "$$(find "$$OUTPUT" -type f -printf x | wc -c)" -eq 7
	test "$$(find "$$OUTPUT" -type d -printf x | wc -c)" -eq 4
	cd "$$OUTPUT" && sha256sum bin/grease bin/ysh licenses/DMD.txt licenses/Oils.txt licenses/Phobos.txt receipts/build.tsv | cmp - SHA256SUMS
	cd "$$OUTPUT" && printf 'schema\tgrease-linux-d-v1\nplatform\tlinux-x86_64\ntoolchain\tick\ngrease_revision\t%s\noils_revision\t%s\nick_revision\t%s\ndruntime_revision\t%s\nphobos_revision\t%s\nruntime_sha256\t%s\n' \
		'$(grease_revision)' '$(oils_revision)' '$(ICK_REVISION)' '$(DRUNTIME_REVISION)' '$(PHOBOS_REVISION)' \
		"$$(sha256sum < bin/grease | cut -d ' ' -f 1)" | cmp - receipts/build.tsv
