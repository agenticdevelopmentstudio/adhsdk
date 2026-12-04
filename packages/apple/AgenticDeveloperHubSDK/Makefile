PROJECT := AgenticDeveloperHubSDK.xcodeproj
SCHEME ?= AgenticDeveloperHubSDKAll
CONFIGURATION ?= Debug
DESTINATION ?= platform=macOS,arch=arm64
DERIVED_DATA := $(HOME)/Library/Developer/Xcode/DerivedData/AgenticDeveloperHubSDK-managed

# SwiftLintPlugin 0.65.0, the SPM build-tool plugin CodeEditTextView and
# CodeEditSourceEditor pull in, declares an `Output` directory it never
# creates, so after a clean lint ("Found 0 violations") every build reports
# "The following build commands failed: Running SwiftLint for CodeEditTextView"
# while still exiting 0. The plugin's own opt-out makes it emit no command.
# Our linting is untouched: each target lints in its own run-script phase with
# the Homebrew `swiftlint`, which never reads this. Temporal's ./install does
# the same.
export DISABLE_SWIFTLINT := 1

XCODEBUILD := xcodebuild \
	-project $(PROJECT) \
	-scheme $(SCHEME) \
	-configuration $(CONFIGURATION) \
	-destination '$(DESTINATION)' \
	-derivedDataPath $(DERIVED_DATA)

.PHONY: build test clean print-derived-data

build:
	$(XCODEBUILD) build

test:
	$(XCODEBUILD) test

clean:
	$(XCODEBUILD) clean
	rm -rf $(DERIVED_DATA)

print-derived-data:
	@echo $(DERIVED_DATA)
