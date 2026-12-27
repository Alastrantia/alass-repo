#import "APSwitcherPage.h"
#import "APPods.h"
#import "APResources.h"
#import "APStage.h"

static const CGFloat ButtonSize = 47, ButtonDistance = 76;

@implementation APSwitcherPage {
    NSArray *_modes;
    NSMutableArray *_buttons, *_labels; // in the order of _modes
}

- (void)showPods:(APPods *)pods {
    if (![pods.modes isEqual:_modes]) [self makeButtonsForModes:pods.modes];
    [_modes enumerateObjectsUsingBlock:^(NSNumber *mode, NSUInteger index, BOOL *stop) {
        BOOL isSelected = mode.intValue == pods.mode;
        NSString *picture = [NSString
            stringWithFormat:@"round-%@%@", APModeKey(mode.intValue), isSelected ? @"-on" : @""];
        UIButton *button = _buttons[index];
        [button setImage:APImage(picture) forState:UIControlStateNormal];
        [button setImage:APImage([picture stringByAppendingString:@"-down"])
                forState:UIControlStateHighlighted];
    }];
}

- (void)makeButtonsForModes:(NSArray *)modes {
    [self.subviews makeObjectsPerformSelector:@selector(removeFromSuperview)];
    _modes = modes;
    _buttons = [NSMutableArray array];
    _labels = [NSMutableArray array];
    for (NSNumber *mode in modes) {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
        button.tag = mode.intValue;
        [button addTarget:self
                      action:@selector(didTap:)
            forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:button];
        [_buttons addObject:button];

        UIColor *shadow = [UIColor colorWithWhite:0 alpha:.8];
        UILabel *label =
            APMakeLabel([UIFont boldSystemFontOfSize:11], [UIColor whiteColor], shadow, 1);
        label.text = APText([@"short-" stringByAppendingString:APModeKey(mode.intValue)]);
        [self addSubview:label];
        [_labels addObject:label];
    }
    [self setNeedsLayout];
}

- (void)didTap:(UIButton *)button {
    [[APPods shared] setSetting:APSettingMode to:(int)button.tag];
    [self showPods:[APPods shared]];
}

- (void)layoutSubviews {
    CGFloat middle = roundf(self.bounds.size.height / 2);
    CGFloat x = self.bounds.size.width / 2 - (_buttons.count - 1) * ButtonDistance / 2;
    for (NSUInteger i = 0; i < _buttons.count; i++, x += ButtonDistance) {
        [_buttons[i]
            setFrame:CGRectMake(roundf(x) - ButtonSize / 2, middle - 32, ButtonSize, ButtonSize)];
        UILabel *label = _labels[i];
        [label sizeToFit];
        CGFloat width = label.bounds.size.width;
        label.frame = CGRectMake(roundf(x - width / 2), middle + 16, width, 15);
    }
}

@end
