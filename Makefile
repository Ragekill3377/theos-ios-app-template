PACKAGE_FORMAT = ipa
ARCHS = arm64

# Project configuration lives in config/app.mk.
include config/app.mk

THEOS ?= $(shell sh build/scripts/find_theos.sh 2>/dev/null)
ifeq ($(strip $(THEOS)),)
$(error Theos was not found. Install Theos, set THEOS=/path/to/theos, then run: make setup)
endif

HIKARI_BIN ?= $(shell sh build/scripts/find_hikari.sh "$(THEOS)" 2>/dev/null)

export APP_NAME DISPLAY_NAME BUNDLE_ID APP_VERSION BUILD_NUMBER
export DEPLOYMENT_TARGET SDK_VERSION ENTITLEMENTS_PLIST
export THEOS HIKARI_BIN
export PATH := $(HIKARI_BIN):$(PATH)
export LD_LIBRARY_PATH := $(HIKARI_BIN)/../lib/host-compat:$(LD_LIBRARY_PATH)

THEOS_MAKE_PATH := $(THEOS)/makefiles
TARGET := iphone:clang:$(SDK_VERSION):$(DEPLOYMENT_TARGET)

# Use the Hikari LLVM toolchain for every native compilation and link step.
# When Hikari is missing, prepare_build.sh stops the build with a clear error.
ifneq ($(strip $(HIKARI_BIN)),)
SDKBINPATH := $(HIKARI_BIN)
TARGET_CC := $(HIKARI_BIN)/clang
TARGET_CXX := $(HIKARI_BIN)/clang++
TARGET_LD := $(HIKARI_BIN)/clang
TARGET_CODESIGN := $(THEOS)/toolchain/linux/iphone/bin/ldid
TARGET_STRIP := $(THEOS)/toolchain/linux/iphone/bin/strip
TARGET_LIPO := $(THEOS)/toolchain/linux/iphone/bin/lipo
endif

include $(THEOS_MAKE_PATH)/common.mk

APPLICATION_NAME = $(APP_NAME)

$(APP_NAME)_FILES = \
	platform/ios/Sources/main.m \
	platform/ios/Sources/AppDelegate.m \
	native/src/at_c.c \
	native/src/at_json.cpp \
	native/src/at_text.cpp \
	native/src/at_platform.mm

$(APP_NAME)_FRAMEWORKS = UIKit Foundation CoreFoundation
ifneq ($(strip $(ENTITLEMENTS_PLIST)),)
$(APP_NAME)_ENTITLEMENTS = $(ENTITLEMENTS_PLIST)
endif
# Theos enables clang modules by default; the iPhoneOS 16.5 SDK headers are not
# module-clean with LLVM 20, so disable modules for every language.
$(APP_NAME)_CFLAGS = -fno-modules -I$(THEOS_PROJECT_DIR)/native/include -F$(THEOS_PROJECT_DIR)/build/flutter/Frameworks
$(APP_NAME)_CCFLAGS = -fno-modules -std=c++20 -I$(THEOS_PROJECT_DIR)/native/include
$(APP_NAME)_OBJCFLAGS = -fno-modules -fobjc-arc
$(APP_NAME)_OBJCCFLAGS = -fno-modules -std=c++20 -I$(THEOS_PROJECT_DIR)/native/include
$(APP_NAME)_LDFLAGS = \
	-F$(THEOS_PROJECT_DIR)/build/flutter/Frameworks \
	-framework Flutter \
	-Wl,-rpath,@executable_path/Frameworks \
	-fuse-ld=lld

include $(THEOS_MAKE_PATH)/application.mk

# Flutter build runs before Theos compiles and links the native sources.
before-$(APP_NAME)-all::
	@bash build/scripts/prepare_build.sh

# Add Info.plist, Flutter.framework, App.framework and Flutter assets to the Theos staging bundle.
after-$(APP_NAME)-stage::
	@bash build/scripts/stage_app.sh "$(THEOS_STAGING_DIR)/Applications/$(APP_NAME).app"

# Copy and validate the IPA that Theos produced in packages/.
after-package::
	@bash build/scripts/collect_package.sh

.PHONY: setup doctor verify test

clean::
	@bash build/scripts/clean.sh

setup:
	@bash build/scripts/setup.sh

doctor:
	@sh build/scripts/doctor.sh

verify:
	@python3 build/scripts/validate_ipa.py build/out

test:
	@bash build/scripts/run_tests.sh

rebuild:
	@$(MAKE) clean
	@$(MAKE) package
