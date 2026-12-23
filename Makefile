# Makefile for Mod-c, a C, Pascal, Modula-2, Oberon inspired compiler.

VERSION 	:= 0.29.2

BIN_DIR   	= bin
SRC_DIR   	= src
C_SRC_DIR	= src/c
LIB_DIR		= lib
INCLUDE_DIR = include
BUILD_DIR 	= build
C_BUILD_DIR	= $(BUILD_DIR)/c
TEST_DIR  	= tests
TEST_BUILD_DIR = $(BUILD_DIR)/test
DIST_DIR  	= dist
DOC_DIR   	= docs
TARGET    	= $(BIN_DIR)/modc.$(VERSION)
INSTALL_DIR = /opt/tmodc
EXAMPLES_DIR = examples
EXAMPLES    = $(EXAMPLES_DIR)/sds $(EXAMPLES_DIR)/kilo
TOOLS_DIR   = tools

BUILD_FILE   := $(SRC_DIR)/build.number
BUILD_NUMBER := $$(cat $(BUILD_FILE) 2>/dev/null || echo 0)

# Generated and hand-written C (if any) live under src/c, mirroring the .mc tree.
# src/parser/foo.mc lowers to src/c/parser/foo.c, so #include "../arena.h"
# and #include "parser/parser_common.h" still resolve. find, not wildcard.
SOURCES := $(sort $(shell find $(C_SRC_DIR) -name '*.c' -print))
OBJS    := $(patsubst $(C_SRC_DIR)/%.c,$(C_BUILD_DIR)/%.o,$(SOURCES))
# Each directory that holds a header is an include root. src/c/ itself
# is one, so statements like #include "foo.h" and #include "bar.h"
# resolve from a package directory.
SRC_HEADER_DIRS := $(patsubst %/,%,$(sort $(dir $(shell find $(C_SRC_DIR) -name '*.h' -print))))

# Host C compiler: gcc (default), clang, or tcc.
# 	make
# 	make CC=clang
# 	make CC=tcc
# Re-run `make clean` after changing CC so objects in $(C_BUILD_DIR) are not mixed.
# `clang-18` / `gcc-14` / full paths are classified via CC_FAMILY.
CC ?= gcc

ifeq ($(findstring clang,$(CC)),clang)
CC_FAMILY := clang
else ifeq ($(findstring tcc,$(CC)),tcc)
CC_FAMILY := tcc
else ifeq ($(findstring gcc,$(CC)),gcc)
CC_FAMILY := gcc
else
CC_FAMILY := default
endif

CFLAGS_INCLUDES = $(addprefix -I,$(SRC_HEADER_DIRS)) -I$(INCLUDE_DIR) -I$(LIB_DIR)

ifeq ($(CC_FAMILY),tcc)
# From Makefile.tcc: no -pedantic-errors / -Wconversion; has -Wswitch-enum
CFLAGS = -std=c11 -Wall -Wextra -O2 \
	-Wshadow -Wundef -Wstrict-prototypes -Wmissing-prototypes \
	-Wpointer-arith -Wwrite-strings -Wcast-qual \
	-Wswitch-enum -Wstrict-overflow=4 $(CFLAGS_INCLUDES)
DEBUG_FLAGS = -g -O0
else ifeq ($(CC_FAMILY),clang)
# FROM Makefile.clang: no -Wcast-align=strict (GCC-only).
CFLAGS = -std=c11 -pedantic-errors -Wall -Wextra -Wconversion -O2 \
	-Wshadow -Wundef -Wstrict-prototypes -Wmissing-prototypes \
	-Wpointer-arith -Wwrite-strings -Wcast-qual \
	-Wstrict-overflow=4 $(CFLAGS_INCLUDES)
#	-Wswitch-enum
DEBUG_FLAGS = -g -O0 -fsanitize=address
else ifeq ($(CC_FAMILY),gcc)
# gcc
CFLAGS = -std=c11 -pedantic-errors -Wall -Wextra -Wconversion -O2 \
	-Wpointer-arith -Wwrite-strings -Wcast-qual -Wcast-align=strict \
	-Wstrict-overflow=4 $(CFLAGS_INCLUDES)
# 	-Wswitch-enum
DEBUG_FLAGS = -g -O0 -fsanitize=address
else
# default
CFLAGS = -std=c11 -pedantic-errors -Wall -Wextra -Wconversion -O2 \
	-Wpointer-arith -Wwrite-strings -Wcast-qual \
	-Wstrict-overflow=4 $(CFLAGS_INCLUDES)
# 	-Wswitch-enum
DEBUG_FLAGS = -g -O0
endif

# All matching type 1 test source files.
TEST_MC_FILES := $(wildcard $(TEST_DIR)/test_*.mc)

# Basenames without .mc extension.
TEST_NAMES := $(basename $(notdir $(TEST_MC_FILES)))

# All matching type 2 test files.
TEST2_MC_FILES := $(wildcard $(TEST_DIR)/test2_*.mc)

# All matching type 3 test files.
TEST3_MC_FILES := $(wildcard $(TEST_DIR)/test3_*.mc)

# Every .mc under src/, including a later src/codegen/. Self-host uses the
# path under src/ so two files cannot collapse to the same basename.
SRC_MC_FILES := $(sort $(shell find $(SRC_DIR) -name '*.mc' -print))

# Selfhost destination directory for building files.
SH_BUILD_DIR := $(BUILD_DIR)/selfhost

# Bootstrap build directory.
BS_BUILD_DIR := $(BUILD_DIR)/bootstrap

# Stage 5 output. Same basenames as selfhost; the #include and guard use the -H stem.
VF_BUILD_DIR := $(BUILD_DIR)/bootstrap-verify

# RELEASE_SOURCE_DIR and TAR_DIR should not be the same.
RELEASE_SOURCE_NAME := "release-$(VERSION).$(BUILD_NUMBER)"
RELEASE_SOURCE_DIR  := $(BUILD_DIR)/$(RELEASE_SOURCE_NAME)
TAR_NAME	:= "tmod-c-$(VERSION).$(BUILD_NUMBER)"
TAR_DIR 	:= $(BUILD_DIR)/$(TAR_NAME)

# External Release directory used for separate .git repository.
RELEASE_DEST_DIR = ../TMod-c-release

# -----------------------------------------------------------
# Small test library: String + StringBuffer (from tests/*.mc)
# -----------------------------------------------------------
LIB_BUILD_DIR 	= $(BUILD_DIR)/lib
LIB_MODULES 	= String StringBuffer Integer Cardinal Real
LIB_NAME 		= tmod_string
LIB_ARCHIVE 	= $(LIB_DIR)/lib$(LIB_NAME).a

# Generated per module: .c in build/lib, .h/.mh in include, .o in lib
LIB_MC_FILES 	= $(addprefix $(TEST_DIR)/,$(addsuffix .mc,$(LIB_MODULES)))
LIB_C_FILES 	= $(addprefix $(LIB_BUILD_DIR)/,$(addsuffix .c,$(LIB_MODULES)))
LIB_H_FILES 	= $(addprefix $(INCLUDE_DIR)/,$(addsuffix .h,$(LIB_MODULES)))
LIB_MH_FILES 	= $(addprefix $(INCLUDE_DIR)/,$(addsuffix .mh,$(LIB_MODULES)))
LIB_O_FILES 	= $(addprefix $(LIB_DIR)/,$(addsuffix .o,$(LIB_MODULES)))


# -------------------------------------------------------

# Default build.
# tmodc script.
tmodc: $(TARGET)
	@sed \
	    -e 's|@VERSION@|$(VERSION)|g' \
	    -e 's|@INSTALL_DIR@|$(INSTALL_DIR)|g' \
	    tmodc.sh.in > $(BIN_DIR)/$@
	@chmod +x $(BIN_DIR)/$@
	@echo "Done."

all: tmodc examples
	@echo "All done."

# Increment BUILD_NUMBER and update src/version.mc
version:
	@build=$$(cat $(BUILD_FILE) 2>/dev/null || echo 0);			\
	build=$$((build + 1)); 										\
	echo $$build > $(BUILD_FILE); 								\
	printf '%s\n'												\
		"header version"										\
		"// DO NOT EDIT: This is generated via the Makefile:" 	\
		"// 'make version' "									\
		"export define VERSION = \"$(VERSION).$$build\"" 		\
		"export define VERSION_BASE = \"$(VERSION)\""			\
		"export define BUILD_NUMBER = $$build"					\
		"end"													\
		> $(SRC_DIR)/version.mc
	@echo VERSION=$(VERSION)
	@echo BUILD_NUMBER=$$(cat $(BUILD_FILE) 2>/dev/null || echo 0)
	@if [ ! -f $(TARGET) ]; then								\
		echo "=== Run 'tmodc $(SRC_DIR)/version.mc -H $(SRC_DIR)/c/version.h'";	\
		echo "=== to update version.h";			\
	else 														\
		$(TARGET) $(SRC_DIR)/version.mc -H $(SRC_DIR)/c/version.h;	\
	fi;

info:
	@echo VERSION=$(VERSION)
	@echo BUILD_NUMBER=$(BUILD_NUMBER)
	@echo BIN_DIR=$(BIN_DIR)
	@echo C_SRC_DIR=$(C_SRC_DIR)
	@echo SRC_DIR=$(SRC_DIR)
	@echo BUILD_DIR=$(BUILD_DIR)
	@echo C_BUILD_DIR=$(C_BUILD_DIR)
	@echo TEST_DIR=$(TEST_DIR)
	@echo TEST_BUILD_DIR=$(TEST_BUILD_DIR)
	@echo DIST_DIR=$(DIST_DIR)
	@echo DOC_DIR=$(DOC_DIR)
	@echo TARGET=$(TARGET)
	@echo SOURCES=$(SOURCES)
	@echo OBJS=$(OBJS)
	@echo CC_FAMILY=$(CC_FAMILY)
	@echo CC=$(CC)
	@echo CFLAGS=$(CFLAGS)
	@echo DEBUG_FLAGS=$(DEBUG_FLAGS)
	@echo SRC_MC_FILES=$(SRC_MC_FILES)
	@echo TEST_NAMES=$(TEST_NAMES)
	@echo TEST_MC_FILES=$(TEST_MC_FILES)
	@echo TEST2_MC_FILES=$(TEST2_MC_FILES)
	@echo TEST3_MC_FILES=$(TEST3_MC_FILES)

# Link the executable
$(TARGET): $(OBJS) | $(BIN_DIR)
	$(CC) $(OBJS) -o $(TARGET)

$(BIN_DIR): $(BUILD_DIR)
	mkdir -p $(BIN_DIR)

$(BUILD_DIR):
	mkdir -p $(BUILD_DIR)

# src/c/codegen/foo.c -> build/c/codegen/foo.o. The stem may contain slashes.
$(C_BUILD_DIR)/%.o: $(C_SRC_DIR)/%.c | $(C_BUILD_DIR)
	@mkdir -p $(dir $@)
	$(CC) $(CFLAGS) -c $< -o $@

# Create build directory of needed
$(C_BUILD_DIR): 
	mkdir -p $(C_BUILD_DIR)


# Source archive
tar: 
	@if [ ! -d $(RELEASE_SOURCE_DIR) ]; then					\
		echo "Do 'make release' before using this target.";		\
		exit 1;													\
	fi;
	@echo Creating $(TAR_NAME).tgz
	@mkdir -p $(TAR_DIR)
	@rsync -avr --exclude=.git* --delete $(RELEASE_SOURCE_DIR)/ $(TAR_DIR)/
	@tar czvf "$(BUILD_DIR)/$(TAR_NAME).tgz" -C $(BUILD_DIR) "$(TAR_NAME)"
	@echo "Ready: $(BUILD_DIR)/$(TAR_NAME).tgz"


# Update release source.
# Note: Run clean-all before this to not include any binaries.
release:
	@echo Creating $(RELEASE_SOURCE_NAME)
	@mkdir -p $(RELEASE_SOURCE_DIR)
	@mkdir -p $(RELEASE_SOURCE_DIR)/docs
	@mkdir -p $(RELEASE_SOURCE_DIR)/examples
	@mkdir -p $(RELEASE_SOURCE_DIR)/src
	@mkdir -p $(RELEASE_SOURCE_DIR)/tests
	@mkdir -p $(RELEASE_SOURCE_DIR)/include
	@mkdir -p $(RELEASE_SOURCE_DIR)/lib
	@mkdir -p $(RELEASE_SOURCE_DIR)/bin
	@cp -pv changelog.md $(RELEASE_SOURCE_DIR)
	@cp -pv CURRENT.md $(RELEASE_SOURCE_DIR)
	@cp -pv hello.mc $(RELEASE_SOURCE_DIR)
	@cp -pv LICENSE.md $(RELEASE_SOURCE_DIR)
	@cp -pv Makefile $(RELEASE_SOURCE_DIR)
	@cp -pv README.md $(RELEASE_SOURCE_DIR)
	@cp -pv tmodc.sh.in $(RELEASE_SOURCE_DIR)
	@cp -pv $(DOC_DIR)/syntax-ebnf.md $(RELEASE_SOURCE_DIR)/docs
	@cp -pv $(DOC_DIR)/language-report.md $(RELEASE_SOURCE_DIR)/docs
	@cp -pv $(DOC_DIR)/parameter-passing.md $(RELEASE_SOURCE_DIR)/docs
	@cp -pRv $(EXAMPLES_DIR) $(RELEASE_SOURCE_DIR)
	@cp -pRv $(INCLUDE_DIR) $(RELEASE_SOURCE_DIR)
	@cp -pRv $(LIB_DIR) $(RELEASE_SOURCE_DIR)
	@cp -pRv $(SRC_DIR) $(RELEASE_SOURCE_DIR)
	@cp -pRv $(TEST_DIR) $(RELEASE_SOURCE_DIR)
	@cp -pRv $(TOOLS_DIR) $(RELEASE_SOURCE_DIR)
	@echo "Done."

# Update the external release git directory
release-git:
	@if [ ! -d $(RELEASE_SOURCE_DIR) ]; then					\
		echo "Do 'make release' before using this target.";		\
		exit 1;													\
	fi;
	@echo "Preparing $(RELEASE_DEST_DIR)"
	@if [ ! -d "$(RELEASE_DEST_DIR)" ]; then 			\
		echo "Destination $(RELEASE_DEST_DIR) doesn't exist.";	\
		exit 1;								\
	fi;
	@rsync -avr --delete --exclude=.git* "$(RELEASE_SOURCE_DIR)/" "$(RELEASE_DEST_DIR)/"


# Clean the dist directory.
dist-clean:
	rm -rf $(DIST_DIR)

# Distribution directory. Run all tests first.
dist: test-all tmodc
	@mkdir -p $(DIST_DIR)
	@mkdir -p $(DIST_DIR)/docs
	@cp -v $(TARGET) $(DIST_DIR)
	@cp -v $(BIN_DIR)/tmodc $(DIST_DIR)/tmodc
	@cp -v $(DOC_DIR)/language-report.md $(DIST_DIR)/docs
	@cp -v $(DOC_DIR)/parameter-passing.md $(DIST_DIR)/docs
	@cp -v $(DOC_DIR)/syntax-ebnf.md $(DIST_DIR)/docs
	@cp -v changelog.md $(DIST_DIR)
	@cp -v CURRENT.md $(DIST_DIR)
	@cp -v LICENSE.md $(DIST_DIR)
	@cp -v README.md $(DIST_DIR)
	@echo "Dist complete"

# Install into INSTALL_DIR
install:
	@mkdir -p $(INSTALL_DIR)
	@mkdir -p $(INSTALL_DIR)/docs
	@cp -v $(DIST_DIR)/modc.$(VERSION) $(INSTALL_DIR)/
	@chmod +x $(INSTALL_DIR)/modc.$(VERSION)
	@cp -v $(DIST_DIR)/docs/language-report.md $(INSTALL_DIR)/docs
	@cp -v $(DIST_DIR)/docs/parameter-passing.md $(INSTALL_DIR)/docs
	@cp -v $(DIST_DIR)/docs/syntax-ebnf.md $(INSTALL_DIR)/docs
	@cp -v $(DIST_DIR)/changelog.md $(INSTALL_DIR)
	@cp -v $(DIST_DIR)/CURRENT.md $(INSTALL_DIR)
	@cp -v $(DIST_DIR)/LICENSE.md $(INSTALL_DIR)
	@cp -v $(DIST_DIR)/README.md $(INSTALL_DIR)
	@cp -v $(DIST_DIR)/tmodc $(INSTALL_DIR)/tmodc
	@chmod +x $(INSTALL_DIR)/tmodc
	@echo "Install complete"

# Uninstall from INSTALL_DIR
uninstall:
	@rm -v $(INSTALL_DIR)/tmodc
	@rm -v $(INSTALL_DIR)/modc.$(VERSION)
	@rm -v $(INSTALL_DIR)/docs/language-report.md
	@rm -v $(INSTALL_DIR)/docs/parameter-passing.md
	@rm -v $(INSTALL_DIR)/docs/syntax-ebnf.md
	@rm -v $(INSTALL_DIR)/changelog.md
	@rm -v $(INSTALL_DIR)/CURRENT.md
	@rm -v $(INSTALL_DIR)/LICENSE.md
	@rm -v $(INSTALL_DIR)/README.md
	@rmdir $(INSTALL_DIR)/docs
	@rmdir $(INSTALL_DIR)
	@echo "uninstall complete"

# Debug target (overrids CFLAGS)
debug: CFLAGS += $(DEBUG_FLAGS)
debug: $(OBJS) | $(BIN_DIR)
	$(CC) $(CFLAGS) $(OBJS) -o $(TARGET)

test-all: tmodc test test2 test3

# Test AST and semantic analysis
test: $(TARGET)
	@mkdir -p $(TEST_BUILD_DIR)
	@echo "=== Running type 1 tests (test_*) ==="
	@total=0; fail=0;															\
	for name in $(TEST_NAMES); do 												\
		src="$(TEST_DIR)/$$name.mc"; 											\
		c_file="$(TEST_BUILD_DIR)/$$name.c"; 									\
		h_file="$(TEST_BUILD_DIR)/$$name.h";									\
		exec="$(BIN_DIR)/$$name"; 												\
		total=$$((total + 1));													\
		echo "[$$total]\t$$src ";												\
		if [ ! -f "$${src}" ]; then 											\
			fail=$$((fail + 1));												\
			echo "FAIL (file not found)";										\
			continue;															\
		fi;																		\
		if ! ./$(TARGET) "$$src" -C "$$c_file" -H "$$h_file" >>$(TEST_BUILD_DIR)/test1_results.out; then	\
			fail=$$((fail + 1));												\
			echo "FAIL (modc)";													\
			continue; 															\
		fi; 																	\
		if ! $(CC) $(CFLAGS) -o "$$exec" "$$c_file" >>$(TEST_BUILD_DIR)/test1_results.out 2>&1; then		\
			fail=$$((fail + 1));												\
			echo "FAIL (cc)";													\
			continue;															\
		fi;																		\
		if ! "$$exec" >>$(TEST_BUILD_DIR)/test1_results.out; then											\
			fail=$$((fail + 1));												\
			echo "FAIL (run exit $$?)";											\
		else																	\
			: ;																	\
		fi;																		\
	done;																		\
	echo "=== Type 1: $$total run, $$fail failed ===";							\
	test $$fail -eq 0
	@$(BIN_DIR)/test_Pi 1000 -f > $(TEST_BUILD_DIR)/test_Pi.out
	@echo -n "=== test_Pi diff "
	@diff -uw $(TEST_BUILD_DIR)/test_Pi.out $(TEST_DIR)/test_Pi_1000.txt ||		\
		(echo "FAILED ===" && exit 1)
	@echo "OK ==="
	@echo "=== All tests completed. ==="

# Build and run type 2 tests
test2: $(TARGET) 
	@echo "=== Running type 2 (test2_*) tests ==="
	@total=0; fail=0;										\
	for f in $(TEST2_MC_FILES); do 							\
		total=$$((total + 1));								\
		echo -n "[$$total] $$f ";							\
		if ./$(TARGET) -a "$$f" >>$(TEST_BUILD_DIR)/test2_results.out; then 			\
			echo ""; 										\
		else 												\
			fail=$$((fail + 1));							\
			echo "\tFAIL (expected success)";				\
		fi;													\
	done;													\
	echo "=== Type 2: $$total run, $$fail failed ===";		\
	test $$fail -eq 0

test3: $(TARGET)
	@echo "=== Running type 3 tests (test3_* - expect semantic failure) ==="
	@total=0; fail=0;										\
	for f in $(TEST3_MC_FILES); do 							\
		total=$$((total + 1));								\
		echo -n "[$$total] $$f ";							\
		if ./$(TARGET) -a "$$f" >>$(TEST_BUILD_DIR)/test3_results.out 2>&1; then		\
			fail=$$((fail + 1)); 							\
			echo "FAIL (compiled when error expected)";		\
		else												\
			echo "";										\
		fi;													\
	done;													\
	echo "=== Type 3: $$total run, $$fail failed ===";		\
	test $$fail -eq 0

run: $(TARGET)
	@( 																				\
	if [ -z "$(FILE)" ]; then echo "Usage: make run FILE=hello.mc"; exit 1; fi; 	\
	if [ ! -f "$(FILE)" ]; then echo "File not found: $(FILE)"; exit 1; fi; 		\
	echo "=== running $(FILE) ===";													\
	src="$(basename $(notdir $(FILE)))";											\
	c_file="$(BUILD_DIR)/$${src}.c";												\
	h_file="$(BUILD_DIR)/$${src}.h";												\
	obj="$(BUILD_DIR)/$${src}.o";													\
	exe="$(BIN_DIR)/$${src}";														\
	$(TARGET) "$(FILE)" -C "$${c_file}" -H "$${h_file}" || exit 1;					\
	$(CC) $(CFLAGS) -o "$(BIN_DIR)/$${src}" "$(BUILD_DIR)/$${src}.c" || exit 1;		\
	$(BIN_DIR)/$${src};																\
	)


# ==========================================================
# Test library:String + StringBuffer => lib/libtmod_string.a
# ==========================================================
# 
# 	make lib
# 	make lib-clean
#
# Layout:
# 	tests/String.mc, tests/StringBuffer.mc 	sources
# 	build/lib/*.c 							generated C
# 	include/*.{h,mh} 						C ABI + modc import surface
# 	lib/*.o, lib/libtmod_string.a 			host link products
#
# Consumer sketch:
# 	import TString, String from "String.mh" 	# path relative to the .mc
# 	cc ... testc -Iinclude -Llib -ltmod_string
#
# Note: default `make test` does not link this archive; link explicitly.

string-lib: $(LIB_ARCHIVE)

$(LIB_ARCHIVE): $(LIB_O_FILES) $(LIB_H_FILES) $(LIB_MH_FILES) | $(LIB_DIR)
	ar rcs $@ $(LIB_O_FILES)
	ranlib $@

# Pattern: test/Foo.mc => build/lib/Foo.c + include/Foo.h + include/Foo.mh
$(LIB_BUILD_DIR)/%.c $(INCLUDE_DIR)/%.h $(INCLUDE_DIR)/%.mh: 	\
		$(TEST_DIR)/%.mc $(TARGET) | $(LIB_BUILD_DIR) $(INCLUDE_DIR)
	./$(TARGET) $< \
		-C $(LIB_BUILD_DIR)/$*.c \
		-H $(INCLUDE_DIR)/$*.h \
		-M $(INCLUDE_DIR)/$*.mh

# Pattern: build/lib/Foo.c => lib/Foo.o (needs include/Foo.h on -I path)
$(LIB_DIR)/%.o: $(LIB_BUILD_DIR)/%.c $(INCLUDE_DIR)/%.h | $(LIB_DIR)
	$(CC) $(CFLAGS) -c $< -o $@

$(LIB_BUILD_DIR):
	mkdir -p $(LIB_BUILD_DIR)

$(INCLUDE_DIR):
	mkdir -p $(INCLUDE_DIR)

$(LIB_DIR):
	mkdir -p $(LIB_DIR)

string-lib-clean:
	rm -f $(LIB_ARCHIVE) $(LIB_O_FILES) $(LIB_C_FILES) $(LIB_H_FILES) $(LIB_MH_FILES)
	rm -rf $(LIB_BUILD_DIR)

# make run-lib FILE=tests/test_strings.mc
# Requires the program to import via paths that resolve to include/*.mh
# and #include "String.h" style via -Iinclude (already in CFLAGS).
run-lib: lib $(TARGET)
	@if [ -z "$(FILE)" ]; then echo "Usage: make run-lib FILE=tests/foo.mc"; exit 1; fi
	@mkdir -p $(TEST_BUILD_DIR)
	@base=$$(basename $(FILE) .mc); \
	./$(TARGET) "$(FILE)" \
		-C $(TEST_BUILD_DIR)/$$base.c \
		-H $(TEST_BUILD_DIR)/$$base.h || exit 1; \
	$(CC) $(CFLAGS) -o $(BIN_DIR)/$$base \
		$(TEST_BUILD_DIR)/$$base.c \
		-L$(LIB_DIR) -l$(LIB_NAME) || exit 1; \
	$(BIN_DIR)/$$base

# Make all of the examples
examples: tmodc $(EXAMPLES)
	@echo "Done."

$(EXAMPLES):
	$(MAKE) -C $@

examples-clean:
	for d in $(EXAMPLES); do $(MAKE) -C $$d clean || exit; done


# Clean generated files
clean:
# 	rm -f $(TARGET) $(C_BUILD_DIR)/*.o *.out
# 	@for file in $(TEST_FILES); do 						\
# 		rm -f "$$file" "$$file.c" "$$file.h" || true; 	\
# 	done
	rm -rf $(BUILD_DIR)
	rm -rf $(BIN_DIR)
	@echo "Clean complete."


# Clean all targets, except dist.
clean-all: examples-clean string-lib-clean clean
# 	rm -f *~ *.bak
	@echo "Done."

help:
	@echo "Available targets:"
	@echo "  version            Increment the BUILD_NUMBER and update $(SRC_DIR)/version.mc"
	@echo "  all                Build the modc.$(VERSION) binary, examples, and string-lib"
	@echo "  test               Run all preprocessor, compile, and run tests (test_*)"
	@echo "  test2              Run just preprocessor tests (test2_*)"
	@echo "  test3              Run negative semantic tests (test3_* - failure = pass)"
	@echo "  debug              Build with debug symbols and sanitizers"
	@echo "  clean              Remove build artifacts and generated test files"
	@echo "  clean-all          Calls clean targets for example, string-lib, and TMod-c."
	@echo "  dist-clean         Clean + remove dist directory"
	@echo "  selfhost           Regenerate .c for every src/**/*.mc (self-host test)"
	@echo "  bootstrap          Full bootstrap with verification (every src/**/*.mc)"
	@echo "  promote            Promote verified to source (after successful bootstrap)"
	@echo "  dist               Make distribution"
	@echo "  install            Install to:  $(INSTALL_DIR)"
	@echo "  uninstall          Remove from: $(INSTALL_DIR)"
	@echo "  run FILE=filename  Compile and run FILE"
	@echo "  string-lib         Build lib/lib$(LIB_NAME).a (String + StringBuffer)"
	@echo "  string-lib-clean   Remove library objects, archive, and generated surface"
	@echo "  run-lib FILE=filename  Compile and run FILE with lib"
	@echo "  cloc               Count TMod-c .mc lines (needs cloc; $(TOOLS_DIR)/tmodc.cloc)"
	@echo "  CC=gcc|clang|tcc   Host C compiler (default gcc). make clean when switching."
	@echo "  examples           Compile examples/sds and examples/kilo"
	@echo "  examples-clean     Remove generated files under examples/sds and examples/kilo"
	@echo ""
	@echo "VERSION:      $(VERSION)"
	@echo "BUILD_NUMBER: $(BUILD_NUMBER)"
	@echo "TARGET:       $(TARGET)"

# Because I do this a lot; resets the terminal buffer so I can more easily find compilation errors.
reset: clean
	reset

# ======================================================
# Safe self-hosting targets
# ======================================================


# Stage 1 and 2: Generate new source into build, compile temporary compiler.
# Stage 1 clears build/selfhost, 
# then writes each src/**/*.mc to build/selfhost/<stem>.c.
# Stage 2 compiles each generated .c. A HEADER unit has no .c.
selfhost: $(TARGET)
	@rm -rf $(SH_BUILD_DIR)
	@mkdir -p $(SH_BUILD_DIR)
	@echo "=== Stage 1: Regenerating compiler sources (src tree) ==="
	@for mc in $(SRC_MC_FILES); do										\
		rel=$${mc#$(SRC_DIR)/};											\
		stem=$${rel%.mc};												\
		c_out="$(SH_BUILD_DIR)/$$stem.c";								\
		h_out="$(SH_BUILD_DIR)/$$stem.h";								\
		echo "Processing $$mc -> $$c_out and $$h_out";					\
		mkdir -p "$$(dirname "$$c_out")";								\
		rm -f "$$c_out";												\
		./$(TARGET) "$$mc" -C "$$c_out" -H "$$h_out" || exit 1;			\
	done
	@echo "=== Stage 2: Building temporary compiler ==="
	@inc="";															\
	for d in $$(find $(SH_BUILD_DIR) -type d -print | sort); do			\
		inc="$$inc -I$$d";												\
	done;																\
	objs=""; 	\
	for mc in $(SRC_MC_FILES); do 	\
		rel=$${mc#$(SRC_DIR)/}; 	\
		stem=$${rel%.mc}; 	\
		c="$(SH_BUILD_DIR)/$$stem.c"; 	\
		if [ ! -f "$$c" ]; then 	\
			continue; 	\
		fi; 	\
		o="$${c%.c}.o";													\
		$(CC) $$inc $(CFLAGS) -c "$$c" -o "$$o" || exit 1;				\
		objs="$$objs $$o"; 	\
	done;																\
	$(CC) $$objs -o $(BIN_DIR)/modc.selfhost
	@echo "=== Self-hosting stage 2 complete. Temporary compiler: $(BIN_DIR)/modc.selfhost ==="

# Stage 3 clears build/bootstrap.
bootstrap: selfhost
	@rm -rf $(BS_BUILD_DIR)
	@mkdir -p $(BS_BUILD_DIR) $(VF_BUILD_DIR)
	@echo "=== Stage 3: Regenerating with new compiler ==="
	@for mc in $(SRC_MC_FILES); do										\
		rel=$${mc#$(SRC_DIR)/};											\
		stem=$${rel%.mc};												\
		c_out="$(BS_BUILD_DIR)/$$stem.c";								\
		h_out="$(BS_BUILD_DIR)/$$stem.h";								\
		echo "Processing $$mc -> $$c_out and $$h_out";					\
		mkdir -p "$$(dirname "$$c_out")";								\
		rm -f "$$c_out";												\
		./$(BIN_DIR)/modc.selfhost "$$mc" -C "$$c_out" -H "$$h_out" || exit 1; \
	done
	@echo "=== Stage 4: Building second-generation compiler ==="
	@inc="";															
	@for d in $$(find $(BS_BUILD_DIR) -type d -print | sort); do		\
		inc="$$inc -I$$d";												\
	done;																\
	objs=""; 	\
	for mc in $(SRC_MC_FILES); do 	\
		rel=$${mc#$(SRC_DIR)/}; 	\
		stem=$${rel%.mc}; 	\
		c="$(BS_BUILD_DIR)/$$stem.c"; 	\
		if [ ! -f "$$c" ]; then 	\
			continue; 	\
		fi; 	\
		o="$${c%.c}.o";													\
		$(CC) $$inc $(CFLAGS) -c "$$c" -o "$$o" || exit 1;				\
		objs="$$objs $$o"; 	\
	done;																\
	$(CC) $$objs -o $(BIN_DIR)/modc.bootstrap
	@echo "=== Stage 5: Verifying identical output ==="
	@success=true;														\
	for mc in $(SRC_MC_FILES); do										\
		rel=$${mc#$(SRC_DIR)/};											\
		stem=$${rel%.mc};												\
		c_regen="$(VF_BUILD_DIR)/$$stem.c";								\
		h_regen="$(VF_BUILD_DIR)/$$stem.h";								\
		mkdir -p "$$(dirname "$$c_regen")";								\
		rm -f "$$c_regen";												\
		./$(BIN_DIR)/modc.bootstrap "$$mc" -C "$$c_regen" -H "$$h_regen" || exit 1; \
		c_selfhost="$(SH_BUILD_DIR)/$$stem.c";							\
		if [ -f "$$c_selfhost" ] && [ -f "$$c_regen" ]; then				\
			if ! diff -u "$$c_selfhost" "$$c_regen" >/dev/null; then	\
				echo "=== ERROR: $$c_selfhost and $$c_regen differ ==="; \
				success=false;											\
			else														\
				echo "=== $$c_selfhost, $$c_regen: identical ===";		\
			fi;															\
		elif [ ! -f "$$c_selfhost" ] && [ ! -f "$$c_regen" ]; then		\
			echo "=== $$stem.c absent on both sides ===";				\
		else															\
			echo "=== ERROR: missing $$c_selfhost or $$c_regen ===";	\
			success=false;												\
		fi;																\
		h_selfhost="$(SH_BUILD_DIR)/$$stem.h";							\
		if [ -f "$$h_selfhost" ] && [ -f "$$h_regen" ]; then			\
			if ! diff -u "$$h_selfhost" "$$h_regen" >/dev/null; then	\
				echo "=== ERROR: $$h_selfhost and $$h_regen differ ==="; \
				success=false;											\
			else														\
				echo "=== $$h_selfhost, $$h_regen: identical ===";		\
			fi;															\
		else															\
			echo "=== ERROR: missing $$h_selfhost or $$h_regen ===";	\
			success=false;												\
		fi;																\
	done;																\
	if $$success; then													\
		echo "=== SUCCESS: Full bootstrap verified                ===";	\
		echo "=== (identical output for all sources)              ===";	\
		echo "=== Run 'make promote' to update the src/c/<stem>.c ===";	\
		echo "=== and src/c/<stem>.h tree                         ===";	\
	else																\
		echo "=== ERROR: Bootstrap failed - some generated files differ ===" ; \
		exit 1;															\
	fi

# Promote verified output to source (only run after successful bootstrap).
# Each file returns to its path under src/c/<stem>.c and src/c/<stem>.h,
# including a subdirectory.
promote:
	@echo "=== Stage 6: Reverifying and Promoting files ==="
	@success=true;														\
	for mc in $(SRC_MC_FILES); do										\
		rel=$${mc#$(SRC_DIR)/};											\
		stem=$${rel%.mc};												\
		c_regen="$(VF_BUILD_DIR)/$$stem.c";								\
		h_regen="$(VF_BUILD_DIR)/$$stem.h";								\
		c_selfhost="$(SH_BUILD_DIR)/$$stem.c";							\
		h_selfhost="$(SH_BUILD_DIR)/$$stem.h";							\
		if [ -f "$$c_selfhost" ] || [ -f "$$c_regen" ]; then			\
			if ! diff -u "$$c_selfhost" "$$c_regen" >/dev/null; then	\
				echo "=== ERROR: $$c_selfhost and $$c_regen differ ==="; \
				success=false;											\
			fi;															\
		fi;																\
		if ! diff -u "$$h_selfhost" "$$h_regen" >/dev/null; then		\
			echo "=== ERROR: $$h_selfhost and $$h_regen differ ===";	\
			success=false;												\
		fi;																\
	done;																\
	if $$success; then													\
		for mc in $(SRC_MC_FILES); do									\
			rel=$${mc#$(SRC_DIR)/};										\
			stem=$${rel%.mc};											\
			c_new="$(SH_BUILD_DIR)/$$stem.c";							\
			h_new="$(SH_BUILD_DIR)/$$stem.h";							\
			c_src="$(C_SRC_DIR)/$$stem.c";								\
			h_src="$(C_SRC_DIR)/$$stem.h";								\
			mkdir -p "$$(dirname "$$c_src")";							\
			if [ -f "$$c_new" ]; then									\
				cp -fv "$$c_new" "$$c_src";								\
			elif [ -f "$$c_src" ]; then									\
				rm -fv "$$c_src";										\
			fi;															\
			cp -fv "$$h_new" "$$h_src";									\
		done;															\
	else																\
		echo "ERROR: Recomparison failed. Refusing to promote.";		\
		echo "ERROR: Run 'make bootstrap' first.";						\
		exit 1;															\
	fi

# Count authored .mc (src, examples, tests, hello.mc). .mc is "Windows Message
# File" in stock cloc; $(TOOLS_DIR)/tmodc.cloc + --force-lang remaps it. Braces are code.
CLOC ?= cloc
CLOC_LANG_DEF = $(TOOLS_DIR)/tmodc.cloc

cloc:
	@command -v $(CLOC) >/dev/null 2>&1 || { \
		echo "ERROR: cloc not found (install cloc, or set CLOC=...)"; \
		exit 1; \
	}
	$(CLOC) --read-lang-def=$(CLOC_LANG_DEF) --force-lang='TMod-c,mc' \
		$(SRC_DIR) $(TEST_DIR) $(EXAMPLES_DIR)

# 		--include-lang='TMod-c' \

.PHONY: all test test2 test3 clean dist-clean string-lib string-lib-clean tmodc cloc $(EXAMPLES)

# msr/gk/msr
