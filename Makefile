.PHONY: test cli app install clean
APP_BUILD = build/Build/Products/Release/mDiff.app
INSTALL_DIR ?= /Applications
PREFIX_BIN ?= /usr/local/bin
LSREGISTER = /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

test:
	swift test

cli:
	swift build -c release --product mdiff

app: cli
	xcodegen generate --quiet
	xcodebuild -project mDiff.xcodeproj -scheme mDiff -configuration Release -derivedDataPath build -quiet build
	mkdir -p $(APP_BUILD)/Contents/Helpers
	cp "$$(swift build -c release --show-bin-path)/mdiff" $(APP_BUILD)/Contents/Helpers/mdiff
	codesign --force --deep --sign - $(APP_BUILD)

install: app
	pkill -x mDiff || true
	rm -rf $(INSTALL_DIR)/mDiff.app
	cp -R $(APP_BUILD) $(INSTALL_DIR)/mDiff.app
	$(LSREGISTER) -u $(CURDIR)/$(APP_BUILD) 2>/dev/null || true
	$(LSREGISTER) -f $(INSTALL_DIR)/mDiff.app
	@if [ "$$(readlink $(PREFIX_BIN)/mdiff)" != "$(INSTALL_DIR)/mDiff.app/Contents/Helpers/mdiff" ]; then \
		ln -sf $(INSTALL_DIR)/mDiff.app/Contents/Helpers/mdiff $(PREFIX_BIN)/mdiff 2>/dev/null || \
		echo "run: sudo ln -sf $(INSTALL_DIR)/mDiff.app/Contents/Helpers/mdiff $(PREFIX_BIN)/mdiff"; \
	fi
	@echo "installed: $(INSTALL_DIR)/mDiff.app (local build, ad-hoc signed)"

clean:
	rm -rf build .build mDiff.xcodeproj
