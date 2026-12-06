// محوّل — عمليات البي دي إف: إلى صور، صور إلى بي دي إف، دمج، تقسيم، فتح القفل، القفل، التصغير
#import "Common.h"

static NSString *Base(NSDictionary *f) { return [f[@"name"] stringByDeletingPathExtension]; }

// "1-3, 5, 8-" ← مجموعة صفحات (من صفر). فارغ = الكل
static NSIndexSet *ParseRange(NSString *s, NSUInteger count) {
  NSMutableIndexSet *set = [NSMutableIndexSet indexSet];
  s = [[s ?: @"" stringByReplacingOccurrencesOfString:@"،" withString:@","] stringByReplacingOccurrencesOfString:@" " withString:@""];
  if (!s.length) { [set addIndexesInRange:NSMakeRange(0, count)]; return set; }
  for (NSString *part in [s componentsSeparatedByString:@","]) {
    if (!part.length) continue;
    NSArray *ab = [part componentsSeparatedByString:@"-"];
    NSInteger a = [ab[0] integerValue], b = ab.count > 1 ? ([ab[1] length] ? [ab[1] integerValue] : (NSInteger)count) : a;
    if (!a) a = 1;
    if (a > b) { NSInteger t = a; a = b; b = t; }
    for (NSInteger p = MAX(a, 1); p <= MIN(b, (NSInteger)count); p++) [set addIndex:p - 1];
  }
  return set;
}

// يرسم الصفحة صورة بدقة معيّنة (نقطة لكل بوصة)
static CGImageRef RenderPage(PDFPage *pg, double dpi) CF_RETURNS_RETAINED;
static CGImageRef RenderPage(PDFPage *pg, double dpi) {
  CGRect r = [pg boundsForBox:kPDFDisplayBoxCropBox];
  CGFloat w = r.size.width, h = r.size.height;
  if (pg.rotation % 180 != 0) { CGFloat t = w; w = h; h = t; }
  double scale = dpi / 72.0;
  double px = w * scale * h * scale;
  if (px > 40e6) scale *= sqrt(40e6 / px);  // حد أمان للذاكرة
  CGSize sz = CGSizeMake(MAX(1, round(w * scale)), MAX(1, round(h * scale)));
  UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
  fmt.scale = 1; fmt.opaque = YES;
  UIImage *img = [[[UIGraphicsImageRenderer alloc] initWithSize:sz format:fmt] imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
    CGContextRef c = ctx.CGContext;
    CGContextSetRGBFillColor(c, 1, 1, 1, 1); CGContextFillRect(c, CGRectMake(0, 0, sz.width, sz.height));
    CGContextSaveGState(c);
    CGContextTranslateCTM(c, 0, sz.height); CGContextScaleCTM(c, sz.width / w, -sz.height / h);
    [pg drawWithBox:kPDFDisplayBoxCropBox toContext:c];
    CGContextRestoreGState(c);
  }];
  return CGImageRetain(img.CGImage);
}

// يضيف صفحة صورة (بيانات جي بي إي جي تُخزّن كما هي) إلى سياق بي دي إف
static void AddJPEGPage(CGContextRef pdf, NSData *jpg, CGRect page, CGRect draw) {
  CGDataProviderRef dp = CGDataProviderCreateWithCFData((__bridge CFDataRef)jpg);
  CGImageRef im = CGImageCreateWithJPEGDataProvider(dp, NULL, true, kCGRenderingIntentDefault);
  CGDataProviderRelease(dp);
  CGContextBeginPage(pdf, &page);
  if (!CGRectEqualToRect(page, draw)) { CGContextSetRGBFillColor(pdf, 1, 1, 1, 1); CGContextFillRect(pdf, page); }
  if (im) { CGContextDrawImage(pdf, draw, im); CGImageRelease(im); }
  CGContextEndPage(pdf);
}

static BOOL WriteDoc(PDFDocument *d, NSString *path, NSDictionary *opts) {
  return opts ? [d writeToFile:path withOptions:opts] : [d writeToFile:path];
}
static NSUInteger FileSize(NSString *p) { return (NSUInteger)[[[NSFileManager defaultManager] attributesOfItemAtPath:p error:nil] fileSize]; }

NSDictionary *TRunPDF(NSString *tool, NSArray *files, NSDictionary *o, TProgress prog) {
  NSMutableArray *outs = [NSMutableArray array];
  NSMutableArray *notes = [NSMutableArray array];
  NSString *dir = TOutDir();
  NSInteger total = files.count, done = 0;

  /* ----- صور وملفات ← بي دي إف واحد ----- */
  if ([tool isEqualToString:@"img2pdf"]) {
    NSString *pageKind = o[@"page"] ?: @"fit";
    BOOL margin = [o[@"margin"] boolValue];
    double q = [o[@"quality"] doubleValue] ?: 0.85;
    NSInteger maxPx = [o[@"maxPx"] integerValue];
    NSString *name = [o[@"name"] length] ? o[@"name"] : [NSString stringWithFormat:@"%@ وغيرها", Base(files[0])];
    if (files.count == 1) name = Base(files[0]);
    NSString *out = TUniquePath(dir, [name stringByAppendingPathExtension:@"pdf"]);
    CGContextRef pdf = CGPDFContextCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:out], NULL, NULL);
    if (!pdf) return @{ @"error": @"تعذّر إنشاء الملف" };
    for (NSDictionary *f in files) {
      @autoreleasepool {
        if ([f[@"kind"] isEqualToString:@"pdf"]) {
          NSString *err; PDFDocument *d = TOpenPDF(f[@"path"], f[@"password"], &err);
          if (!d) { [notes addObject:[NSString stringWithFormat:@"%@: %@", f[@"name"], err]]; continue; }
          for (NSUInteger i = 0; i < d.pageCount; i++) @autoreleasepool {
            PDFPage *pg = [d pageAtIndex:i];
            CGRect r = [pg boundsForBox:kPDFDisplayBoxCropBox];
            CGFloat w = r.size.width, h = r.size.height;
            if (pg.rotation % 180 != 0) { CGFloat t = w; w = h; h = t; }
            CGRect box = CGRectMake(0, 0, w, h);
            CGContextBeginPage(pdf, &box);
            CGContextSaveGState(pdf);
            // تحويل يراعي دوران الصفحة
            CGContextTranslateCTM(pdf, w / 2, h / 2);
            CGContextRotateCTM(pdf, -pg.rotation * M_PI / 180);
            CGContextTranslateCTM(pdf, -r.size.width / 2 - r.origin.x, -r.size.height / 2 - r.origin.y);
            CGPDFPageRef cp = pg.pageRef;
            if (cp) CGContextDrawPDFPage(pdf, cp);
            CGContextRestoreGState(pdf);
            CGContextEndPage(pdf);
          }
        } else {
          CGImageRef img = TLoadImage(f[@"path"], maxPx, YES, NULL);
          if (!img) { [notes addObject:[NSString stringWithFormat:@"%@: تعذّرت قراءة الصورة", f[@"name"]]]; continue; }
          CGFloat iw = CGImageGetWidth(img), ih = CGImageGetHeight(img);
          NSData *jpg = TJPEGData(img, q); CGImageRelease(img);
          CGRect page, draw;
          if ([pageKind isEqualToString:@"fit"]) {
            // الصفحة بحجم الصورة (بحد أقصى عرض A3 تقريباً بالنقاط)
            CGFloat s = MIN(1.0, 1190.0 / MAX(iw, ih)); if (s < 0.24) s = 0.24;
            CGFloat pad = margin ? 24 : 0;
            page = CGRectMake(0, 0, iw * s + pad * 2, ih * s + pad * 2);
            draw = CGRectMake(pad, pad, iw * s, ih * s);
          } else {
            CGSize ps = [pageKind isEqualToString:@"letter"] ? CGSizeMake(612, 792) : CGSizeMake(595.28, 841.89);
            if (iw > ih) ps = CGSizeMake(ps.height, ps.width);  // اتجاه الصفحة حسب الصورة
            page = CGRectMake(0, 0, ps.width, ps.height);
            CGFloat pad = margin ? 28 : 0;
            CGFloat s = MIN((ps.width - pad * 2) / iw, (ps.height - pad * 2) / ih);
            draw = CGRectMake((ps.width - iw * s) / 2, (ps.height - ih * s) / 2, iw * s, ih * s);
          }
          AddJPEGPage(pdf, jpg, page, draw);
        }
      }
      if (prog) prog(++done, total);
    }
    CGPDFContextClose(pdf); CGContextRelease(pdf);
    [outs addObject:out];
  }

  /* ----- دمج ----- */
  else if ([tool isEqualToString:@"merge"]) {
    PDFDocument *m = [PDFDocument new];
    for (NSDictionary *f in files) {
      @autoreleasepool {
        NSString *err; PDFDocument *d = TOpenPDF(f[@"path"], f[@"password"], &err);
        if (!d) { [notes addObject:[NSString stringWithFormat:@"%@: %@", f[@"name"], err]]; continue; }
        for (NSUInteger i = 0; i < d.pageCount; i++) [m insertPage:[[d pageAtIndex:i] copy] atIndex:m.pageCount];
      }
      if (prog) prog(++done, total);
    }
    if (!m.pageCount) return @{ @"error": notes.count ? [notes componentsJoinedByString:@"\n"] : @"لا توجد صفحات" };
    NSString *name = [o[@"name"] length] ? o[@"name"] : [NSString stringWithFormat:@"%@ - مدموج", Base(files[0])];
    NSString *out = TUniquePath(dir, [name stringByAppendingPathExtension:@"pdf"]);
    if (!WriteDoc(m, out, nil)) return @{ @"error": @"تعذّر حفظ الملف المدموج" };
    [outs addObject:out];
  }

  /* ----- الملف الواحد: تقسيم، إلى صور، فتح، قفل، تصغير ----- */
  else {
    for (NSDictionary *f in files) {
      @autoreleasepool {
        NSString *err; PDFDocument *d = nil;
        if ([tool isEqualToString:@"unlock"]) d = TOpenPDF(f[@"path"], [o[@"password"] length] ? o[@"password"] : f[@"password"], &err);
        else d = TOpenPDF(f[@"path"], f[@"password"], &err);
        if (!d) { [notes addObject:[NSString stringWithFormat:@"%@: %@", f[@"name"], err]]; if (prog) prog(++done, total); continue; }
        NSUInteger n = d.pageCount;

        if ([tool isEqualToString:@"pdf2img"]) {
          NSDictionary *fmt = TFormatForKey(o[@"fmt"]) ?: TFormatForKey(@"jpg");
          double dpi = [o[@"dpi"] doubleValue] ?: 150, q = [o[@"quality"] doubleValue] ?: 0.9;
          NSIndexSet *set = ParseRange(o[@"range"], n);
          __block NSUInteger k = 0;
          [set enumerateIndexesUsingBlock:^(NSUInteger i, BOOL *stop) {
            @autoreleasepool {
              CGImageRef img = RenderPage([d pageAtIndex:i], dpi);
              NSString *nm = n == 1 ? Base(f) : [NSString stringWithFormat:@"%@ - صفحة %lu", Base(f), (unsigned long)i + 1];
              NSString *out = TUniquePath(dir, [nm stringByAppendingPathExtension:fmt[@"ext"]]);
              if (img && TWriteImage(img, out, fmt[@"uti"], q, nil)) [outs addObject:out];
              if (img) CGImageRelease(img);
              k++;
              if (prog && files.count == 1) prog(k, set.count);
            }
          }];
        }
        else if ([tool isEqualToString:@"split"]) {
          NSString *mode = o[@"mode"] ?: @"each";
          NSMutableArray *groups = [NSMutableArray array];   // كل مجموعة = ملف ناتج
          if ([mode isEqualToString:@"range"]) {
            NSIndexSet *set = ParseRange(o[@"range"], n);
            if (set.count) [groups addObject:set];
          } else {
            NSUInteger every = [mode isEqualToString:@"every"] ? MAX(1, [o[@"every"] integerValue]) : 1;
            for (NSUInteger i = 0; i < n; i += every) [groups addObject:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(i, MIN(every, n - i))]];
          }
          for (NSIndexSet *g in groups) @autoreleasepool {
            PDFDocument *nd = [PDFDocument new];
            [g enumerateIndexesUsingBlock:^(NSUInteger i, BOOL *s) { [nd insertPage:[[d pageAtIndex:i] copy] atIndex:nd.pageCount]; }];
            NSString *label = g.count == 1 ? [NSString stringWithFormat:@"صفحة %lu", (unsigned long)g.firstIndex + 1]
                                           : [NSString stringWithFormat:@"صفحات %lu-%lu", (unsigned long)g.firstIndex + 1, (unsigned long)g.lastIndex + 1];
            NSString *out = TUniquePath(dir, [[NSString stringWithFormat:@"%@ - %@", Base(f), label] stringByAppendingPathExtension:@"pdf"]);
            if (WriteDoc(nd, out, nil)) [outs addObject:out];
          }
        }
        else if ([tool isEqualToString:@"unlock"]) {
          NSString *out = TUniquePath(dir, [[NSString stringWithFormat:@"%@ - بدون قفل", Base(f)] stringByAppendingPathExtension:@"pdf"]);
          PDFDocument *nd = [PDFDocument new];
          for (NSUInteger i = 0; i < n; i++) [nd insertPage:[[d pageAtIndex:i] copy] atIndex:nd.pageCount];
          BOOL ok = WriteDoc(nd, out, nil);
          PDFDocument *check = ok ? [[PDFDocument alloc] initWithURL:[NSURL fileURLWithPath:out]] : nil;
          if (!check || check.isEncrypted || check.pageCount != n) {
            // طريقة احتياطية: إعادة رسم الصفحات في ملف جديد غير مشفّر
            TLog(@"unlock fallback for %@", f[@"name"]);
            [[NSFileManager defaultManager] removeItemAtPath:out error:nil];
            CGContextRef pdf = CGPDFContextCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:out], NULL, NULL);
            for (NSUInteger i = 0; i < n && pdf; i++) @autoreleasepool {
              PDFPage *pg = [d pageAtIndex:i];
              CGRect r = [pg boundsForBox:kPDFDisplayBoxMediaBox];
              CGRect box = (pg.rotation % 180 != 0) ? CGRectMake(0, 0, r.size.height, r.size.width) : CGRectMake(0, 0, r.size.width, r.size.height);
              CGContextBeginPage(pdf, &box);
              [pg drawWithBox:kPDFDisplayBoxMediaBox toContext:pdf];
              CGContextEndPage(pdf);
            }
            if (pdf) { CGPDFContextClose(pdf); CGContextRelease(pdf); }
          }
          if ([[NSFileManager defaultManager] fileExistsAtPath:out]) [outs addObject:out];
        }
        else if ([tool isEqualToString:@"lock"]) {
          NSString *pw = o[@"password"];
          if (!pw.length) return @{ @"error": @"اكتب كلمة السر أولاً" };
          NSString *out = TUniquePath(dir, [[NSString stringWithFormat:@"%@ - مقفول", Base(f)] stringByAppendingPathExtension:@"pdf"]);
          if (WriteDoc(d, out, @{ PDFDocumentUserPasswordOption: pw, PDFDocumentOwnerPasswordOption: pw })) [outs addObject:out];
          else [notes addObject:[NSString stringWithFormat:@"%@: تعذّر القفل", f[@"name"]]];
        }
        else if ([tool isEqualToString:@"compress"]) {
          NSInteger level = [o[@"level"] integerValue] ?: 2;
          NSUInteger before = FileSize(f[@"path"]);
          NSString *out = TUniquePath(dir, [[NSString stringWithFormat:@"%@ - مصغّر", Base(f)] stringByAppendingPathExtension:@"pdf"]);
          BOOL ok = NO;
          if (level == 1) {
            // يحافظ على النص: يضغط الصور داخل الملف فقط
            if (&PDFDocumentSaveImagesAsJPEGOption != NULL && [[NSProcessInfo processInfo] isOperatingSystemAtLeastVersion:(NSOperatingSystemVersion){16, 4, 0}]) {
              ok = WriteDoc(d, out, @{ PDFDocumentSaveImagesAsJPEGOption: @YES, PDFDocumentOptimizeImagesForScreenOption: @YES });
            } else {
              [notes addObject:@"الضغط الخفيف يحتاج نظام 16.4 أو أحدث — استُخدم المستوى المتوسط"];
              level = 2;
            }
          }
          if (level >= 2) {
            double dpi = level == 2 ? 150 : level == 3 ? 110 : 80;
            double q = level == 2 ? 0.6 : level == 3 ? 0.45 : 0.32;
            CGContextRef pdf = CGPDFContextCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:out], NULL, NULL);
            for (NSUInteger i = 0; i < n && pdf; i++) @autoreleasepool {
              PDFPage *pg = [d pageAtIndex:i];
              CGRect r = [pg boundsForBox:kPDFDisplayBoxCropBox];
              CGFloat w = r.size.width, h = r.size.height;
              if (pg.rotation % 180 != 0) { CGFloat t = w; w = h; h = t; }
              CGImageRef img = RenderPage(pg, dpi);
              NSData *jpg = img ? TJPEGData(img, q) : nil;
              if (img) CGImageRelease(img);
              CGRect box = CGRectMake(0, 0, w, h);
              if (jpg) AddJPEGPage(pdf, jpg, box, box);
              if (prog && files.count == 1) prog(i + 1, n);
            }
            if (pdf) { CGPDFContextClose(pdf); CGContextRelease(pdf); ok = YES; }
          }
          NSUInteger after = ok ? FileSize(out) : 0;
          if (!ok || !after) { [notes addObject:[NSString stringWithFormat:@"%@: تعذّر التصغير", f[@"name"]]]; [[NSFileManager defaultManager] removeItemAtPath:out error:nil]; }
          else if (after >= before * 0.97) {
            [[NSFileManager defaultManager] removeItemAtPath:out error:nil];
            [notes addObject:[NSString stringWithFormat:@"%@: الملف مضغوط أصلاً ولم يصغر بهذا المستوى — جرّب مستوى أقوى", f[@"name"]]];
          } else [outs addObject:out];
        }
      }
      if (prog && files.count > 1) prog(++done, total);
    }
  }
  return @{ @"outputs": outs, @"note": [notes componentsJoinedByString:@"\n"] };
}
