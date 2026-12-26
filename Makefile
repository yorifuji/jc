.PHONY: test check install

test install:
	@scripts/build.sh $@

check:
	xcrun swift-format lint --strict --recursive Core CoreTests Dispatcher JunctionTests Menu MenuTests Shared scripts
	xcrun swiftc -swift-version 6 -typecheck scripts/install.swift
	shellcheck scripts/*.sh scripts/pkg/postinstall
	actionlint
	@scripts/build.sh check
