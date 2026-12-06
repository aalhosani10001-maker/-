// محوّل — الغلاف الأصلي: يعرض الواجهة، ويختار الملفات، ويشغّل العمليات، ويشارك ويحفظ النتائج
#import "Common.h"
#import <WebKit/WebKit.h>
#import <PhotosUI/PhotosUI.h>
#import <Photos/Photos.h>
#import <QuickLook/QuickLook.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static NSMutableArray *gPendingIncoming;   // ملفات وصلت من تطبيق آخر قبل جاهزية الواجهة

static void CrashHandler(NSException *e) {
  NSString *p = [NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"last-crash.txt"];
  NSArray *st = e.callStackSymbols; if (st.count > 12) st = [st subarrayWithRange:NSMakeRange(0, 12)];
  NSString *s = [NSString stringWithFormat:@"%@: %@\n%@", e.name, e.reason, [st componentsJoinedByString:@"\n"]];
  [s writeToFile:p atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

// ينسخ ملفاً وارداً إلى مجلد الإدخال ويرجع المسار الجديد
static NSString *ImportFile(NSURL *url, NSString *name) {
  BOOL sec = [url startAccessingSecurityScopedResource];
  NSString *dir = [TInDir() stringByAppendingPathComponent:[NSUUID UUID].UUIDString];
  [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
  NSString *dest = [dir stringByAppendingPathComponent:name.length ? name : url.lastPathComponent];
  NSError *err = nil;
  [[NSFileManager defaultManager] copyItemAtURL:url toURL:[NSURL fileURLWithPath:dest] error:&err];
  if (sec) [url stopAccessingSecurityScopedResource];
  if (err) { TLog(@"import failed %@: %@", url.lastPathComponent, err.localizedDescription); return nil; }
  return dest;
}

/* ---------- تقديم ملفات الواجهة ---------- */
@interface Scheme : NSObject <WKURLSchemeHandler>
@end
@implementation Scheme
- (void)webView:(WKWebView *)w startURLSchemeTask:(id<WKURLSchemeTask>)task {
  NSString *path = task.request.URL.path;
  if (path.length <= 1) path = @"/index.html";
  NSString *root = [[NSBundle mainBundle].resourcePath stringByAppendingPathComponent:@"web"];
  NSString *file = [root stringByAppendingPathComponent:[path stringByRemovingPercentEncoding]];
  NSData *data = [NSData dataWithContentsOfFile:file];
  if (!data) { [task didFailWithError:[NSError errorWithDomain:@"tahweel" code:404 userInfo:nil]]; return; }
  NSDictionary *types = @{ @"html": @"text/html; charset=utf-8", @"js": @"text/javascript; charset=utf-8", @"css": @"text/css", @"svg": @"image/svg+xml", @"png": @"image/png" };
  NSString *mime = types[file.pathExtension.lowercaseString] ?: @"application/octet-stream";
  NSHTTPURLResponse *r = [[NSHTTPURLResponse alloc] initWithURL:task.request.URL statusCode:200 HTTPVersion:@"HTTP/1.1"
                          headerFields:@{ @"Content-Type": mime, @"Content-Length": [@(data.length) stringValue], @"Cache-Control": @"no-cache" }];
  [task didReceiveResponse:r]; [task didReceiveData:data]; [task didFinish];
}
- (void)webView:(WKWebView *)w stopURLSchemeTask:(id<WKURLSchemeTask>)task {}
@end

/* ---------- الشاشة الرئيسية ---------- */
@interface WebVC : UIViewController <WKScriptMessageHandler, PHPickerViewControllerDelegate, UIDocumentPickerDelegate, QLPreviewControllerDataSource>
@property (nonatomic, strong) WKWebView *web;
@property (nonatomic, strong) id pickId;
@property (nonatomic, strong) NSArray<NSURL *> *previewURLs;
@property (nonatomic, strong) dispatch_queue_t work;
@property (nonatomic, assign) BOOL ready;
@end

@implementation WebVC
- (void)viewDidLoad {
  [super viewDidLoad];
  self.work = dispatch_queue_create("tahweel.work", DISPATCH_QUEUE_SERIAL);
  self.view.backgroundColor = [UIColor systemGroupedBackgroundColor];
  WKWebViewConfiguration *c = [WKWebViewConfiguration new];
  [c setURLSchemeHandler:[Scheme new] forURLScheme:@"tahweel"];
  [c.userContentController addScriptMessageHandler:self name:@"native"];
  self.web = [[WKWebView alloc] initWithFrame:self.view.bounds configuration:c];
  self.web.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
  self.web.opaque = NO; self.web.backgroundColor = [UIColor clearColor];
  self.web.scrollView.backgroundColor = [UIColor clearColor];
  self.web.scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
  [self.view addSubview:self.web];
  [self.web loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:@"tahweel://app/index.html"]]];
}
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskAll; }

- (void)js:(NSString *)fn arg:(id)v {
  NSData *d = [NSJSONSerialization dataWithJSONObject:@[v ?: [NSNull null]] options:0 error:nil];
  NSString *s = [NSString stringWithFormat:@"%@(%@[0])", fn, [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding]];
  dispatch_async(dispatch_get_main_queue(), ^{ [self.web evaluateJavaScript:s completionHandler:nil]; });
}
- (void)reply:(id)mid value:(id)v {
  NSData *d = [NSJSONSerialization dataWithJSONObject:@[v ?: [NSNull null]] options:0 error:nil];
  NSString *s = [NSString stringWithFormat:@"Native._cb(%@,%@[0])", mid, [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding]];
  dispatch_async(dispatch_get_main_queue(), ^{ [self.web evaluateJavaScript:s completionHandler:nil]; });
}

- (void)incoming:(NSArray<NSURL *> *)urls {
  dispatch_async(self.work, ^{
    NSMutableArray *infos = [NSMutableArray array];
    for (NSURL *u in urls) { NSString *p = ImportFile(u, nil); if (p) [infos addObject:TRegister(p, NO)]; }
    if (!infos.count) return;
    dispatch_async(dispatch_get_main_queue(), ^{
      if (self.ready) [self js:@"App.onIncoming" arg:infos];
      else { if (!gPendingIncoming) gPendingIncoming = [NSMutableArray array]; [gPendingIncoming addObjectsFromArray:infos]; }
    });
  });
}

- (NSArray *)urlsFor:(NSArray *)ids {
  NSMutableArray *u = [NSMutableArray array];
  for (NSString *i in ids) { NSString *p = TPathFor(i); if (p) [u addObject:[NSURL fileURLWithPath:p]]; }
  return u;
}
- (void)present:(UIViewController *)vc {
  UIViewController *top = self; while (top.presentedViewController) top = top.presentedViewController;
  if (vc.popoverPresentationController) {
    vc.popoverPresentationController.sourceView = self.view;
    vc.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMaxY(self.view.bounds) - 80, 1, 1);
  }
  [top presentViewController:vc animated:YES completion:nil];
}

- (void)userContentController:(WKUserContentController *)u didReceiveScriptMessage:(WKScriptMessage *)m {
  NSDictionary *b = m.body; if (![b isKindOfClass:NSDictionary.class]) return;
  NSString *cmd = b[@"cmd"]; id mid = b[@"id"] ?: @0;
  NSDictionary *a = [b[@"args"] isKindOfClass:NSDictionary.class] ? b[@"args"] : @{};
  TLog(@"cmd %@", cmd);

  if ([cmd isEqualToString:@"ready"]) {
    self.ready = YES;
    NSMutableArray *fm = [NSMutableArray array];
    for (NSDictionary *f in TWritableFormats()) [fm addObject:@{ @"key": f[@"key"], @"label": f[@"label"], @"lossy": f[@"lossy"] }];
    NSArray *pend = gPendingIncoming ?: @[]; gPendingIncoming = nil;
    [self reply:mid value:@{ @"version": [NSBundle mainBundle].infoDictionary[@"CFBundleShortVersionString"],
                             @"ios": [UIDevice currentDevice].systemVersion, @"formats": fm, @"mac": @([NSProcessInfo processInfo].isMacCatalystApp), @"incoming": pend,
                             @"lightCompress": @([[NSProcessInfo processInfo] isOperatingSystemAtLeastVersion:(NSOperatingSystemVersion){16, 4, 0}]) }];
  }
  else if ([cmd isEqualToString:@"pickPhotos"]) {
    self.pickId = mid;
    PHPickerConfiguration *cfg = [[PHPickerConfiguration alloc] init];
    cfg.selectionLimit = 0; cfg.filter = [PHPickerFilter imagesFilter];
    cfg.preferredAssetRepresentationMode = PHPickerConfigurationAssetRepresentationModeCurrent;
    cfg.selection = PHPickerConfigurationSelectionOrdered;
    PHPickerViewController *p = [[PHPickerViewController alloc] initWithConfiguration:cfg];
    p.delegate = self; [self present:p];
  }
  else if ([cmd isEqualToString:@"pickFiles"]) {
    self.pickId = mid;
    NSString *t = a[@"types"] ?: @"any";
    NSArray *types = [t isEqualToString:@"pdf"] ? @[UTTypePDF] : [t isEqualToString:@"image"] ? @[UTTypeImage] : @[UTTypePDF, UTTypeImage];
    UIDocumentPickerViewController *p = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:types asCopy:YES];
    p.allowsMultipleSelection = YES; p.delegate = self; [self present:p];
  }
  else if ([cmd isEqualToString:@"forget"]) {
    for (NSString *i in a[@"ids"]) {
      NSString *p = TPathFor(i);
      if (p && [p hasPrefix:TInDir()]) [[NSFileManager defaultManager] removeItemAtPath:p.stringByDeletingLastPathComponent error:nil];
      @synchronized (TFiles()) { [TFiles() removeObjectForKey:i]; }
    }
    [self reply:mid value:@YES];
  }
  else if ([cmd isEqualToString:@"run"]) {
    NSString *tool = a[@"tool"]; NSDictionary *opts = a[@"opts"] ?: @{}; NSDictionary *pws = a[@"passwords"] ?: @{};
    NSMutableArray *files = [NSMutableArray array];
    for (NSString *i in a[@"ids"]) {
      NSDictionary *e; @synchronized (TFiles()) { e = [TFiles()[i] copy]; }
      if (!e) continue;
      [files addObject:@{ @"path": e[@"path"], @"name": e[@"info"][@"name"], @"kind": e[@"info"][@"kind"], @"password": pws[i] ?: @"" }];
    }
    if (!files.count) { [self reply:mid value:@{ @"error": @"اختر ملفات أولاً" }]; return; }
    [UIApplication sharedApplication].idleTimerDisabled = YES;
    dispatch_async(self.work, ^{
      __block UIBackgroundTaskIdentifier bg = UIBackgroundTaskInvalid;
      dispatch_sync(dispatch_get_main_queue(), ^{ bg = [[UIApplication sharedApplication] beginBackgroundTaskWithExpirationHandler:^{}]; });
      NSDictionary *r = nil;
      @try {
        TProgress prog = ^(NSInteger d, NSInteger t) { [self js:@"App.onProgress" arg:@[@(d), @(t)]]; };
        BOOL img = [tool isEqualToString:@"imgcompress"] || [tool isEqualToString:@"imgconvert"];
        r = img ? TRunImage(tool, files, opts, prog) : TRunPDF(tool, files, opts, prog);
      } @catch (NSException *e) {
        TLog(@"exception %@: %@", e.name, e.reason);
        r = @{ @"error": [NSString stringWithFormat:@"حدث خطأ: %@", e.reason] };
      }
      NSMutableDictionary *res = [r mutableCopy];
      NSMutableArray *infos = [NSMutableArray array];
      for (NSString *p in r[@"outputs"]) [infos addObject:TRegister(p, YES)];
      res[@"outputs"] = infos;
      TLog(@"run %@: %lu files -> %lu outputs %@", tool, (unsigned long)files.count, (unsigned long)infos.count, r[@"note"] ?: @"");
      [self reply:mid value:res];
      dispatch_async(dispatch_get_main_queue(), ^{
        [UIApplication sharedApplication].idleTimerDisabled = NO;
        if (bg != UIBackgroundTaskInvalid) [[UIApplication sharedApplication] endBackgroundTask:bg];
      });
    });
  }
  else if ([cmd isEqualToString:@"share"]) {
    UIActivityViewController *v = [[UIActivityViewController alloc] initWithActivityItems:[self urlsFor:a[@"ids"]] applicationActivities:nil];
    [self present:v]; [self reply:mid value:@YES];
  }
  else if ([cmd isEqualToString:@"saveFiles"]) {
    UIDocumentPickerViewController *p = [[UIDocumentPickerViewController alloc] initForExportingURLs:[self urlsFor:a[@"ids"]] asCopy:YES];
    [self present:p]; [self reply:mid value:@YES];
  }
  else if ([cmd isEqualToString:@"savePhotos"]) {
    NSArray *urls = [self urlsFor:a[@"ids"]];
    [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelAddOnly handler:^(PHAuthorizationStatus st) {
      if (st != PHAuthorizationStatusAuthorized && st != PHAuthorizationStatusLimited) { [self reply:mid value:@{ @"error": @"اسمح للتطبيق بإضافة الصور من الإعدادات" }]; return; }
      __block NSInteger n = 0;
      [[PHPhotoLibrary sharedPhotoLibrary] performChanges:^{
        for (NSURL *url in urls) {
          if ([url.pathExtension.lowercaseString isEqualToString:@"pdf"]) continue;
          if ([PHAssetChangeRequest creationRequestForAssetFromImageAtFileURL:url]) n++;
        }
      } completionHandler:^(BOOL ok, NSError *err) {
        if (err) TLog(@"save photos: %@", err.localizedDescription);
        [self reply:mid value:ok ? @{ @"saved": @(n) } : @{ @"error": @"تعذّر الحفظ في الصور" }];
      }];
    }];
  }
  else if ([cmd isEqualToString:@"preview"]) {
    self.previewURLs = [self urlsFor:a[@"ids"]];
    QLPreviewController *q = [QLPreviewController new];
    q.dataSource = self; q.currentPreviewItemIndex = [a[@"index"] integerValue];
    [self present:q]; [self reply:mid value:@YES];
  }
  else if ([cmd isEqualToString:@"outputs"]) {
    dispatch_async(self.work, ^{
      NSString *dir = TOutDir();
      NSArray *names = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:dir error:nil];
      NSMutableArray *list = [NSMutableArray array];
      NSMutableDictionary *byPath = [NSMutableDictionary dictionary];
      @synchronized (TFiles()) { for (NSString *k in TFiles()) byPath[TFiles()[k][@"path"]] = TFiles()[k][@"info"]; }
      for (NSString *nm in names) {
        if ([nm hasPrefix:@"."]) continue;
        NSString *p = [dir stringByAppendingPathComponent:nm];
        NSDictionary *info = byPath[p] ?: TRegister(p, YES);
        NSDate *dt = [[NSFileManager defaultManager] attributesOfItemAtPath:p error:nil].fileModificationDate;
        NSMutableDictionary *mi = [info mutableCopy]; mi[@"time"] = @(dt.timeIntervalSince1970);
        [list addObject:mi];
      }
      [list sortUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"time" ascending:NO]]];
      [self reply:mid value:list];
    });
  }
  else if ([cmd isEqualToString:@"deleteOutputs"]) {
    for (NSString *i in a[@"ids"]) {
      NSString *p = TPathFor(i);
      if (p && [p hasPrefix:TOutDir()]) [[NSFileManager defaultManager] removeItemAtPath:p error:nil];
      @synchronized (TFiles()) { [TFiles() removeObjectForKey:i]; }
    }
    [self reply:mid value:@YES];
  }
  else if ([cmd isEqualToString:@"diag"]) { [self reply:mid value:TDiagText()]; }
  else if ([cmd isEqualToString:@"copy"]) { [UIPasteboard generalPasteboard].string = a[@"text"] ?: @""; [self reply:mid value:@YES]; }
  else if ([cmd isEqualToString:@"haptic"]) {
    UINotificationFeedbackGenerator *g = [UINotificationFeedbackGenerator new];
    [g notificationOccurred:[a[@"type"] isEqualToString:@"error"] ? UINotificationFeedbackTypeError : UINotificationFeedbackTypeSuccess];
    [self reply:mid value:@YES];
  }
  else [self reply:mid value:@{ @"error": @"أمر غير معروف" }];
}

/* ----- اختيار من الصور (الأصل كما هو، ومنها صور الآيفون) ----- */
- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
  [picker dismissViewControllerAnimated:YES completion:nil];
  id mid = self.pickId; self.pickId = nil;
  if (!results.count) { [self reply:mid value:@[]]; return; }
  NSMutableArray *paths = [NSMutableArray array];
  for (NSUInteger i = 0; i < results.count; i++) [paths addObject:[NSNull null]];
  dispatch_group_t g = dispatch_group_create();
  [results enumerateObjectsUsingBlock:^(PHPickerResult *r, NSUInteger idx, BOOL *stop) {
    NSItemProvider *ip = r.itemProvider;
    NSString *typeId = nil;
    for (NSString *t in ip.registeredTypeIdentifiers) {
      UTType *ut = [UTType typeWithIdentifier:t];
      if (ut && [ut conformsToType:UTTypeImage]) { typeId = t; break; }
    }
    if (!typeId) return;
    dispatch_group_enter(g);
    [ip loadFileRepresentationForTypeIdentifier:typeId completionHandler:^(NSURL *url, NSError *err) {
      if (url) {
        NSString *ext = [UTType typeWithIdentifier:typeId].preferredFilenameExtension ?: url.pathExtension;
        NSString *nm = ip.suggestedName.length ? [ip.suggestedName stringByAppendingPathExtension:ext] : url.lastPathComponent;
        NSString *p = ImportFile(url, nm);
        if (p) @synchronized (paths) { paths[idx] = p; }
      } else TLog(@"photo load failed: %@", err.localizedDescription);
      dispatch_group_leave(g);
    }];
  }];
  dispatch_group_notify(g, self.work, ^{
    NSMutableArray *infos = [NSMutableArray array];
    for (id p in paths) if ([p isKindOfClass:NSString.class]) [infos addObject:TRegister(p, NO)];
    [self reply:mid value:infos];
  });
}

/* ----- اختيار من الملفات ----- */
- (void)documentPicker:(UIDocumentPickerViewController *)c didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
  id mid = self.pickId; self.pickId = nil;
  if (!mid) return;  // نافذة حفظ في الملفات
  dispatch_async(self.work, ^{
    NSMutableArray *infos = [NSMutableArray array];
    for (NSURL *u in urls) { NSString *p = ImportFile(u, nil); if (p) [infos addObject:TRegister(p, NO)]; }
    [self reply:mid value:infos];
  });
}
- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)c {
  id mid = self.pickId; self.pickId = nil;
  if (mid) [self reply:mid value:@[]];
}

/* ----- المعاينة ----- */
- (NSInteger)numberOfPreviewItemsInPreviewController:(QLPreviewController *)c { return self.previewURLs.count; }
- (id<QLPreviewItem>)previewController:(QLPreviewController *)c previewItemAtIndex:(NSInteger)i { return self.previewURLs[i]; }
@end

/* ---------- دورة حياة التطبيق ---------- */
@interface SceneDelegate : UIResponder <UIWindowSceneDelegate>
@property (nonatomic, strong) UIWindow *window;
@end
@implementation SceneDelegate
- (WebVC *)vc { return (WebVC *)self.window.rootViewController; }
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)s options:(UISceneConnectionOptions *)o {
  self.window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
  self.window.rootViewController = [WebVC new];
#if TARGET_OS_MACCATALYST
  ((UIWindowScene *)scene).sizeRestrictions.minimumSize = CGSizeMake(440, 640);
  ((UIWindowScene *)scene).title = @"محوّل";
#endif
  [self.window makeKeyAndVisible];
  if (o.URLContexts.count) [self scene:scene openURLContexts:o.URLContexts];
}
- (void)scene:(UIScene *)scene openURLContexts:(NSSet<UIOpenURLContext *> *)ctx {
  NSMutableArray *urls = [NSMutableArray array];
  for (UIOpenURLContext *c in ctx) if (c.URL.isFileURL) [urls addObject:c.URL];
  if (urls.count) [[self vc] incoming:urls];
}
@end

@interface AppDelegate : UIResponder <UIApplicationDelegate>
@end
@implementation AppDelegate
- (BOOL)application:(UIApplication *)a didFinishLaunchingWithOptions:(NSDictionary *)o {
  NSSetUncaughtExceptionHandler(&CrashHandler);
  // تنظيف ملفات الإدخال المؤقتة من المرات السابقة
  [[NSFileManager defaultManager] removeItemAtPath:TInDir() error:nil];
  return YES;
}
- (UISceneConfiguration *)application:(UIApplication *)a configurationForConnectingSceneSession:(UISceneSession *)s options:(UISceneConnectionOptions *)o {
  UISceneConfiguration *c = [[UISceneConfiguration alloc] initWithName:@"Main" sessionRole:s.role];
  c.delegateClass = SceneDelegate.class; return c;
}
@end

int main(int argc, char *argv[]) {
  @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass(AppDelegate.class)); }
}
