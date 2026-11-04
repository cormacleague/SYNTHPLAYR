.PHONY: help build run test test-midi check clean
.DEFAULT_GOAL := help

help:
	@echo "make build      Build the universal macOS app"
	@echo "make run        Build and open the app"
	@echo "make test       Run engine and shader tests (no hardware)"
	@echo "make test-midi  Run engine tests and a virtual Core MIDI loopback"
	@echo "make check      Run tests and build (same as CI)"
	@echo "make clean      Remove the generated app"

build:
	./build.sh

run: build
	open SYNTHPLAYR.app

test:
	./test.sh

test-midi:
	./test.sh --loopback

check: test build

clean:
	rm -rf SYNTHPLAYR.app
