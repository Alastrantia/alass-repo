// The root navigation controller of the window. It stays in portrait on each screen. Cover Flow is
// presented above it in landscape.
#import "TARootNav.h"
#import "TAScreens.h"

static const NSTimeInterval CheckInterval = .3;
static const int ChecksAfterTurn = 3; // longer than one animation

@implementation TARootNav {
    BOOL _wantsCoverFlow;
    int _checks;
}

- (BOOL)shouldAutorotate {
    return YES;
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return UIInterfaceOrientationMaskPortrait;
}

- (UIInterfaceOrientation)preferredInterfaceOrientationForPresentation {
    return UIInterfaceOrientationPortrait;
}

#pragma mark Cover Flow

- (void)showCoverFlow:(BOOL)wanted {
    _wantsCoverFlow = wanted;
    _checks = ChecksAfterTurn;
    [self updateCoverFlow];
}

// iOS ignores a request to open or close a screen while the last animation still runs. This occurs
// if the user turns the phone back quickly. So look again later, until the screen is correct.
- (void)updateCoverFlow {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:_cmd object:nil];
    UIViewController *screen = self.presentedViewController;
    BOOL isOpen = [screen isKindOfClass:[TACoverFlowVC class]];
    if (screen && !isOpen) _wantsCoverFlow = NO; // a different screen is in front
    _checks--;
    if (isOpen == _wantsCoverFlow && _checks <= 0) return;
    if (_wantsCoverFlow && !isOpen) [self openCoverFlow];
    if (!_wantsCoverFlow && isOpen) [self dismissViewControllerAnimated:YES completion:nil];
    [self performSelector:_cmd withObject:nil afterDelay:CheckInterval];
}

- (void)openCoverFlow {
    [self.view.window endEditing:YES];
    TACoverFlowVC *coverFlow = [TACoverFlowVC new];
    coverFlow.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    coverFlow.modalPresentationStyle = UIModalPresentationFullScreen;
    [self presentViewController:coverFlow animated:YES completion:nil];
}
@end
