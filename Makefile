SHELL := /bin/sh
.DEFAULT_GOAL := app
BLOOD ?= $(if $(wildcard $(HOME)/.blood/bin/blood),$(HOME)/.blood/bin/blood,blood)
BLOOD_SOURCES := $(wildcard src/*.blood) package.blood
LIBRARY := .build/native/libRaktileBlood.a
HEADER := .build/native/Raktile.h
CLI := .build/raktile
SWIFT_PATHS := Mac Tests Package.swift scripts/icon.swift
SWIFT_FLAGS := -Xswiftc -warnings-as-errors

.PHONY: setup check engine native cli app run preview test test-ax stress bench lint format verify snapshots zip clean

setup:
	./scripts/setup.sh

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

native: $(HEADER)

$(CLI): $(BLOOD_SOURCES)
	mkdir -p .build
	$(BLOOD) build raktile.main -o $@

cli: $(CLI)

.build/Raktile.icns: scripts/icon.swift
	swift scripts/icon.swift .build/Raktile.iconset
	iconutil --convert icns .build/Raktile.iconset --output $@

app: native cli .build/Raktile.icns
	swift build -c release $(SWIFT_FLAGS)
	./scripts/bundle.sh "$$(swift build --show-bin-path -c release)/Raktile"

run: app
	open dist/Raktile.app

preview: app
	open -n dist/Raktile.app --args --preview

test: engine native cli
	swift test $(SWIFT_FLAGS)

.build/fixture: Tests/Fixture.swift
	mkdir -p .build
	swiftc -parse-as-library -swift-version 6 -warnings-as-errors $< -o $@

test-ax: native cli .build/fixture
	RAKTILE_AX_TEST=1 RAKTILE_FIXTURE="$(CURDIR)/.build/fixture" swift test $(SWIFT_FLAGS) --filter AccessibilityTests

stress:
	$(BLOOD) test --seeds 1024 --release

bench:
	$(BLOOD) bench --samples 15

lint: check
	xcrun swift-format lint --strict --recursive $(SWIFT_PATHS)
	plutil -lint Resources/Info.plist
	git diff --check

format:
	xcrun swift-format format --in-place --recursive $(SWIFT_PATHS)

verify: lint test stress app
	codesign --verify --deep --strict dist/Raktile.app
	dist/raktile check-config examples/config.json
	dist/raktile preview tall 3

snapshots: native
	swift build $(SWIFT_FLAGS)
	"$$(swift build --show-bin-path)/Raktile" --snapshot .build/previews

zip: app
	ditto -c -k --sequesterRsrc --keepParent dist/Raktile.app dist/Raktile-macOS-arm64.zip
	cd dist && shasum -a 256 Raktile-macOS-arm64.zip > SHA256SUMS

clean:
	rm -rf .build dist
