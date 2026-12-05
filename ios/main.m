// أبجد — غلاف أصلي بسيط: يعرض صفحات التطبيق من داخل الحزمة، ويحفظ التقدّم، ويسجّل صوت الأهل
#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>
#import <AVFoundation/AVFoundation.h>

static NSString *DocPath(NSString *name) {
  NSString *d = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
  return [d stringByAppendingPathComponent:name];
}
static NSString *VoiceDir(void) {
  NSString *p = DocPath(@"voices");
  [[NSFileManager defaultManager] createDirectoryAtPath:p withIntermediateDirectories:YES attributes:nil error:nil];
  return p;
}
// اسم ملف آمن من المفتاح (ترميز ست عشري)
static NSString *KeyFile(NSString *key) {
  NSData *d = [key dataUsingEncoding:NSUTF8StringEncoding];
  NSMutableString *s = [NSMutableString string];
  const unsigned char *b = d.bytes;
  for (NSUInteger i = 0; i < d.length; i++) [s appendFormat:@"%02x", b[i]];
  return [[VoiceDir() stringByAppendingPathComponent:s] stringByAppendingPathExtension:@"m4a"];
}
static NSString *FileKey(NSString *file) {
  NSString *hex = file.stringByDeletingPathExtension;
  NSMutableData *d = [NSMutableData data];
  for (NSUInteger i = 0; i + 1 < hex.length; i += 2) {
    unsigned int v; [[NSScanner scannerWithString:[hex substringWithRange:NSMakeRange(i, 2)]] scanHexInt:&v];
    unsigned char c = v; [d appendBytes:&c length:1];
  }
  return [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
}

/* ---------- تقديم ملفات الصفحة بعنوان ثابت ---------- */
@interface Scheme : NSObject <WKURLSchemeHandler>
@end
@implementation Scheme
- (void)webView:(WKWebView *)w startURLSchemeTask:(id<WKURLSchemeTask>)task {
  NSString *path = task.request.URL.path;
  if (path.length <= 1) path = @"/index.html";
  NSString *root = [[NSBundle mainBundle].resourcePath stringByAppendingPathComponent:@"web"];
  NSString *file = [root stringByAppendingPathComponent:[path stringByRemovingPercentEncoding]];
  NSData *data = [NSData dataWithContentsOfFile:file];
  if (!data) { [task didFailWithError:[NSError errorWithDomain:@"abjad" code:404 userInfo:nil]]; return; }
  NSDictionary *types = @{ @"html": @"text/html", @"js": @"text/javascript", @"css": @"text/css", @"woff2": @"font/woff2",
                           @"png": @"image/png", @"svg": @"image/svg+xml", @"mp3": @"audio/mpeg", @"m4a": @"audio/mp4" };
  NSString *mime = types[file.pathExtension.lowercaseString] ?: @"application/octet-stream";
  NSHTTPURLResponse *r = [[NSHTTPURLResponse alloc] initWithURL:task.request.URL statusCode:200 HTTPVersion:@"HTTP/1.1"
                          headerFields:@{ @"Content-Type": mime, @"Content-Length": [@(data.length) stringValue], @"Cache-Control": @"no-cache" }];
  [task didReceiveResponse:r]; [task didReceiveData:data]; [task didFinish];
}
- (void)webView:(WKWebView *)w stopURLSchemeTask:(id<WKURLSchemeTask>)task {}
@end

/* ---------- الشاشة الرئيسية ---------- */
@interface WebVC : UIViewController <WKScriptMessageHandler>
@property (nonatomic, strong) WKWebView *web;
@property (nonatomic, strong) AVAudioRecorder *recorder;
@property (nonatomic, strong) AVAudioPlayer *player;
@property (nonatomic, copy) NSString *recKey;
@end

@implementation WebVC
- (void)viewDidLoad {
  [super viewDidLoad];
  self.view.backgroundColor = [UIColor colorWithRed:1 green:0.973 blue:0.933 alpha:1];
  WKWebViewConfiguration *c = [WKWebViewConfiguration new];
  [c setURLSchemeHandler:[Scheme new] forURLScheme:@"abjad"];
  c.allowsInlineMediaPlayback = YES;
  c.mediaTypesRequiringUserActionForPlayback = WKAudiovisualMediaTypeNone;
  // نحقن التقدّم المحفوظ قبل تحميل الصفحة
  NSString *state = [NSString stringWithContentsOfFile:DocPath(@"state.json") encoding:NSUTF8StringEncoding error:nil] ?: @"";
  NSData *js = [NSJSONSerialization dataWithJSONObject:@[state] options:0 error:nil];
  NSString *src = [NSString stringWithFormat:@"window.__STATE=%@[0]||null;", [[NSString alloc] initWithData:js encoding:NSUTF8StringEncoding]];
  [c.userContentController addUserScript:[[WKUserScript alloc] initWithSource:src injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:YES]];
  [c.userContentController addScriptMessageHandler:self name:@"native"];

  self.web = [[WKWebView alloc] initWithFrame:self.view.bounds configuration:c];
  self.web.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
  self.web.opaque = NO; self.web.backgroundColor = self.view.backgroundColor;
  self.web.scrollView.bounces = NO;
  self.web.scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
  if (@available(iOS 16.4, *)) self.web.inspectable = NO;
  [self.view addSubview:self.web];
  [self.web loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:@"abjad://app/index.html"]]];
  [[AVAudioSession sharedInstance] setCategory:AVAudioSessionCategoryPlayback mode:AVAudioSessionModeDefault options:AVAudioSessionCategoryOptionMixWithOthers error:nil];
}
- (BOOL)prefersStatusBarHidden { return YES; }
- (BOOL)prefersHomeIndicatorAutoHidden { return YES; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskAll; }

- (void)reply:(id)msgId value:(id)v {
  NSData *d = [NSJSONSerialization dataWithJSONObject:@[v ?: [NSNull null]] options:0 error:nil];
  NSString *s = [NSString stringWithFormat:@"Native._cb(%@,%@[0])", msgId, [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding]];
  dispatch_async(dispatch_get_main_queue(), ^{ [self.web evaluateJavaScript:s completionHandler:nil]; });
}

- (void)userContentController:(WKUserContentController *)u didReceiveScriptMessage:(WKScriptMessage *)m {
  NSDictionary *b = m.body; if (![b isKindOfClass:NSDictionary.class]) return;
  NSString *cmd = b[@"cmd"]; id mid = b[@"id"] ?: @0; NSString *key = b[@"key"];
  AVAudioSession *ses = [AVAudioSession sharedInstance];

  if ([cmd isEqualToString:@"save"]) {
    [b[@"data"] writeToFile:DocPath(@"state.json") atomically:YES encoding:NSUTF8StringEncoding error:nil];
    [self reply:mid value:@YES];
  } else if ([cmd isEqualToString:@"list"]) {
    NSMutableArray *keys = [NSMutableArray array];
    for (NSString *f in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:VoiceDir() error:nil]) {
      NSString *k = FileKey(f); if (k) [keys addObject:k];
    }
    [self reply:mid value:keys];
  } else if ([cmd isEqualToString:@"play"]) {
    [self.player stop];
    [ses setCategory:AVAudioSessionCategoryPlayback mode:AVAudioSessionModeDefault options:AVAudioSessionCategoryOptionMixWithOthers error:nil];
    [ses setActive:YES error:nil];
    self.player = [[AVAudioPlayer alloc] initWithContentsOfURL:[NSURL fileURLWithPath:KeyFile(key)] error:nil];
    self.player.volume = 1; [self.player play];
    [self reply:mid value:@(self.player != nil)];
  } else if ([cmd isEqualToString:@"stopPlay"]) {
    [self.player stop]; [self reply:mid value:@YES];
  } else if ([cmd isEqualToString:@"del"]) {
    [[NSFileManager defaultManager] removeItemAtPath:KeyFile(key) error:nil]; [self reply:mid value:@YES];
  } else if ([cmd isEqualToString:@"rec"]) {
    [ses requestRecordPermission:^(BOOL ok) {
      dispatch_async(dispatch_get_main_queue(), ^{
        if (!ok) { [self reply:mid value:@NO]; return; }
        [self.player stop];
        [ses setCategory:AVAudioSessionCategoryPlayAndRecord mode:AVAudioSessionModeDefault
                 options:AVAudioSessionCategoryOptionDefaultToSpeaker | AVAudioSessionCategoryOptionAllowBluetooth error:nil];
        [ses setActive:YES error:nil];
        NSDictionary *set = @{ AVFormatIDKey: @(kAudioFormatMPEG4AAC), AVSampleRateKey: @44100, AVNumberOfChannelsKey: @1,
                               AVEncoderAudioQualityKey: @(AVAudioQualityHigh) };
        self.recKey = key;
        self.recorder = [[AVAudioRecorder alloc] initWithURL:[NSURL fileURLWithPath:KeyFile(key)] settings:set error:nil];
        BOOL started = [self.recorder record];
        [self reply:mid value:@(started)];
      });
    }];
  } else if ([cmd isEqualToString:@"stopRec"]) {
    [self.recorder stop]; self.recorder = nil;
    [ses setCategory:AVAudioSessionCategoryPlayback mode:AVAudioSessionModeDefault options:AVAudioSessionCategoryOptionMixWithOthers error:nil];
    NSString *k = self.recKey; self.recKey = nil;
    BOOL exists = k && [[NSFileManager defaultManager] fileExistsAtPath:KeyFile(k)];
    [self reply:mid value:exists ? k : [NSNull null]];
  }
}
@end

/* ---------- دورة حياة التطبيق ---------- */
@interface SceneDelegate : UIResponder <UIWindowSceneDelegate>
@property (nonatomic, strong) UIWindow *window;
@end
@implementation SceneDelegate
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)s options:(UISceneConnectionOptions *)o {
  self.window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
  self.window.rootViewController = [WebVC new];
  [self.window makeKeyAndVisible];
}
@end

@interface AppDelegate : UIResponder <UIApplicationDelegate>
@end
@implementation AppDelegate
- (BOOL)application:(UIApplication *)a didFinishLaunchingWithOptions:(NSDictionary *)o { return YES; }
- (UISceneConfiguration *)application:(UIApplication *)a configurationForConnectingSceneSession:(UISceneSession *)s options:(UISceneConnectionOptions *)o {
  UISceneConfiguration *c = [[UISceneConfiguration alloc] initWithName:@"Main" sessionRole:s.role];
  c.delegateClass = SceneDelegate.class; return c;
}
@end

int main(int argc, char *argv[]) {
  @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass(AppDelegate.class)); }
}
