#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <WebKit/WebKit.h>
#import <objc/runtime.h>
@interface GTAVIntroView : UIView
@property (nonatomic, strong) AVPlayer *player;
@property (nonatomic, strong) AVPlayerLayer *playerLayer;
@property (nonatomic, strong) UIButton *skipBtn;
@property (nonatomic, assign) BOOL dismissed;
￼ (void)startWithURL:(NSURL *)url;
￼ (void)dismissIntro;
@end
static GTAVIntroView *gIntroView = nil;
static BOOL gIntroPlayed = NO;
static IMP gOrigLoadRequest = NULL;
@implementation GTAVIntroView
￼ (instancetype)initWithFrame:(CGRect)frame {
self = [super initWithFrame:frame];
if (self) {
self.backgroundColor = [UIColor blackColor];
self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
self.userInteractionEnabled = YES;
}
return self;
}
￼ (void)layoutSubviews {
[super layoutSubviews];
if (self.playerLayer) {
self.playerLayer.frame = self.bounds;
}
if (self.skipBtn) {
CGFloat safeTop = 18.0;
CGFloat safeRight = 20.0;
if (@available(iOS 11.0, *)) {
safeTop = MAX(safeTop, self.safeAreaInsets.top + 10.0);
safeRight = MAX(safeRight, self.safeAreaInsets.right + 14.0);
}
self.skipBtn.frame = CGRectMake(self.bounds.size.width - 116.0 - safeRight, safeTop, 116.0, 36.0);
}
}
￼ (void)startWithURL:(NSURL *)url {
NSError *err = nil;
[[AVAudioSession sharedInstance] setCategory:AVAudioSessionCategoryPlayback
withOptions:AVAudioSessionCategoryOptionMixWithOthers
error:&err];
[[AVAudioSession sharedInstance] setActive:YES error:&err];
AVPlayerItem *item = [AVPlayerItem playerItemWithURL:url];
self.player = [AVPlayer playerWithPlayerItem:item];
self.player.volume = 1.0;
self.playerLayer = [AVPlayerLayer playerLayerWithPlayer:self.player];
self.playerLayer.frame = self.bounds;
self.playerLayer.videoGravity = AVLayerVideoGravityResizeAspectFill;
[self.layer addSublayer:self.playerLayer];
UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
[btn setTitle:@"Bỏ qua ⏭" forState:UIControlStateNormal];
[btn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
btn.titleLabel.font = [UIFont boldSystemFontOfSize:13.0];
btn.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.55];
btn.layer.cornerRadius = 18.0;
btn.layer.borderWidth = 1.0;
btn.layer.borderColor = [UIColor colorWithRed:0.96 green:0.77 blue:0.26 alpha:0.85].CGColor;
[btn addTarget:self action:@selector(dismissIntro) forControlEvents:UIControlEventTouchUpInside];
[self addSubview:btn];
self.skipBtn = btn;
[[NSNotificationCenter defaultCenter] addObserver:self
selector:@selector(dismissIntro)
name:AVPlayerItemDidPlayToEndTimeNotification
object:item];
[[NSNotificationCenter defaultCenter] addObserver:self
selector:@selector(dismissIntro)
name:AVPlayerItemFailedToPlayToEndTimeNotification
object:item];
[self.player play];
// Tự động thoát sau tối đa 30 giây phòng trường hợp video lỗi
dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(30.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
[self dismissIntro];
});
}
￼ (void)dismissIntro {
if (self.dismissed) return;
self.dismissed = YES;
[[NSNotificationCenter defaultCenter] removeObserver:self];
[self.player pause];
self.player = nil;
[UIView animateWithDuration:0.35 animations:^{
self.alpha = 0.0;
} completion:^(BOOL finished) {
[self removeFromSuperview];
if (gIntroView == self) gIntroView = nil;
}];
}
@end
static UIWindow *GTAVFindKeyWindow(void) {
if (@available(iOS 13.0, *)) {
for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
if ([scene isKindOfClass:[UIWindowScene class]]) {
UIWindowScene *ws = (UIWindowScene *)scene;
for (UIWindow *w in ws.windows) {
if (w.isKeyWindow) return w;
}
if (ws.windows.firstObject) return ws.windows.firstObject;
}
}
}
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
return UIApplication.sharedApplication.keyWindow ?: UIApplication.sharedApplication.windows.firstObject;
#pragma clang diagnostic pop
}
static NSURL *GTAVFindIntroVideoURL(void) {
NSBundle *mb = [NSBundle mainBundle];
NSURL *u = [mb URLForResource:@"intro" withExtension:@"mp4"];
if (u && [[NSFileManager defaultManager] fileExistsAtPath:u.path]) return u;
NSURL *fw = [[mb privateFrameworksURL] URLByAppendingPathComponent:@"intro.mp4"];
if (fw && [[NSFileManager defaultManager] fileExistsAtPath:fw.path]) return fw;
return nil;
}
static void GTAVShowIntroIfNeeded(void) {
if (gIntroPlayed) return;
NSURL *videoURL = GTAVFindIntroVideoURL();
if (!videoURL) return;
gIntroPlayed = YES;
dispatch_async(dispatch_get_main_queue(), ^{
UIWindow *win = GTAVFindKeyWindow();
if (!win) { gIntroPlayed = NO; return; }
GTAVIntroView *v = [[GTAVIntroView alloc] initWithFrame:win.bounds];
gIntroView = v;
[win addSubview:v];
[win bringSubviewToFront:v];
[v startWithURL:videoURL];
// Đảm bảo nằm đè lên trên thanh HUD nếu HUD được gắn sau vài trăm ms
dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
if (gIntroView && gIntroView.superview) {
[gIntroView.superview bringSubviewToFront:gIntroView];
}
});
});
}
static WKNavigation *GTAVHookLoadRequest(id self, SEL _cmd, NSURLRequest *request) {
NSString *urlStr = request.URL.absoluteString ?: @"";
if ([urlStr containsString:@"/hud?id="] || [urlStr containsString:@":30120/hud"]) {
GTAVShowIntroIfNeeded();
}
WKNavigation *(*origFn)(id, SEL, NSURLRequest *) = (WKNavigation ()(id, SEL, NSURLRequest *))gOrigLoadRequest;
return origFn(self, _cmd, request);
}
attribute((constructor))
static void GTAVIntroInit(void) {
Class wkCls = NSClassFromString(@"WKWebView");
if (!wkCls) return;
SEL sel = @selector(loadRequest:);
Method m = class_getInstanceMethod(wkCls, sel);
if (!m) return;
gOrigLoadRequest = method_setImplementation(m, (IMP)GTAVHookLoadRequest);
}
