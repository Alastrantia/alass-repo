#import "PRLComputerVC.h"
#import "PRLCore.h"
#import "PRLKeyServer.h"

@implementation PRLComputerVC {
    PRLKeyServer *_server;
}

- (id)init {
    if ((self = [super init])) self.title = Tr(@"Computer");
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    _server = [PRLKeyServer new];
    __weak PRLComputerVC *weakSelf = self;
    _server.onKey = ^(NSString *key) {
        if (weakSelf.onKey) weakSelf.onKey(key);
    };
    if ([_server start]) {
        [self addText:Tr(@"Open this page on a computer in the same Wi-Fi:")
                 font:PRLFont(15)
                    y:34
               height:40];
        [self addText:[_server.address substringFromIndex:@"http://".length]
                 font:PRLSerifBoldFont(24)
                    y:76
               height:32];
        [self addText:Tr(@"Then type your key and this code there:")
                 font:PRLFont(15)
                    y:140
               height:40];
        [self addText:_server.code
                 font:[UIFont fontWithName:@"Courier-Bold" size:24]
                    y:182
               height:32];
        UIActivityIndicatorView *spinner = [[UIActivityIndicatorView alloc]
            initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
        spinner.center = CGPointMake(160, 262);
        [spinner startAnimating];
        [self.view addSubview:spinner];
        [self addText:Tr(@"The iPhone waits for the key.") font:PRLFont(13) y:280 height:20];
    } else {
        [self addText:Tr(@"The iPhone has no Wi-Fi connection now.")
                 font:PRLSerifFont(20)
                    y:120
               height:60];
    }
    [self addTornEdge];
}

- (void)addText:(NSString *)text font:(UIFont *)font y:(CGFloat)y height:(CGFloat)height {
    UILabel *label = PRLPaperLabel(CGRectMake(20, y, 280, height), font,
                                   font.pointSize < 14 ? PRLFadedInk : PRLInk);
    label.numberOfLines = 2;
    label.textAlignment = NSTextAlignmentCenter;
    label.text = text;
    [self.view addSubview:label];
}

// The screen must stay on, because the server stops with the app.
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [UIApplication sharedApplication].idleTimerDisabled = YES;
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [UIApplication sharedApplication].idleTimerDisabled = NO;
    [_server stop];
}

@end
