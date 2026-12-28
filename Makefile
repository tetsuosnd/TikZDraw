APPLICATIONS_DIR ?= $(HOME)/Applications

.PHONY: all build install test package

all: build

build:
	./native/scripts/build.sh

install: build
	./native/scripts/install.sh "$(APPLICATIONS_DIR)"

test:
	./native/scripts/test.sh

package:
	./native/scripts/package.sh
