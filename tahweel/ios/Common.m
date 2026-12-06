// محوّل — السجل، المجلدات، سجل الملفات، الصيغ، وأدوات الصور المشتركة
#import "Common.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static NSMutableArray *gLog;
void TLog(NSString *fmt, ...) {
  va_list a; va_start(a, fmt);
  NSString *s = [[NSString alloc] initWithFormat:fmt arguments:a]; va_end(a);
  @synchronized ([NSObject class]) {
    if (!gLog) gLog = [NSMutableArray array];
    NSDateFormatter *f = [NSDateFormatter new]; f.dateFormat = @"HH:mm:ss";
    f.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    [gLog addObject:[NSString stringWithFormat:@"%@ %@", [f stringFromDate:[NSDate date]], s]];
    if (gLog.count > 300) [gLog removeObjectAtIndex:0];
  }
}
NSString *TDiagText(void) {
  NSString *v = [NSBundle mainBundle].infoDictionary[@"CFBundleShortVersionString"];
  NSString *crash = [NSString stringWithContentsOfFile:[NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"last-crash.txt"]
                                              encoding:NSUTF8StringEncoding error:nil];
  NSMutableString *s = [NSMutableString stringWithFormat:@"محوّل %@ — النظام %@ — %@\n", v,
                        [UIDevice currentDevice].systemVersion, [UIDevice currentDevice].model];
  if (crash.length) [s appendFormat:@"آخر عطل:\n%@\n", crash];
  @synchronized ([NSObject class]) { [s appendString:[gLog componentsJoinedByString:@"\n"] ?: @""]; }
  return s;
}

static NSString *EnsureDir(NSString *p) {
  [[NSFileManager defaultManager] createDirectoryAtPath:p withIntermediateDirectories:YES attributes:nil error:nil];
  return p;
}
NSString *TInDir(void) { return EnsureDir([NSTemporaryDirectory() stringByAppendingPathComponent:@"in"]); }
NSString *TOutDir(void) {
  NSString *d = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
#if TARGET_OS_MACCATALYST
  return EnsureDir([d stringByAppendingPathComponent:@"محوّل"]);   // على الماك: مجلد المستندات ← محوّل
#else
  return EnsureDir([d stringByAppendingPathComponent:@"المخرجات"]);
#endif
}
NSString *TUniquePath(NSString *dir, NSString *name) {
  NSString *base = name.stringByDeletingPathExtension, *ext = name.pathExtension;
  if (!base.length) base = @"ملف";
  NSString *p = [dir stringByAppendingPathComponent:name];
  for (int i = 2; [[NSFileManager defaultManager] fileExistsAtPath:p]; i++) {
    NSString *n = [NSString stringWithFormat:@"%@ (%d)", base, i];
    p = [dir stringByAppendingPathComponent:ext.length ? [n stringByAppendingPathExtension:ext] : n];
  }
  return p;
}

/* ---------- سجل الملفات ---------- */
NSMutableDictionary *TFiles(void) {
  static NSMutableDictionary *d; static dispatch_once_t o;
  dispatch_once(&o, ^{ d = [NSMutableDictionary dictionary]; });
  return d;
}
NSString *TPathFor(NSString *fid) { @synchronized (TFiles()) { return TFiles()[fid][@"path"]; } }

NSDictionary *TRegister(NSString *path, BOOL isOutput) {
  NSMutableDictionary *i = [NSMutableDictionary dictionary];
  NSString *fid = [NSUUID UUID].UUIDString;
  i[@"id"] = fid; i[@"name"] = path.lastPathComponent; i[@"out"] = @(isOutput);
  i[@"size"] = @([[[NSFileManager defaultManager] attributesOfItemAtPath:path error:nil] fileSize]);
  i[@"ext"] = path.pathExtension.uppercaseString ?: @"";
  BOOL isPDF = [path.pathExtension.lowercaseString isEqualToString:@"pdf"];
  if (!isPDF) {
    NSData *head = [[NSFileHandle fileHandleForReadingAtPath:path] readDataOfLength:5];
    isPDF = head.length == 5 && memcmp(head.bytes, "%PDF-", 5) == 0;
  }
  if (isPDF) {
    i[@"kind"] = @"pdf";
    CGPDFDocumentRef doc = CGPDFDocumentCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path]);
    if (doc) {
      BOOL enc = CGPDFDocumentIsEncrypted(doc);
      BOOL locked = enc && !CGPDFDocumentIsUnlocked(doc) && !CGPDFDocumentUnlockWithPassword(doc, "");
      i[@"locked"] = @(locked);
      i[@"restricted"] = @(enc && !locked);
      i[@"pages"] = @(locked ? 0 : CGPDFDocumentGetNumberOfPages(doc));
      CGPDFDocumentRelease(doc);
    } else { i[@"bad"] = @YES; i[@"pages"] = @0; }
  } else {
    CGImageSourceRef src = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], NULL);
    if (src && CGImageSourceGetType(src) && CGImageSourceGetCount(src) > 0) {
      i[@"kind"] = @"image";
      NSDictionary *p = (__bridge_transfer NSDictionary *)CGImageSourceCopyPropertiesAtIndex(src, 0, NULL);
      NSInteger w = [p[(id)kCGImagePropertyPixelWidth] integerValue], h = [p[(id)kCGImagePropertyPixelHeight] integerValue];
      NSInteger o = [p[(id)kCGImagePropertyOrientation] integerValue];
      if (o >= 5 && o <= 8) { NSInteger t = w; w = h; h = t; }
      i[@"w"] = @(w); i[@"h"] = @(h);
      NSDictionary *f = TFormatForUTI((__bridge NSString *)CGImageSourceGetType(src));
      if (f) i[@"ext"] = f[@"ext"];
      if (CGImageSourceGetCount(src) > 1) i[@"frames"] = @(CGImageSourceGetCount(src));
    } else { i[@"kind"] = @"other"; }
    if (src) CFRelease(src);
  }
  NSString *thumb = [i[@"kind"] isEqualToString:@"other"] || [i[@"locked"] boolValue] ? nil : TThumbDataURL(path, isPDF);
  if (thumb) i[@"thumb"] = thumb;
  @synchronized (TFiles()) { TFiles()[fid] = [@{ @"path": path, @"info": i } mutableCopy]; }
  return i;
}

/* ---------- الصيغ القابلة للكتابة على هذا الجهاز ---------- */
NSArray *TWritableFormats(void) {
  static NSArray *list; static dispatch_once_t o;
  dispatch_once(&o, ^{
    NSArray *known = @[
      @{ @"key": @"jpg",  @"ext": @"jpg",  @"uti": @"public.jpeg",        @"label": @"JPG",  @"lossy": @YES, @"alpha": @NO },
      @{ @"key": @"png",  @"ext": @"png",  @"uti": @"public.png",         @"label": @"PNG",  @"lossy": @NO,  @"alpha": @YES },
      @{ @"key": @"heic", @"ext": @"heic", @"uti": @"public.heic",        @"label": @"HEIC", @"lossy": @YES, @"alpha": @YES },
      @{ @"key": @"webp", @"ext": @"webp", @"uti": @"org.webmproject.webp", @"label": @"WEBP", @"lossy": @YES, @"alpha": @YES },
      @{ @"key": @"tiff", @"ext": @"tiff", @"uti": @"public.tiff",        @"label": @"TIFF", @"lossy": @NO,  @"alpha": @YES },
      @{ @"key": @"gif",  @"ext": @"gif",  @"uti": @"com.compuserve.gif", @"label": @"GIF",  @"lossy": @NO,  @"alpha": @YES },
      @{ @"key": @"bmp",  @"ext": @"bmp",  @"uti": @"com.microsoft.bmp",  @"label": @"BMP",  @"lossy": @NO,  @"alpha": @NO },
      @{ @"key": @"jp2",  @"ext": @"jp2",  @"uti": @"public.jpeg-2000",   @"label": @"JPEG 2000", @"lossy": @YES, @"alpha": @YES },
    ];
    NSArray *can = (__bridge_transfer NSArray *)CGImageDestinationCopyTypeIdentifiers();
    NSMutableArray *m = [NSMutableArray array];
    for (NSDictionary *k in known) if ([can containsObject:k[@"uti"]]) [m addObject:k];
    list = m;
  });
  return list;
}
NSDictionary *TFormatForKey(NSString *key) {
  for (NSDictionary *f in TWritableFormats()) if ([f[@"key"] isEqualToString:key]) return f;
  return nil;
}
NSDictionary *TFormatForUTI(NSString *uti) {
  for (NSDictionary *f in TWritableFormats()) if ([f[@"uti"] isEqualToString:uti]) return f;
  if ([uti isEqualToString:@"public.heif"]) return @{ @"key": @"heic", @"ext": @"HEIF", @"uti": uti };
  NSString *ext = [UTType typeWithIdentifier:uti].preferredFilenameExtension;
  return ext ? @{ @"key": @"", @"ext": ext.uppercaseString, @"uti": uti } : nil;
}

/* ---------- الصور ---------- */
// يقرأ الصورة باتجاهها الصحيح، ويصغّرها لأقصى ضلع maxPx (0 = الحجم الأصلي)، ويملأ الشفافية بالأبيض عند الطلب
CGImageRef TLoadImage(NSString *path, NSInteger maxPx, BOOL flattenWhite, CGSize *origSize) {
  CGImageSourceRef src = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], NULL);
  if (!src) return NULL;
  NSDictionary *p = (__bridge_transfer NSDictionary *)CGImageSourceCopyPropertiesAtIndex(src, 0, NULL);
  NSInteger w = [p[(id)kCGImagePropertyPixelWidth] integerValue], h = [p[(id)kCGImagePropertyPixelHeight] integerValue];
  NSInteger longest = MAX(w, h);
  if (origSize) *origSize = CGSizeMake(w, h);
  NSInteger target = (maxPx > 0 && maxPx < longest) ? maxPx : longest;
  if (target <= 0) target = 4096;
  // حد أمان للذاكرة: 60 مليون بكسل
  double area = (double)w * h * ((double)target / MAX(longest, 1)) * ((double)target / MAX(longest, 1));
  if (area > 60e6) target = (NSInteger)(target * sqrt(60e6 / area));
  NSDictionary *o = @{ (id)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
                       (id)kCGImageSourceCreateThumbnailWithTransform: @YES,
                       (id)kCGImageSourceShouldCacheImmediately: @YES,
                       (id)kCGImageSourceThumbnailMaxPixelSize: @(target) };
  CGImageRef img = CGImageSourceCreateThumbnailAtIndex(src, 0, (__bridge CFDictionaryRef)o);
  CFRelease(src);
  if (!img || !flattenWhite) return img;
  CGImageAlphaInfo ai = CGImageGetAlphaInfo(img);
  if (ai == kCGImageAlphaNone || ai == kCGImageAlphaNoneSkipLast || ai == kCGImageAlphaNoneSkipFirst) return img;
  size_t iw = CGImageGetWidth(img), ih = CGImageGetHeight(img);
  CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
  CGContextRef c = CGBitmapContextCreate(NULL, iw, ih, 8, 0, cs, kCGImageAlphaNoneSkipLast);
  CGColorSpaceRelease(cs);
  if (!c) return img;
  CGContextSetRGBFillColor(c, 1, 1, 1, 1); CGContextFillRect(c, CGRectMake(0, 0, iw, ih));
  CGContextDrawImage(c, CGRectMake(0, 0, iw, ih), img);
  CGImageRef flat = CGBitmapContextCreateImage(c);
  CGContextRelease(c); CGImageRelease(img);
  return flat;
}

BOOL TWriteImage(CGImageRef img, NSString *path, NSString *uti, double quality, NSDictionary *meta) {
  CGImageDestinationRef d = CGImageDestinationCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], (__bridge CFStringRef)uti, 1, NULL);
  if (!d) return NO;
  NSMutableDictionary *props = meta ? [meta mutableCopy] : [NSMutableDictionary dictionary];
  props[(id)kCGImageDestinationLossyCompressionQuality] = @(quality);
  props[(id)kCGImagePropertyOrientation] = @1;
  CGImageDestinationAddImage(d, img, (__bridge CFDictionaryRef)props);
  BOOL ok = CGImageDestinationFinalize(d);
  CFRelease(d);
  return ok;
}

NSData *TJPEGData(CGImageRef img, double quality) {
  NSMutableData *data = [NSMutableData data];
  CGImageDestinationRef d = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)data, CFSTR("public.jpeg"), 1, NULL);
  if (!d) return nil;
  CGImageDestinationAddImage(d, img, (__bridge CFDictionaryRef)@{ (id)kCGImageDestinationLossyCompressionQuality: @(quality) });
  BOOL ok = CGImageDestinationFinalize(d); CFRelease(d);
  return ok ? data : nil;
}

NSString *TThumbDataURL(NSString *path, BOOL isPDF) {
  CGImageRef img = NULL;
  if (isPDF) {
    PDFDocument *doc = [[PDFDocument alloc] initWithURL:[NSURL fileURLWithPath:path]];
    PDFPage *pg = doc.pageCount ? [doc pageAtIndex:0] : nil;
    UIImage *u = [pg thumbnailOfSize:CGSizeMake(220, 220) forBox:kPDFDisplayBoxCropBox];
    if (u.CGImage) img = CGImageRetain(u.CGImage);
  } else {
    img = TLoadImage(path, 220, YES, NULL);
  }
  if (!img) return nil;
  NSData *d = TJPEGData(img, 0.7); CGImageRelease(img);
  return d ? [@"data:image/jpeg;base64," stringByAppendingString:[d base64EncodedStringWithOptions:0]] : nil;
}

/* ---------- فتح البي دي إف ---------- */
PDFDocument *TOpenPDF(NSString *path, NSString *password, NSString **err) {
  PDFDocument *doc = [[PDFDocument alloc] initWithURL:[NSURL fileURLWithPath:path]];
  if (!doc) { if (err) *err = @"الملف تالف أو ليس بي دي إف"; return nil; }
  if (doc.isLocked && ![doc unlockWithPassword:password ?: @""]) {
    if (err) *err = password.length ? @"كلمة السر غير صحيحة" : @"الملف مقفول ويحتاج كلمة سر";
    return nil;
  }
  return doc;
}
