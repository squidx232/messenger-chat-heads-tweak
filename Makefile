THEOS_PACKAGE_SCHEME = roothide
TARGET := iphone:clang:16.5:16.0
ARCHS = arm64 arm64e

INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = MessengerChatHeads

MessengerChatHeads_FILES = \
	src/Tweak.x \
	src/MCHManager.m \
	src/MCHWindow.m \
	src/MCHHeadView.m \
	src/MCHChatPanelView.m \
	src/MCHPreferences.m

MessengerChatHeads_CFLAGS = -fobjc-arc -Isrc -Wno-deprecated-declarations
MessengerChatHeads_FRAMEWORKS = UIKit Foundation CoreGraphics QuartzCore UserNotifications

include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += prefs
include $(THEOS_MAKE_PATH)/aggregate.mk
