// The view that shows one cover. It sets the layer contents directly, so it draws nothing.
#import "TASkin.h"

static const CFTimeInterval kFadeTime = 0.2;

@implementation TACoverView {
    NSString *_wanted; // url, vid and size of the cover that the view must show
    UIImage *_image;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.opaque = YES;
        self.layer.contentsGravity = kCAGravityResizeAspectFill;
        self.clipsToBounds = YES;
        self.userInteractionEnabled = NO;
    }
    return self;
}

- (void)show:(UIImage *)image {
    _image = image;
    self.layer.contents = (__bridge id)(image ?: Picture(@"nocover")).CGImage;
}

- (void)setTrack:(TATrack *)track size:(TACoverSize)size {
    [self setURL:track.cover vid:track.vid size:size];
}

- (void)setURL:(NSString *)url vid:(NSString *)vid size:(TACoverSize)size {
    NSString *wanted = [NSString stringWithFormat:@"%@|%@|%d", url, vid, size];
    if ([_wanted isEqualToString:wanted] && _image) return;
    _wanted = wanted;
    // YES while TACovers answers from memory, inside the call below. Then there is no fade.
    __block BOOL immediately = YES;
    __weak TACoverView *weakSelf = self;
    [self show:nil];
    if (!url && !vid) return;
    [TACovers load:url
               vid:vid
              size:size
              done:^(UIImage *image) {
                  TACoverView *view = weakSelf;
                  // A reused cell can want another cover by now.
                  if (!view || ![view->_wanted isEqualToString:wanted] || !image) return;
                  [view show:image];
                  if (!immediately) {
                      CATransition *fade = [CATransition animation];
                      fade.duration = kFadeTime;
                      [view.layer addAnimation:fade forKey:@"fade"];
                  }
              }];
    immediately = NO;
}
@end
