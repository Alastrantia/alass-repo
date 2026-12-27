// The words of the song, over the cover. A tap closes them.
#import "TALyricsView.h"

@implementation TALyricsView {
    UITextView *_textView;
    UIActivityIndicatorView *_spinner;
    NSString *_loadedId; // the song whose words are shown or on their way
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor colorWithWhite:0 alpha:0.8];
        _textView = [[UITextView alloc] initWithFrame:CGRectInset(self.bounds, 10, 0)];
        _textView.backgroundColor = [UIColor clearColor];
        _textView.textColor = [UIColor whiteColor];
        _textView.font = TABold(15);
        _textView.textAlignment = NSTextAlignmentCenter;
        _textView.editable = NO;
        _textView.indicatorStyle = UIScrollViewIndicatorStyleWhite;
        [self addSubview:_textView];
        [_textView
            addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self
                                                                         action:@selector(close)]];
        _spinner = [[UIActivityIndicatorView alloc]
            initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhite];
        _spinner.center = CGPointMake(160, 160);
        [self addSubview:_spinner];
    }
    return self;
}

- (void)close {
    self.hidden = YES;
}

- (void)load {
    NSString *videoId = _videoId;
    if (!videoId || [_loadedId isEqualToString:videoId]) return;
    _loadedId = videoId;
    _textView.text = @"";
    [_spinner startAnimating];
    TABackground(^{
        NSString *words = [TAYouTube lyricsFor:videoId];
        TAMain(^{
            if (![_videoId isEqualToString:videoId]) return;
            [_spinner stopAnimating];
            _textView.text =
                words ? [NSString stringWithFormat:@"\n%@\n", words]
                      : [@"\n\n\n\n\n\n" stringByAppendingString:Tr(@"No lyrics for this song.")];
            _textView.contentOffset = CGPointZero;
            if (!words) _loadedId = nil; // try again the next time
        });
    });
}
@end
