.PHONY: build test app run install icon release clean

# Redraws Resources/AppIcon.icns from scripts/make-icon.swift (and build/icon-preview.png).
icon:
	swift scripts/make-icon.swift --preview

build:
	swift build

test:
	swift test

app:
	./scripts/build-app.sh

run: app
	-pkill -x DeskState
	open build/DeskState.app

install: app
	-pkill -x DeskState
	rm -rf /Applications/DeskState.app
	cp -R build/DeskState.app /Applications/
	open /Applications/DeskState.app

# Universal app, zip and disk image in dist/. See scripts/release.sh for signing and notarizing.
release: test
	./scripts/release.sh

clean:
	rm -rf .build build dist
