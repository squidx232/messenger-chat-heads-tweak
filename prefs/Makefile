THEOS_PACKAGE_SCHEME = roothide
TARGET := iphone:clang:16.5:16.0
ARCHS = arm64 arm64e

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = MessengerChatHeadsPrefs

MessengerChatHeadsPrefs_FILES = MCHRootListController.m
MessengerChatHeadsPrefs_FRAMEWORKS = UIKit
MessengerChatHeadsPrefs_PRIVATE_FRAMEWORKS = Preferences
MessengerChatHeadsPrefs_INSTALL_PATH = /Library/PreferenceBundles
MessengerChatHeadsPrefs_CFLAGS = -fobjc-arc

include $(THEOS_MAKE_PATH)/bundle.mk
