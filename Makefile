SHELL := /bin/sh
.DEFAULT_GOAL := app
BLOOD ?= $(if $(wildcard $(HOME)/.blood/bin/blood),$(HOME)/.blood/bin/blood,blood)
BLOOD_SOURCES := $(wildcard src/*.blood) package.blood package.lock
LIBRARY := .build/native/libRaktileBlood.a
HEADER := .build/native/Raktile.h
DEBUG_LIBRARY := .build/native/debug/libRaktileBlood.a
DEBUG_CLI := .build/raktile-debug
CLI := .build/raktile
SWIFT_PATHS := Mac Tests Package.swift scripts/icon.swift Benchmarks/*.swift
SWIFT_NATIVE := ./scripts/swift-native.sh

.PHONY: bench-host bench-ax bench-ui bench-navigation setup check engine native cli app debug install run preview test test-ax test-navigation test-local test-ui test-install test-release stress bench lint format verify snapshots zip release clean

setup:
	./scripts/setup.sh
	$(BLOOD) pkg fetch --frozen

check:
	$(BLOOD) check
	$(BLOOD) lint

engine: check
	$(BLOOD) test

$(LIBRARY): $(BLOOD_SOURCES)
	mkdir -p .build/native
	$(BLOOD) build raktile --emit staticlib --emit-header $(HEADER) -o $@

$(HEADER): $(LIBRARY)
	@test -s $@ || $(BLOOD) build raktile --emit staticlib --emit-header $@ -o $(LIBRARY)

$(DEBUG_LIBRARY): $(HEADER) $(BLOOD_SOURCES)
	mkdir -p .build/native/debug
	$(BLOOD) build raktile --dev --emit staticlib --emit-header .build/native/debug/Raktile.h -o $@
	cmp .build/native/debug/Raktile.h $(HEADER)

native: $(HEADER) $(DEBUG_LIBRARY)

$(CLI): $(BLOOD_SOURCES)
	mkdir -p .build
	$(BLOOD) build raktile.main -o $@

$(DEBUG_CLI): $(BLOOD_SOURCES)
	mkdir -p .build
	$(BLOOD) build raktile.main --dev -o $@

cli: $(CLI)

.build/Raktile.icns: scripts/icon.swift
	swift scripts/icon.swift .build/Raktile.iconset
	iconutil --convert icns .build/Raktile.iconset --output $@

app: $(HEADER) cli .build/Raktile.icns
	$(SWIFT_NATIVE) release build -c release
	./scripts/bundle.sh release "$$(swift build --show-bin-path -c release)/Raktile"

debug: native $(DEBUG_CLI) .build/Raktile.icns
	$(SWIFT_NATIVE) debug build -c debug
	./scripts/bundle.sh debug "$$(swift build --show-bin-path -c debug)/Raktile"

install: app
	./scripts/install-local.sh

run: install
	open "$(HOME)/Applications/Raktile.app"

preview: app
	open -n dist/Raktile.app --args --preview

test: engine native cli
	RAKTILE_UI_TEST=1 $(SWIFT_NATIVE) debug test

test-release: $(HEADER) cli
	RAKTILE_UI_TEST=1 $(SWIFT_NATIVE) release test -c release -Xswiftc -DRAKTILE_TEST_BUILD

test-ui: native cli
	RAKTILE_UI_TEST=1 $(SWIFT_NATIVE) debug test --filter QuickPanelTests

test-install: app
	./scripts/test-install.sh

.build/fixture: Tests/Fixture.swift
	mkdir -p .build
	swiftc -parse-as-library -swift-version 6 -warnings-as-errors $< -o $@

test-ax: native cli .build/fixture
	RAKTILE_AX_TEST=1 RAKTILE_FIXTURE="$(CURDIR)/.build/fixture" $(SWIFT_NATIVE) debug test --filter AccessibilityTests

# Opt in only on a Mac with the documented three-mode navigation profile.
test-navigation: native cli .build/fixture
	RAKTILE_VERIFY_NAVIGATION=1 RAKTILE_CHECK_PERSONAL=1 RAKTILE_AX_TEST=1 RAKTILE_FIXTURE="$(CURDIR)/.build/fixture" $(SWIFT_NATIVE) debug test --no-parallel --filter 'NavigationTests|localProfileReplay|personalWorkspaceTransfers|twoApplicationTransfers|nativeModeShortcuts'

bench-navigation:
	python3 -B Benchmarks/navigation.py

# Explicit local verification. The AX suite can only enumerate its own fixture PID.
LOCAL_TEST_ENV := RAKTILE_UI_TEST=1 RAKTILE_AX_TEST=1 RAKTILE_FIXTURE="$(CURDIR)/.build/fixture" RAKTILE_INTERACTION_BENCH=1

test-local: engine native cli .build/fixture
	$(LOCAL_TEST_ENV) $(SWIFT_NATIVE) debug test -c debug --no-parallel
	$(LOCAL_TEST_ENV) $(SWIFT_NATIVE) release test -c release --no-parallel -Xswiftc -DRAKTILE_TEST_BUILD

stress:
	$(BLOOD) test --seeds 1024 --release

bench:
	$(BLOOD) bench --samples 15

bench-ui: $(HEADER) cli
	RAKTILE_INTERACTION_BENCH=1 $(SWIFT_NATIVE) release test -c release -Xswiftc -DRAKTILE_TEST_BUILD --filter InteractionBenchmarks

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
	./scripts/check-bundle.sh dist/Raktile.app
	./scripts/check-bundle.sh 'dist/Raktile Debug.app' app.raktile.mac.debug

snapshots: native
	$(SWIFT_NATIVE) debug build
	"$$(swift build --show-bin-path)/Raktile" --snapshot .build/previews

zip: app
	./scripts/archive.sh

release: verify test-install
	./scripts/archive.sh --dmg

clean:
	rm -rf .build dist
