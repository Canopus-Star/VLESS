SHELL := /bin/bash
APP_NAME := VLESS代理
DIST_APP := dist/$(APP_NAME).app

.PHONY: app cli icon run install zip clean test

## Build universal .app into dist/
app:
	@./scripts/build.sh

## Install built app to /Applications (or ~/Applications)
install: app
	@./scripts/install.sh

## Install and launch
run: app
	@open "$(DIST_APP)"

## Build CLI helper only (for debugging / CI smoke test)
cli:
	@mkdir -p build
	@swiftc -O -swift-version 5 -target arm64-apple-macos14.0 \
		src/Models.swift src/Core.swift src/cli/main.swift -o build/vlcli

## Regenerate AppIcon.icns from src/icon.swift
icon:
	@mkdir -p build/AppIcon.iconset && rm -f build/AppIcon.iconset/*
	@swift src/icon.swift build/icon.png
	@for sz in 16 32 128 256 512; do \
		sips -z $$sz $$sz build/icon.png --out build/AppIcon.iconset/icon_$${sz}x$${sz}.png >/dev/null; \
		sips -z $$((sz*2)) $$((sz*2)) build/icon.png --out build/AppIcon.iconset/icon_$${sz}x$${sz}@2x.png >/dev/null; \
	done
	@iconutil -c icns build/AppIcon.iconset -o assets/AppIcon.icns
	@echo "updated assets/AppIcon.icns"

## Package a distributable zip
zip: app
	@ditto -c -k --sequesterRsrc --keepParent "$(DIST_APP)" "dist/$(APP_NAME)-macOS-universal.zip"
	@ls -lh "dist/$(APP_NAME)-macOS-universal.zip"

## Quick smoke test of the VLESS link parser (no network needed)
test: cli
	@./build/vlcli parse 'vless://00000000-0000-0000-0000-000000000000@example.com:443?encryption=none&security=tls&sni=example.com&fp=chrome&type=ws&host=example.com&path=%2Fws#Demo_Example' \
		| grep -q 'Demo_Example example.com 443' && echo "parser test passed"

clean:
	@rm -rf build dist
