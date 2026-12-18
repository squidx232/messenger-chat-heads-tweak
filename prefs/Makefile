THEOS_PACKAGE_SCHEME = roothide
TARGET := iphone:clang:16.5:16.0
ARCHS = arm64 arm64e

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = BubblePopPrefs

BubblePopPrefs_FILES = MCHRootListController.m
BubblePopPrefs_FRAMEWORKS = UIKit
BubblePopPrefs_PRIVATE_FRAMEWORKS = Preferences
BubblePopPrefs_INSTALL_PATH = /Library/PreferenceBundles
BubblePopPrefs_CFLAGS = -fobjc-arc -Wno-error

include $(THEOS_MAKE_PATH)/bundle.mk

internal-stage::
	$(ECHO_NOTHING)mkdir -p $(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences$(ECHO_END)
	$(ECHO_NOTHING)cp entry.plist $(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences/BubblePopPrefs.plist$(ECHO_END)
