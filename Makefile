# Top-level Makefile for sbpipe project

.PHONY: all driver tests clean test test-quick

all: driver tests

driver:
	$(MAKE) -C driver all

tests:
	$(MAKE) -C tests all

clean:
	$(MAKE) -C driver clean
	$(MAKE) -C tests clean

test:
	./run_tests.sh

test-quick:
	./run_tests.sh --quick
