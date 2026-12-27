#import "APCells.h"
#import "APPods.h"
#import "APResources.h"
#import "APStage.h"

NSString *const APCellSetting = @"APSetting";
NSString *const APCellLeftText = @"APLeftText";
NSString *const APCellRightText = @"APRightText";
NSString *const APCellIsReversed = @"APIsReversed";

@implementation APModeCell {
    UISegmentedControl *_control;
    UILabel *_name;
    NSArray *_modes;
}

+ (CGFloat)height {
    return 70;
}

- (id)initWithStyle:(int)style
    reuseIdentifier:(NSString *)identifier
          specifier:(PSSpecifier *)specifier {
    if (!(self = [super initWithStyle:style reuseIdentifier:identifier specifier:specifier]))
        return nil;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    self.backgroundView = [UIView new]; // no white box behind the control
    self.backgroundColor = [UIColor clearColor];
    UIColor *headerColor = [UIColor colorWithRed:.298 green:.337 blue:.424 alpha:1];
    _name = APMakeLabel([UIFont systemFontOfSize:15], headerColor, [UIColor whiteColor], 1);
    [self.contentView addSubview:_name];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(update)
                                                 name:APPodsDidChange
                                               object:nil];
    [self update];
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (UIImage *)pictureForMode:(APMode)mode isSelected:(BOOL)isSelected {
    return APImage(
        [NSString stringWithFormat:@"list-%@%@", APModeKey(mode), isSelected ? @"-on" : @""]);
}

- (void)update {
    APPods *pods = [APPods shared];
    if (![pods.modes isEqual:_modes]) [self makeControlForModes:pods.modes];
    [_modes enumerateObjectsUsingBlock:^(NSNumber *mode, NSUInteger index, BOOL *stop) {
        BOOL isSelected = mode.intValue == pods.mode;
        [_control setImage:[self pictureForMode:mode.intValue isSelected:isSelected]
            forSegmentAtIndex:index];
        if (isSelected) _control.selectedSegmentIndex = index;
    }];
    _name.text = APModeName(pods.mode);
}

- (void)makeControlForModes:(NSArray *)modes {
    _modes = modes;
    [_control removeFromSuperview];
    NSMutableArray *pictures = [NSMutableArray array];
    for (NSNumber *mode in modes)
        [pictures addObject:[self pictureForMode:mode.intValue isSelected:NO]];
    _control = [[UISegmentedControl alloc] initWithItems:pictures];
    [_control addTarget:self
                  action:@selector(didSelectMode)
        forControlEvents:UIControlEventValueChanged];
    [self.contentView addSubview:_control];
    [self setNeedsLayout];
}

- (void)didSelectMode {
    [[APPods shared] setSetting:APSettingMode to:[_modes[_control.selectedSegmentIndex] intValue]];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.contentView.bounds.size.width;
    _control.frame = CGRectMake(-1, 0, width + 2, 45);
    _name.frame = CGRectMake(0, 49, width, 20);
    [self.contentView bringSubviewToFront:_control]; // the cell puts its own (empty) views on top
}

@end

@implementation APSliderCell {
    UISlider *_slider;
    UILabel *_leftLabel, *_rightLabel;
    APSetting _setting;
    BOOL _isReversed;
}

+ (CGFloat)height {
    return 58;
}

- (id)initWithStyle:(int)style
    reuseIdentifier:(NSString *)identifier
          specifier:(PSSpecifier *)specifier {
    if (!(self = [super initWithStyle:style reuseIdentifier:identifier specifier:specifier]))
        return nil;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    _setting = [[specifier propertyForKey:APCellSetting] intValue];
    _isReversed = [[specifier propertyForKey:APCellIsReversed] boolValue];
    _leftLabel = [self addLabel:[specifier propertyForKey:APCellLeftText]
                      alignment:NSTextAlignmentLeft];
    _rightLabel = [self addLabel:[specifier propertyForKey:APCellRightText]
                       alignment:NSTextAlignmentRight];
    _slider = [UISlider new];
    _slider.maximumValue = 100;
    _slider.continuous = NO; // send one packet when the finger leaves, not one for each movement
    [_slider addTarget:self action:@selector(didMove) forControlEvents:UIControlEventValueChanged];
    [self.contentView addSubview:_slider];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(update)
                                                 name:APPodsDidChange
                                               object:nil];
    [self update];
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (UILabel *)addLabel:(NSString *)text alignment:(NSTextAlignment)alignment {
    UIColor *gray = [UIColor colorWithWhite:.35 alpha:1];
    UILabel *label = APMakeLabel([UIFont systemFontOfSize:13], gray, nil, 0);
    label.text = text;
    label.textAlignment = alignment;
    [self.contentView addSubview:label];
    return label;
}

- (void)update {
    int value = [[APPods shared] valueOfSetting:_setting];
    if (_slider.tracking || value < 0) return;
    _slider.value = _isReversed ? 100 - value : value;
}

- (void)didMove {
    int value = roundf(_slider.value);
    [[APPods shared] setSetting:_setting to:_isReversed ? 100 - value : value];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.contentView.bounds.size.width;
    _slider.frame = CGRectMake(10, 8, width - 20, 23);
    _leftLabel.frame = CGRectMake(12, 34, width / 2 - 12, 18);
    _rightLabel.frame = CGRectMake(width / 2, 34, width / 2 - 12, 18);
}

@end
