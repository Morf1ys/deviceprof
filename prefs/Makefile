include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = DeviceProfilePrefs

DeviceProfilePrefs_FILES = DPRootController.m SettingsController.m AppListController.m ../ProfileManager.m
DeviceProfilePrefs_FRAMEWORKS = UIKit Foundation
DeviceProfilePrefs_PRIVATE_FRAMEWORKS = Preferences
DeviceProfilePrefs_INSTALL_PATH = /Library/PreferenceBundles
DeviceProfilePrefs_CFLAGS = -fobjc-arc -I..

include $(THEOS_MAKE_PATH)/bundle.mk