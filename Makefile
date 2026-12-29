SHELL := /bin/sh
.DEFAULT_GOAL := app
BLOOD ?= $(if $(wildcard $(HOME)/.blood/bin/blood),$(HOME)/.blood/bin/blood,blood)
BLOOD_SOURCES := $(wildcard src/*.blood) package.blood package.lock
LIBRARY := .build/native/libRektileBlood.a
HEADER := .build/native/Rektile.h
DEBUG_LIBRARY := .build/native/debug/libRektileBlood.a
DEBUG_CLI := .build/rektile-debug
CLI := .build/rektile
SWIFT_PATHS := Mac Tests Package.swift scripts/icon.swift Benchmarks/*.swift Benchmarks/Comparison/*.swift
SWIFT_NATIVE := ./scripts/swift-native.sh

.PHONY: bench-host bench-ax bench-ui bench-navigation setup check engine native cli app debug install run preview test test-ax test-navigation test-local test-ui test-install test-release stress bench lint format verify snapshots previews zip release clean

setup:
	./scripts/setup.sh
	$(MAKE) fetch-locked

.PHONY: fetch-locked
fetch-locked:
	@before=$$(cksum package.lock) && $(BLOOD) pkg fetch && test "$$before" = "$$(cksum package.lock)"
	$(BLOOD) pkg fetch --frozen

check:
	$(BLOOD) check
	$(BLOOD) lint

engine: check
	$(BLOOD) test

$(LIBRARY): $(BLOOD_SOURCES)
	mkdir -p .build/native
	$(BLOOD) build rektile --emit staticlib --emit-header $(HEADER) -o $@

$(HEADER): $(LIBRARY)
	@test -s $@ || $(BLOOD) build rektile --emit staticlib --emit-header $@ -o $(LIBRARY)

$(DEBUG_LIBRARY): $(HEADER) $(BLOOD_SOURCES)
	mkdir -p .build/native/debug
	$(BLOOD) build rektile --dev --emit staticlib --emit-header .build/native/debug/Rektile.h -o $@
	cmp .build/native/debug/Rektile.h $(HEADER)

native: $(HEADER) $(DEBUG_LIBRARY)

$(CLI): $(BLOOD_SOURCES)
	mkdir -p .build
	$(BLOOD) build rektile.main -o $@

$(DEBUG_CLI): $(BLOOD_SOURCES)
	mkdir -p .build
	$(BLOOD) build rektile.main --dev -o $@

cli: $(CLI)

.build/Rektile.icns: scripts/icon.swift
	swift scripts/icon.swift .build/Rektile.iconset
	iconutil --convert icns .build/Rektile.iconset --output $@

app: $(HEADER) cli .build/Rektile.icns
	$(SWIFT_NATIVE) release build -c release
	./scripts/bundle.sh release "$$(swift build --show-bin-path -c release)/Rektile"

debug: native $(DEBUG_CLI) .build/Rektile.icns
	$(SWIFT_NATIVE) debug build -c debug
	./scripts/bundle.sh debug "$$(swift build --show-bin-path -c debug)/Rektile"

install: app
	./scripts/install-local.sh

run: install
	open "$(HOME)/Applications/Rektile.app"

preview: app
	open -n dist/Rektile.app --args --preview

test: engine native cli
	REKTILE_UI_TEST=1 $(SWIFT_NATIVE) debug test

test-release: $(HEADER) cli
	REKTILE_UI_TEST=1 $(SWIFT_NATIVE) release test -c release -Xswiftc -DREKTILE_TEST_BUILD

test-ui: native cli
	REKTILE_UI_TEST=1 $(SWIFT_NATIVE) debug test --filter QuickPanelTests

test-install: app
	./scripts/test-install.sh

.build/fixture: Tests/Fixture.swift
	mkdir -p .build
	swiftc -parse-as-library -swift-version 6 -warnings-as-errors $< -o $@

test-ax: native cli .build/fixture
	REKTILE_AX_TEST=1 REKTILE_FIXTURE="$(CURDIR)/.build/fixture" $(SWIFT_NATIVE) debug test --filter AccessibilityTests

# Opt in only on a Mac with the documented three-mode navigation profile.
test-navigation: native cli .build/fixture
	REKTILE_VERIFY_NAVIGATION=1 REKTILE_CHECK_PERSONAL=1 REKTILE_AX_TEST=1 REKTILE_FIXTURE="$(CURDIR)/.build/fixture" $(SWIFT_NATIVE) debug test --no-parallel --filter 'NavigationTests|localProfileReplay|personalWorkspaceTransfers|twoApplicationTransfers|nativeModeShortcuts'

bench-navigation:
	python3 -B Benchmarks/navigation.py

.PHONY: bench-comparison test-benchmarks
bench-comparison:
	python3 -B Benchmarks/Comparison/build.py
	python3 -Bu Benchmarks/Comparison/run.py .build/compare/results
	python3 -B Benchmarks/Comparison/report.py .build/compare/results --out .build/compare/tables

test-benchmarks:
	python3 -B -m unittest discover -s Benchmarks -p 'test_*.py'

# Explicit local verification. The AX suite can only enumerate its own fixture PID.
LOCAL_TEST_ENV := REKTILE_UI_TEST=1 REKTILE_AX_TEST=1 REKTILE_FIXTURE="$(CURDIR)/.build/fixture" REKTILE_INTERACTION_BENCH=1

test-local: engine native cli .build/fixture
	$(LOCAL_TEST_ENV) $(SWIFT_NATIVE) debug test -c debug --no-parallel
	$(LOCAL_TEST_ENV) $(SWIFT_NATIVE) release test -c release --no-parallel -Xswiftc -DREKTILE_TEST_BUILD

stress:
	$(BLOOD) test --seeds 1024 --release

bench:
	$(BLOOD) bench --samples 15

bench-ui: $(HEADER) cli
	REKTILE_INTERACTION_BENCH=1 $(SWIFT_NATIVE) release test -c release -Xswiftc -DREKTILE_TEST_BUILD --filter InteractionBenchmarks

bench-host:
	./Benchmarks/build.sh

bench-ax: bench-host
	./Benchmarks/run.sh

lint: check
	xcrun swift-format lint --strict --recursive $(SWIFT_PATHS)
	plutil -lint Resources/Info.plist
	git diff --check

format:
	xcrun swift-format format --in-place --recursive $(SWIFT_PATHS)

verify: lint test stress app debug
	./scripts/check-bundle.sh dist/Rektile.app
	./scripts/check-bundle.sh 'dist/Rektile Debug.app' app.rektile.mac.debug

snapshots: native
	$(SWIFT_NATIVE) debug build
	"$$(swift build --show-bin-path)/Rektile" --snapshot .build/previews

# Redraw the README images. Needs img2webp and cwebp from Homebrew's webp.
previews: native
	$(SWIFT_NATIVE) debug build
	mkdir -p .build/showcase
	"$$(swift build --show-bin-path)/Rektile" --showcase .build/showcase
	for theme in light dark; do \
		(cd .build/showcase/demo-$$theme && img2webp -loop 0 -lossy -q 90 -m 6 $$(cat frames) \
			-o ../../../docs/previews/demo-$$theme.webp) || exit 1; \
	done
	for image in .build/showcase/*.png; do \
		cwebp -quiet -q 90 -m 6 "$$image" -o "docs/previews/$$(basename "$$image" .png).webp" || exit 1; \
	done

zip: app
	./scripts/archive.sh

release: verify test-install
	./scripts/archive.sh --dmg

clean:
	rm -rf .build dist
