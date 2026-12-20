.PHONY: test cli
test:
	swift test
cli:
	swift build -c release --product mdiff
