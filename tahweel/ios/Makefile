TARGET := iphone:clang:16.5:15.0
ARCHS = arm64
include $(THEOS)/makefiles/common.mk
APPLICATION_NAME = Tahweel
Tahweel_FILES = main.m Common.m PdfOps.m ImgOps.m
Tahweel_FRAMEWORKS = UIKit Foundation WebKit PDFKit PhotosUI Photos QuickLook UniformTypeIdentifiers MobileCoreServices CoreGraphics ImageIO
Tahweel_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -Wno-unguarded-availability-new
include $(THEOS_MAKE_PATH)/application.mk
