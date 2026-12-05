TARGET := iphone:clang:16.5:15.0
ARCHS = arm64
include $(THEOS)/makefiles/common.mk
APPLICATION_NAME = Abjad
Abjad_FILES = main.m
Abjad_FRAMEWORKS = UIKit Foundation WebKit AVFoundation
Abjad_CFLAGS = -fobjc-arc -Wno-deprecated-declarations
include $(THEOS_MAKE_PATH)/application.mk
