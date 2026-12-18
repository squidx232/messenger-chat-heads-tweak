TARGET := iphone:clang:16.5:16.0
ARCHS = arm64 arm64e

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = MessengerChatHeadsPrefs

MessengerChatHeadsPrefs_FILES = MCHRootListController.m
MessengerChatHeadsPrefs_FRAMEWORKS = UIKit
MessengerChatHeadsPrefs_PRIVATE_FRAMEWORKS = Preferences
MessengerChatHeadsPrefs_INSTALL_PATH = /Library/PreferenceBundles
MessengerChatHeadsPrefs_CFLAGS = -fobjc-arc -Wno-error

include $(THEOS_MAKE_PATH)/bundle.mk

internal-stage::
	$(ECHO_NOTHING)mkdir -p $(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences$(ECHO_END)
	$(ECHO_NOTHING)cp entry.plist $(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences/MessengerChatHeadsPrefs.plist$(ECHO_END)
