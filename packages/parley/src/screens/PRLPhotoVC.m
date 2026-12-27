#import "PRLPhotoVC.h"
#import "PRLCore.h"

@interface PRLPhotoVC () <UIScrollViewDelegate>
@end

@implementation PRLPhotoVC {
    NSString *_path;
    UIImageView *_picture;
}

- (id)initWithPath:(NSString *)path {
    if ((self = [super init])) {
        _path = path;
        self.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    scroll.maximumZoomScale = 4;
    scroll.delegate = self;
    _picture = [[UIImageView alloc] initWithFrame:scroll.bounds];
    _picture.autoresizingMask = scroll.autoresizingMask;
    _picture.contentMode = UIViewContentModeScaleAspectFit;
    _picture.image = [UIImage imageWithContentsOfFile:_path];
    [scroll addSubview:_picture];
    [self.view addSubview:scroll];
    self.view.accessibilityLabel = Tr(@"Photo");
    [self.view
        addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self
                                                                     action:@selector(close)]];
}

- (UIView *)viewForZoomingInScrollView:(UIScrollView *)scroll {
    return _picture;
}

- (void)close {
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end
