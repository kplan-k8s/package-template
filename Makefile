# Makefile for a KPlan package library: one directory per package (with its kplan.yaml of kind
# KPlanPackage), at any depth, e.g. media/navidrome/; test instances in apps/. Each package is
# published on its own, as <registry>/<category>/<name>:<version>, or <registry>/<name>:<version>
# without a category. Targets of the kplan wrapper: check, build, push.

# Local settings of the kplan wrapper, if any; public defaults otherwise.
KPLAN_SETTINGS ?= $(firstword $(wildcard ../kplan-settings.mk ../../kplan-settings.mk))
-include $(patsubst %kplan-settings.mk,%kplan-local.mk,$(KPLAN_SETTINGS)) $(KPLAN_SETTINGS)
# OCI base of the kplan modules (`make push` of schema, engine, platform, ...); official releases
# are published by the repositories' workflows (`make publish` here).
CUSTOM_OCI ?=
# OCI base `make push` pushes packages to: $(PACKAGE_OCI)/<category>/<name>, or
# $(PACKAGE_OCI)/<name> without a category.
PACKAGE_OCI ?= $(if $(CUSTOM_OCI),$(patsubst %/,%,$(patsubst oci://%,%,$(CUSTOM_OCI)))/packages)

# KCL edition of the kcl.mod `make build` writes for each package
KCL_EDITION ?= v0.13.1
# kplan: the one built in the kplan wrapper's cli/, else the installed one.
KPLAN_CLI ?= $(firstword $(wildcard $(dir $(KPLAN_SETTINGS))cli/bin/kplan) kplan)
# the oldest kplan the targets work with
KPLAN_CLI_MIN := 0.12.2
BUILDDIR  ?= build

# the packages: directories with a kplan.yaml of kind KPlanPackage, at any depth, except in apps/,
# $(BUILDDIR)/ and hidden directories. A package is named by its directory (media/navidrome/ is
# the package navidrome) and identified by <category>/<name>, or <name> without a category in its
# kplan.yaml: its repository path below the registry and the prefix of its git tags
# <id>/<version>. It is built into $(BUILDDIR)/<directory>.
PKG_DIRS  := $(sort $(patsubst ./%/kplan.yaml,%,$(filter-out ./kplan.yaml,$(shell find . \( -path ./apps -o -path './$(BUILDDIR)' -o -path './.*' \) -prune -o -name kplan.yaml -exec grep -l '^kind: KPlanPackage' {} + 2>/dev/null))))
# shell: the identity id (and name n, category c) of the package in directory $$d
ID_OF_D   := n=$${d\#\#*/}; c=$$(sed -n 's/^category: *//p' "$$d/kplan.yaml"); id=$${c:+$$c/}$$n
PACKAGES  := $(shell for d in $(PKG_DIRS); do $(ID_OF_D); echo "$$id"; done)
# the package to work on: P=<directory>, P=<name>, or P=<category>/<name> where names repeat, in
# directory D with identity ID; check, build and push work on all without
P         ?=
D         := $(if $(P),$(shell for d in $(PKG_DIRS); do $(ID_OF_D); if [ "$$d" = '$(patsubst %/,%,$(P))' ] || [ "$$id" = '$(P)' ] || [ "$$n" = '$(P)' ]; then echo "$$d"; fi; done))
ID        := $(if $(D),$(shell d='$(firstword $(D))'; $(ID_OF_D); echo "$$id"))
SELECTED  := $(if $(P),$(or $(D),$(P)),$(PKG_DIRS))
# test instances: the directories in apps/ with a main.k, at any depth, that kplan can render:
# their nearest kplan.yaml (in the directory or above, up to apps/) is an application spec, and it
# or one above names a package. Not instances: KCL modules with a manifest of their own (kind
# KPlanEngine, ...), or shared code below a spec without a package (a base).
INSTANCES := $(sort $(shell for d in $$(find apps -name main.k -exec dirname {} \; 2>/dev/null); do \
	s=$$d; while :; do \
		if [ -f "$$s/kplan.yaml" ]; then \
			grep -qs '^kind: KPlan$$' "$$s/kplan.yaml" || break; \
			if grep -qsE '^[[:space:]]+package:' "$$s/kplan.yaml"; then echo "$$d"; break; fi; \
		fi; \
		[ "$$s" = apps ] && break; s=$$(dirname "$$s"); \
	done; done))

# version of the package in directory $(1), from its kplan.yaml
version_of = $(shell sed -n 's/^version: *//p' $(1)/kplan.yaml 2>/dev/null)
# fails unless P names exactly one package
NEED_P     = @test -n '$(D)' || { echo "P=<name> of a package is missing or unknown: $(PACKAGES)"; exit 1; }; \
	test '$(words $(D))' = 1 || { echo "P=$(P) names several packages: give P=<category>/<name>"; exit 1; }

.PHONY: help check check-changed packages instances tests build push upgrade version release publish changed raised dir id version-of clean kplan-version

help:
	@echo "  check   [P=<name>]           check the packages, render the test instances in apps/ (kplan run), run the packages' tests (kplan package-test)"
	@echo "  check-changed BASE=<ref>     check only the packages changed since BASE (all if a shared file changed): for pull requests"
	@echo "  upgrade                      the latest platform for the test instances (packages keep their schema version)"
	@echo "  version P=<name> [V=x.y.z]   set the version: V, else from the image tag of the package (a fourth number for a package fix)"
	@echo "  release P=<name>             commit the version, tag it <id>/<version> and push: the workflow publishes it"
	@echo "  build   [P=<name>]           copy the packages to $(BUILDDIR)/<directory>/"
	@echo "  push    [P=<name>]           push the built packages to $(or $(PACKAGE_OCI),<CUSTOM_OCI>/packages)/<id>"
	@echo "  publish P=<name> REGISTRY=<base>  build and push to <base>/<id> (workflows)"
	@echo
	@echo "  <id> is <category>/<name>, or <name> without a category; P= also takes a package's directory"
	@echo "packages: $(PACKAGES)"

check: packages instances tests

# For pull requests and pushes: checks only what a change since BASE (a git ref) touches. A file
# in a package's directory, or in the directory of one of its test instances, checks that package
# (check P=...); documentation (*.md, LICENSE), renovate.json and the workflows (.github/,
# .gitea/) render nothing, only the packages' structure is checked (make packages); any other
# file (apps/kplan.yaml, the Makefile, a removed package, ...) checks everything. A workflow
# change thus runs the workflow without rendering every instance; a full check is `make check`
# (the check workflow started by hand).
check-changed:
	@test -n '$(BASE)' || { echo "BASE=<git ref> is missing"; exit 1; }
	@files=$$(git diff --name-only '$(BASE)...HEAD') || exit 1; \
	top=$$(pwd); all=; ids=; \
	for f in $$files; do \
		hit=; \
		for d in $(PKG_DIRS); do case "$$f" in "$$d"/*) $(ID_OF_D); ids="$$ids $$id"; hit=1;; esac; done; \
		[ -z "$$hit" ] || continue; \
		case "$$f" in *.md|LICENSE|renovate.json|.github/*|.gitea/*) continue;; esac; \
		for i in $(INSTANCES); do case "$$f" in "$$i"/*) \
			$(PKG_OF_I); d=$${p#"$$top"/}; \
			if [ -n "$$p" ] && [ "$$d" != "$$p" ]; then $(ID_OF_D); ids="$$ids $$id"; hit=1; fi;; \
		esac; done; \
		[ -n "$$hit" ] || { echo "$$f: not part of one package, checking all"; all=1; break; }; \
	done; \
	if [ -n "$$all" ]; then $(MAKE) --no-print-directory check; \
	elif [ -z "$$ids" ]; then echo "no package changed since $(BASE)"; $(MAKE) --no-print-directory packages; \
	else for id in $$(printf '%s\n' $$ids | sort -u); do \
		echo "== $$id"; $(MAKE) --no-print-directory check P="$$id" || exit 1; done; fi

# Package identities are unique; names are as their directories, which are KCL identifiers
# (imported as packages.<name>: '_', not '-'); categories are one or more path components of an
# OCI repository name. A package has no kcl.mod: kplan run gives the test instances one
# with the dependencies of their platform, make build writes the published one. A package is
# compiled by the renders of its test instances; one without is reported.
packages:
	@dups=$$(printf '%s\n' $(PACKAGES) | sort | uniq -d); \
	if [ -n "$$dups" ]; then echo "packages with the same name and category in different directories: $$dups"; exit 1; fi
	@for d in $(SELECTED); do \
		test -f "$$d/kplan.yaml" || { echo "$$d is no package"; exit 1; }; \
		$(ID_OF_D); \
		printf '%s\n' "$$n" | grep -qE '^[a-z_][a-z0-9_]{0,62}$$' || { \
			echo "$$d: the package's directory is its name, imported as packages.$$n: lowercase letters, digits and '_' (e.g. uptime_kuma)"; exit 1; }; \
		name=$$(sed -n 's/^name: *//p' "$$d/kplan.yaml"); \
		if [ -n "$$name" ] && [ "$$name" != "$$n" ]; then echo "$$d/kplan.yaml: name $$name, but the directory is $$n"; exit 1; fi; \
		if [ -n "$$c" ] && ! printf '%s\n' "$$c" | grep -qE '^[a-z0-9]+([._-][a-z0-9]+)*(/[a-z0-9]+([._-][a-z0-9]+)*)*$$'; then \
			echo "$$d/kplan.yaml: category $$c: path elements of lowercase letters and digits, separated by '.', '_' or '-'"; exit 1; fi; \
		if [ -f "$$d/kcl.mod" ]; then \
			echo "$$d/kcl.mod: a package has no kcl.mod (kplan run and make build write the ones needed): delete it"; exit 1; fi; \
	done
	@tested=$$(for d in $(INSTANCES); do \
		s=$$d; while :; do \
			if grep -qsE '^[[:space:]]+package:' "$$s/kplan.yaml"; then \
				u=$$(sed -n 's/^[[:space:]]*package:.*type: *path.*url: *\([^ ,}]*\).*/\1/p' "$$s/kplan.yaml"); \
				[ -n "$$u" ] && (cd "$$s/$$u" 2>/dev/null && pwd); break; \
			fi; \
			[ "$$s" = apps ] && break; s=$$(dirname "$$s"); \
		done; done); \
	for d in $(SELECTED); do \
		case " $$(echo $$tested) " in *" $$(cd "$$d" && pwd) "*) ;; *) $(ID_OF_D); echo "$$id: no test instance in apps/, not compiled";; esac; \
	done

# shell: the directory (absolute) of the package the test instance in $$i takes from this
# library, by its nearest spec naming a package with a path source; empty for none
PKG_OF_I = s=$$i; p=; while :; do \
		if grep -qsE '^[[:space:]]+package:' "$$s/kplan.yaml"; then \
			u=$$(sed -n 's/^[[:space:]]*package:.*type: *path.*url: *\([^ ,}]*\).*/\1/p' "$$s/kplan.yaml"); \
			[ -z "$$u" ] || p=$$(cd "$$s/$$u" 2>/dev/null && pwd); break; \
		fi; \
		[ "$$s" = apps ] && break; s=$$(dirname "$$s"); \
	done

# Renders the test instances with kplan run: from their spec (a lock file is optional),
# compiling the package they test. With P, only the instances of that package.
instances: kplan-version
	@sel=" "; for d in $(SELECTED); do sel="$$sel$$(cd "$$d" && pwd) "; done; \
	for i in $(INSTANCES); do \
		if [ -n '$(P)' ]; then $(PKG_OF_I); case "$$sel" in *" $$p "*) ;; *) continue;; esac; fi; \
		echo "$(KPLAN_CLI) run $$i"; $(KPLAN_CLI) run "$$i" >/dev/null || exit 1; \
	done

# Runs the tests (*_test.k) of each package with kplan package-test, with the modules of its
# first test instance; a package with tests needs one.
tests: kplan-version
	@for d in $(SELECTED); do \
		[ -n "$$(find "$$d" -name '*_test.k' | head -n 1)" ] || continue; \
		$(ID_OF_D); pd=$$(cd "$$d" && pwd); inst=; \
		for i in $(INSTANCES); do \
			s=$$i; while :; do \
				if grep -qsE '^[[:space:]]+package:' "$$s/kplan.yaml"; then \
					u=$$(sed -n 's/^[[:space:]]*package:.*type: *path.*url: *\([^ ,}]*\).*/\1/p' "$$s/kplan.yaml"); \
					if [ -n "$$u" ] && [ "$$(cd "$$s/$$u" 2>/dev/null && pwd)" = "$$pd" ]; then inst=$$i; fi; \
					break; \
				fi; \
				[ "$$s" = apps ] && break; s=$$(dirname "$$s"); \
			done; \
			[ -n "$$inst" ] && break; \
		done; \
		if [ -z "$$inst" ]; then echo "$$id: has tests, but no test instance in apps/ to run them with"; exit 1; fi; \
		echo "$(KPLAN_CLI) package-test $$inst"; $(KPLAN_CLI) package-test "$$inst" || exit 1; \
	done

# A package is published with everything in its directory, except its tests; built into
# $(BUILDDIR)/<directory>, with a kcl.mod of its name and version and no dependencies: renders do
# not use them, kplan writes the kcl.mod files of the modules it renders with.
build:
	@for d in $(SELECTED); do \
		test -f "$$d/kplan.yaml" || { echo "$$d is no package: $(PACKAGES)"; exit 1; }; \
		$(ID_OF_D); v=$$(sed -n 's/^version: *//p' "$$d/kplan.yaml"); \
		b="$(BUILDDIR)/$$d"; \
		rm -rf "$$b" && mkdir -p "$$(dirname "$$b")" && cp -R "$$d" "$$b" || exit 1; \
		find "$$b" -name '*_test.k' -delete; \
		printf '[package]\nname = "%s"\nedition = "%s"\nversion = "%s"\n' "$$n" '$(KCL_EDITION)' "$$v" > "$$b/kcl.mod"; \
		rm -f "$$b/kcl.mod.lock" && touch "$$b/kcl.mod.lock"; \
		echo "Built $$id $$v"; \
	done

# Pushes the built packages with kplan (credentials from the Docker config file).
push: kplan-version
	@test -n '$(PACKAGE_OCI)' || { echo "PACKAGE_OCI (default: <CUSTOM_OCI>/packages) is not set: where to push the packages"; exit 1; }
	@for d in $(SELECTED); do \
		$(ID_OF_D); \
		test -f "$(BUILDDIR)/$$d/kcl.mod" || { echo "package $$id is not built ($(BUILDDIR)/$$d/kcl.mod is missing): run 'make build' first"; exit 1; }; \
		$(KPLAN_CLI) push "$(BUILDDIR)/$$d" "$(PACKAGE_OCI)/$$id" || exit 1; \
	done

# Sets the version of package P: V, else from the tag of its image: the one distinct `tag =
# "..."` in its *.k files (not the tests; also within a line, `{ repository = ..., tag = ...
# }`), or, with several, the one on a line marked `# kplan:version`. The version is the tag's
# number (numbers and dots), after an optional prefix of letters ("v", "release-") and before an
# optional suffix after '-', '_' or '+' ("-apache"): 33.0.10-apache is 33.0.10. Pre-releases
# (alpha, beta, rc, ...) and other tags need V. If git tags <id>/<version> or <id>/<version>.<n>
# exist (a change of the package alone, or a new image of the same version), the highest <n> plus
# one, e.g. 34.0.7.2 after 34.0.7.1; a new image tag starts again without a number.
version:
	$(NEED_P)
	@new='$(V)'; \
	if [ -z "$$new" ]; then \
		tagre='(^|[^[:alnum:]_])tag[[:space:]]*=[[:space:]]*"[^"]*"'; \
		tags=$$(grep -rhE --include='*.k' --exclude='*_test.k' 'kplan:version' '$(D)' | grep -oE "$$tagre" | sed 's/.*"\(.*\)"/\1/' | sort -u); \
		[ -n "$$tags" ] || tags=$$(grep -rhoE --include='*.k' --exclude='*_test.k' "$$tagre" '$(D)' | sed 's/.*"\(.*\)"/\1/' | sort -u); \
		if [ "$$(printf '%s\n' "$$tags" | grep -c .)" != 1 ]; then echo "$(ID): no single image tag ($$(echo $$tags)): mark one with '# kplan:version' or give the version, V=<version>"; exit 1; fi; \
		new=$$(printf '%s\n' "$$tags" | sed -nE 's/^([A-Za-z]+[-_]?)?([0-9]+(\.[0-9]+)*)([-_+].*)?$$/\2/p'); \
		if [ -z "$$new" ] || printf '%s\n' "$$tags" | grep -qiE '(^|[^a-z])(alpha|beta|rc|pre|preview|dev|snapshot|nightly|canary|edge)([^a-z]|$$)'; then \
			echo "$(ID): image tag $$tags is no release version: give the version, V=<version>"; exit 1; fi; \
		last=$$(for t in $$(git tag -l "$(ID)/$$new.*"); do s=$${t#"$(ID)/$$new."}; case "$$s" in ''|*[!0-9]*) ;; *) echo "$$s";; esac; done | sort -n | tail -n 1); \
		if [ -n "$$last" ]; then new="$$new.$$((last + 1))"; \
		elif git rev-parse -q --verify "refs/tags/$(ID)/$$new" >/dev/null; then new="$$new.1"; fi; \
	fi; \
	sed -i.bak "s/^version:.*/version: $$new/" '$(D)/kplan.yaml' && rm '$(D)/kplan.yaml.bak'; \
	echo "$(ID): version $$new"

# Moves the test instances' platform (apps/kplan.yaml) to the latest published one, with
# kplan versions update. Packages keep their schema version: it is the oldest they are
# written for, and platforms render them with any compatible newer schema. Raise it by hand when
# a package needs something newer, and give the package a new version (`make version`). Instance
# specs pinning a platform of their own are left alone. Versions are looked up as kplan does,
# also in CUSTOM_OCI.
upgrade: kplan-version
	@oci='$(CUSTOM_OCI)'; set -- $${oci:+--oci "$$oci"}; \
	if [ -f apps/kplan.yaml ]; then \
		p=$$($(KPLAN_CLI) versions update -n "$$@" apps | sed -n 's/^apps[[:space:]].*platform [^ ]* -> \([^ ]*\).*/\1/p'); \
		if [ -n "$$p" ]; then \
			sed -i.bak "/^[[:space:]]*platform:/s/version: *[^ ,}]*/version: $$p/" apps/kplan.yaml && rm apps/kplan.yaml.bak && echo "apps: platform $$p"; \
		else echo "apps: platform current"; fi; \
	fi

# Commits the version of package P, tags the commit <id>/<version> and pushes both: the tag
# starts the workflow publishing the package.
release:
	$(NEED_P)
	@v='$(call version_of,$(D))'; \
	if git rev-parse -q --verify "refs/tags/$(ID)/$$v" >/dev/null; then echo "tag $(ID)/$$v exists: set a new version with 'make version P=$(P)' first"; exit 1; fi; \
	{ git diff --quiet HEAD -- '$(D)/kplan.yaml' || git commit -m "$(ID) $$v" -- '$(D)/kplan.yaml'; } && \
	git tag -a -m "$(ID) $$v" "$(ID)/$$v" && \
	git push --follow-tags && \
	echo "Released $(ID) $$v: the repository's workflow publishes it"

# Publishes package P to REGISTRY, as <REGISTRY>/<id>; for the workflows, which have checked the
# packages and log in to the registry. Pushes with kplan (credentials from the Docker config
# file), as push does. A version is published once: its git tag <id>/<version>
# exists only once (a release tag, or the one the release label workflow creates, see raised).
publish: kplan-version
	$(NEED_P)
	@test -n '$(REGISTRY)' || { echo "REGISTRY=<base> is missing: where to publish $(ID)"; exit 1; }
	@$(MAKE) --no-print-directory build P='$(D)'
	$(KPLAN_CLI) push '$(BUILDDIR)/$(D)' '$(REGISTRY)/$(ID)'

# The packages (identities) changed since BASE (a git ref), e.g. in a pull request.
changed:
	@test -n '$(BASE)' || { echo "BASE=<git ref> is missing"; exit 1; }
	@files=$$(git diff --name-only '$(BASE)...HEAD') || exit 1; \
	printf '%s\n' "$$files" | while read -r f; do \
		for d in $(PKG_DIRS); do case "$$f" in "$$d"/*) $(ID_OF_D); echo "$$id";; esac; done; \
	done | sort -u

# The packages (identities) whose version changed since BASE (a git ref), e.g. in a merged pull
# request. Fails if one of these versions has its tag <id>/<version> already on another commit:
# it is released, and is not published again. A tag on HEAD itself was created by an earlier run
# publishing this commit: that package is left out, so that a re-run of a failed publish job
# publishes only the rest.
raised:
	@test -n '$(BASE)' || { echo "BASE=<git ref> is missing"; exit 1; }
	@for d in $(PKG_DIRS); do \
		if git diff '$(BASE)' HEAD -- "$$d/kplan.yaml" | grep -q '^+version:'; then \
			$(ID_OF_D); v=$$(sed -n 's/^version: *//p' "$$d/kplan.yaml"); \
			if t=$$(git rev-parse -q --verify "refs/tags/$$id/$$v^{commit}"); then \
				if [ "$$t" = "$$(git rev-parse HEAD)" ]; then echo "$$id $$v is published already from this commit (tag $$id/$$v)" >&2; continue; fi; \
				echo "$$id $$v is released already (tag $$id/$$v): not published again" >&2; exit 1; \
			fi; \
			echo "$$id"; \
		fi; \
	done

# For the workflows: the directory, the identity and the version of package P.
dir:
	$(NEED_P)
	@echo '$(D)'

id:
	$(NEED_P)
	@echo '$(ID)'

version-of:
	$(NEED_P)
	@echo '$(call version_of,$(D))'

clean:
	rm -rf $(BUILDDIR)

# Fails if kplan is older than KPLAN_CLI_MIN; development builds (no release number) pass.
kplan-version:
	@v=$$($(KPLAN_CLI) --version 2>/dev/null | sed -n 's/^kplan version v\{0,1\}\([0-9][0-9.]*\)$$/\1/p'); \
	[ -z "$$v" ] || printf '%s\n%s\n' '$(KPLAN_CLI_MIN)' "$$v" | sort -V -C || \
		{ echo "kplan $$v is too old: $(KPLAN_CLI_MIN) or newer is needed"; exit 1; }
