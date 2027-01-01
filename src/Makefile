all: update-version
	xcodebuild -project ShowyEdge.xcodeproj -configuration Release -target ShowyEdge SYMROOT="$(CURDIR)/build" $(XCODEBUILD_FLAGS)
	$(MAKE) codesign
	$(MAKE) -C .. clean-launch-services-database

test: update-version
	xcodebuild test -project ShowyEdge.xcodeproj -scheme ShowyEdge -destination 'platform=macOS' SYMROOT="$(CURDIR)/build" $(XCODEBUILD_FLAGS)

clean: purge-swift-package-manager-cache
	rm -f ShowyEdge.xcodeproj/project.pbxproj
	rm -rf build

.PHONY: update-version
update-version:
	/usr/bin/python3 ../scripts/update_version.py

codesign:
# Sparkle
	bash ../scripts/codesign.sh build/Release/ShowyEdge.app/Contents/Frameworks/Sparkle.framework/Versions/B/XPCServices/Installer.xpc
	bash ../scripts/codesign.sh build/Release/ShowyEdge.app/Contents/Frameworks/Sparkle.framework/Versions/B/XPCServices/Downloader.xpc "$(CURDIR)/org.sparkle-project.Downloader.entitlements"
	bash ../scripts/codesign.sh build/Release/ShowyEdge.app/Contents/Frameworks/Sparkle.framework/Versions/B/Autoupdate
	bash ../scripts/codesign.sh build/Release/ShowyEdge.app/Contents/Frameworks/Sparkle.framework/Versions/B/Updater.app
	bash ../scripts/codesign.sh build/Release/ShowyEdge.app/Contents/Frameworks/Sparkle.framework
# Swift runtime libraries embedded by Xcode
	set -e; for library in build/Release/ShowyEdge.app/Contents/Frameworks/libswift*.dylib; do \
		[ -f "$$library" ] || continue; \
		bash ../scripts/codesign.sh "$$library"; \
	done
# ShowyEdge
	bash ../scripts/codesign.sh build/Release/ShowyEdge.app "$(CURDIR)/ShowyEdge/ShowyEdge.entitlements"

purge-swift-package-manager-cache:
	rm -rf ~/Library/Developer/Xcode/DerivedData/ShowyEdge-*
	rm -rf ~/Library/Caches/org.swift.swiftpm/repositories/Sparkle-*

xcode: update-version
	open ShowyEdge.xcodeproj

run:
	open build/Release/ShowyEdge.app

swift-format:
	$(MAKE) -C .. swift-format

install:
	rsync -a --delete build/Release/ShowyEdge.app /Applications
