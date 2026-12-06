// محوّل — عمليات الصور: تحويل الصيغة (ومنها صور الآيفون) وتصغير الحجم
#import "Common.h"

static NSUInteger FileSize(NSString *p) { return (NSUInteger)[[[NSFileManager defaultManager] attributesOfItemAtPath:p error:nil] fileSize]; }

// البيانات الوصفية للصورة الأصلية (التاريخ، الكاميرا...) مع حذف الموقع عند الطلب
static NSDictionary *SourceMeta(NSString *path, BOOL keep, BOOL keepGPS) {
  if (!keep) return nil;
  CGImageSourceRef src = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], NULL);
  if (!src) return nil;
  NSMutableDictionary *p = [(__bridge_transfer NSDictionary *)CGImageSourceCopyPropertiesAtIndex(src, 0, NULL) mutableCopy];
  CFRelease(src);
  NSMutableDictionary *m = [NSMutableDictionary dictionary];
  for (id k in @[(id)kCGImagePropertyExifDictionary, (id)kCGImagePropertyTIFFDictionary, (id)kCGImagePropertyIPTCDictionary])
    if (p[k]) m[k] = p[k];
  if (keepGPS && p[(id)kCGImagePropertyGPSDictionary]) m[(id)kCGImagePropertyGPSDictionary] = p[(id)kCGImagePropertyGPSDictionary];
  NSMutableDictionary *tiff = [m[(id)kCGImagePropertyTIFFDictionary] mutableCopy];
  if (tiff) { tiff[(id)kCGImagePropertyTIFFOrientation] = @1; m[(id)kCGImagePropertyTIFFDictionary] = tiff; }
  return m;
}

NSDictionary *TRunImage(NSString *tool, NSArray *files, NSDictionary *o, TProgress prog) {
  NSMutableArray *outs = [NSMutableArray array];
  NSMutableArray *notes = [NSMutableArray array];
  NSString *dir = TOutDir();
  BOOL compress = [tool isEqualToString:@"imgcompress"];
  double q = [o[@"quality"] doubleValue] ?: (compress ? 0.7 : 0.92);
  NSInteger maxPx = [o[@"maxPx"] integerValue];
  BOOL keepMeta = o[@"keepMeta"] ? [o[@"keepMeta"] boolValue] : YES;
  BOOL keepGPS = [o[@"keepGPS"] boolValue];
  NSUInteger totalBefore = 0, totalAfter = 0;
  NSInteger done = 0, unchanged = 0;

  for (NSDictionary *f in files) {
    @autoreleasepool {
      NSString *path = f[@"path"];
      CGImageSourceRef src = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], NULL);
      NSString *srcUTI = src && CGImageSourceGetType(src) ? [(__bridge NSString *)CGImageSourceGetType(src) copy] : nil;
      size_t frames = src ? CGImageSourceGetCount(src) : 0;
      if (src) CFRelease(src);
      if (!srcUTI) { [notes addObject:[NSString stringWithFormat:@"%@: ليست صورة مدعومة", f[@"name"]]]; if (prog) prog(++done, files.count); continue; }

      // الصيغة الناتجة
      NSString *key = o[@"fmt"] ?: @"same";
      NSDictionary *fmt = [key isEqualToString:@"same"] ? TFormatForUTI(srcUTI) : TFormatForKey(key);
      if (!fmt || ![fmt[@"key"] length] || !TFormatForKey(fmt[@"key"])) {
        if ([key isEqualToString:@"same"]) [notes addObject:[NSString stringWithFormat:@"%@: صيغته لا تُحفظ على الجهاز فحُوّل إلى JPG", f[@"name"]]];
        fmt = TFormatForKey(@"jpg");
      }
      fmt = TFormatForKey(fmt[@"key"]);
      if (frames > 1 && ![fmt[@"key"] isEqualToString:@"gif"]) [notes addObject:[NSString stringWithFormat:@"%@: صورة متحركة — حُفظ أول إطار فقط", f[@"name"]]];

      BOOL needWhite = ![fmt[@"alpha"] boolValue];
      CGSize orig = CGSizeZero;
      CGImageRef img = TLoadImage(path, maxPx, needWhite, &orig);
      if (!img) { [notes addObject:[NSString stringWithFormat:@"%@: تعذّرت قراءة الصورة", f[@"name"]]]; if (prog) prog(++done, files.count); continue; }

      NSString *base = [f[@"name"] stringByDeletingPathExtension];
      NSString *suffix = compress ? @" - مصغّرة" : @"";
      NSString *out = TUniquePath(dir, [[base stringByAppendingString:suffix] stringByAppendingPathExtension:fmt[@"ext"]]);
      BOOL ok = TWriteImage(img, out, fmt[@"uti"], q, SourceMeta(path, keepMeta, keepGPS));
      CGImageRelease(img);
      if (!ok) { [notes addObject:[NSString stringWithFormat:@"%@: تعذّر الحفظ", f[@"name"]]]; if (prog) prog(++done, files.count); continue; }

      NSUInteger before = FileSize(path), after = FileSize(out);
      // في التصغير: إذا لم تصغر الصورة (نفس الصيغة ونفس الأبعاد) نحتفظ بالأصل بدل ملف أكبر
      if (compress && after >= before && [fmt[@"uti"] isEqualToString:srcUTI]) {
        [[NSFileManager defaultManager] removeItemAtPath:out error:nil];
        [[NSFileManager defaultManager] copyItemAtPath:path toPath:out error:nil];
        after = before; unchanged++;
      }
      totalBefore += before; totalAfter += after;
      [outs addObject:out];
      TLog(@"%@ %@ %lu -> %lu", tool, f[@"name"], (unsigned long)before, (unsigned long)after);
    }
    if (prog) prog(++done, files.count);
  }
  if (unchanged) [notes addObject:[NSString stringWithFormat:@"%ld صورة مضغوطة أصلاً بقيت كما هي — جرّب جودة أقل أو أبعاداً أصغر أو صيغة HEIC", (long)unchanged]];
  return @{ @"outputs": outs, @"note": [notes componentsJoinedByString:@"\n"],
            @"before": @(totalBefore), @"after": @(totalAfter) };
}
