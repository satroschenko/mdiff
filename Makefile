.PHONY: test cli app install clean
APP_BUILD = build/Build/Products/Release/mDiff.app
PREFIX_BIN ?= $(HOME)/.local/bin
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
	mkdir -p $(HOME)/Applications $(PREFIX_BIN)
	rm -rf $(HOME)/Applications/mDiff.app
	cp -R $(APP_BUILD) $(HOME)/Applications/mDiff.app
	$(LSREGISTER) -u $(CURDIR)/$(APP_BUILD) 2>/dev/null || true
	$(LSREGISTER) -f $(HOME)/Applications/mDiff.app
	ln -sf $(HOME)/Applications/mDiff.app/Contents/Helpers/mdiff $(PREFIX_BIN)/mdiff
	@echo "installed: $(HOME)/Applications/mDiff.app and $(PREFIX_BIN)/mdiff"
	@case ":$$PATH:" in *":$(PREFIX_BIN):"*) ;; *) echo "note: add $(PREFIX_BIN) to PATH";; esac

clean:
	rm -rf build .build mDiff.xcodeproj
