#import "PRLModelSheet.h"
#import "PRLCore.h"
#import "PRLModel.h"
#import "PRLSkin.h"

static const CGFloat WheelHeight = 216, InfoHeight = 50;

static NSArray *Efforts(void) {
    return @[ @"low", @"medium", @"high", @"xhigh", @"max" ];
}

NSString *PRLEffortName(NSString *effort) {
    NSDictionary *names = @{
        @"low" : Tr(@"Short"),
        @"medium" : Tr(@"Medium"),
        @"high" : Tr(@"Long"),
        @"xhigh" : Tr(@"Very long"),
        @"max" : Tr(@"Maximum")
    };
    return names[effort] ?: effort;
}

NSString *PRLCostText(double cost) {
    if (cost > 0 && cost < .01) return Tr(@"less than $0.01");
    return [NSString stringWithFormat:@"$%.2f", cost];
}

@interface PRLModelSheet () <UIPickerViewDataSource, UIPickerViewDelegate>
@end

@implementation PRLModelSheet {
    NSArray *_models;
    NSString *_model, *_effort;
    double _cost;
    UIView *_shade, *_panel;
    UILabel *_priceLabel;
    void (^_done)(NSString *, NSString *);
}

+ (void)showIn:(UIView *)view
         model:(NSString *)model
        effort:(NSString *)effort
          cost:(double)cost
          done:(void (^)(NSString *model, NSString *effort))done {
    PRLModelSheet *sheet = [[self alloc] initWithFrame:view.bounds];
    sheet->_models = [PRLModel all];
    sheet->_model = model;
    sheet->_effort = effort;
    sheet->_cost = cost;
    sheet->_done = [done copy];
    [sheet build];
    [view addSubview:sheet];
    [sheet slideIn];
}

- (void)build {
    _shade = [[UIView alloc] initWithFrame:self.bounds];
    _shade.backgroundColor = [UIColor blackColor];
    [_shade addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self
                                                                         action:@selector(close)]];
    [self addSubview:_shade];
    CGFloat height = PRLBarHeight + InfoHeight + WheelHeight;
    _panel =
        [[UIView alloc] initWithFrame:CGRectMake(0, self.bounds.size.height - height, 320, height)];
    _panel.backgroundColor = [UIColor colorWithPatternImage:Picture(@"paper")];
    [self addSubview:_panel];
    [self addBar];
    _priceLabel =
        PRLPaperLabel(CGRectMake(12, PRLBarHeight + 7, 296, 36), PRLFont(13), PRLFadedInk);
    _priceLabel.numberOfLines = 2;
    _priceLabel.textAlignment = NSTextAlignmentCenter;
    [_panel addSubview:_priceLabel];
    [self showPrice];
    [self addWheels];
}

- (void)addBar {
    [_panel addSubview:[[UIImageView alloc] initWithImage:Picture(@"bar")]];
    NSArray *titles = @[ Tr(@"Model"), Tr(@"Thinking") ];
    for (int i = 0; i < 2; i++) {
        // Above the text of each wheel
        UILabel *label = MakeLabel(CGRectMake(i ? 168 : 20, 10, 130, 22), PRLBoldFont(17), PRLCream,
                                   PRLStitchShadow, -1);
        label.text = titles[i];
        [_panel addSubview:label];
    }
    UIView *button = PRLBarButton(Tr(@"Done"), self, @selector(finish)).customView;
    button.center = CGPointMake(320 - 8 - button.bounds.size.width / 2, 22.5);
    button.frame = CGRectIntegral(button.frame);
    [_panel addSubview:button];
}

// The wheels need a long time to start, so the app keeps them.
static UIPickerView *Wheels(void) {
    static UIPickerView *wheels;
    if (!wheels) {
        wheels = [UIPickerView new];
        wheels.showsSelectionIndicator = YES;
    }
    return wheels;
}

- (void)dealloc {
    if (Wheels().delegate == self) Wheels().delegate = nil; // iOS 6 does not do this
    if (Wheels().dataSource == self) Wheels().dataSource = nil;
}

- (void)addWheels {
    UIPickerView *wheels = Wheels();
    wheels.frame = CGRectMake(0, PRLBarHeight + InfoHeight, 320, WheelHeight);
    wheels.dataSource = self;
    wheels.delegate = self;
    [_panel addSubview:wheels];
    NSUInteger model = [[_models valueForKey:@"identifier"] indexOfObject:_model];
    NSUInteger effort = [Efforts() indexOfObject:_effort];
    [wheels selectRow:model == NSNotFound ? 0 : model inComponent:0 animated:NO];
    [wheels selectRow:effort == NSNotFound ? 1 : effort inComponent:1 animated:NO];
    if (model == NSNotFound) _model = [_models[0] identifier];
}

- (void)showPrice {
    NSString *text = [PRLModel modelWithIdentifier:_model].priceText;
    if (_cost >= 0)
        text =
            [text stringByAppendingFormat:@"\n%@", [NSString stringWithFormat:Tr(@"This chat: %@"),
                                                                              PRLCostText(_cost)]];
    _priceLabel.text = text;
}

// ---- the wheels ----

- (NSInteger)numberOfComponentsInPickerView:(UIPickerView *)wheels {
    return 2;
}

- (NSInteger)pickerView:(UIPickerView *)wheels numberOfRowsInComponent:(NSInteger)wheel {
    return wheel ? Efforts().count : _models.count;
}

- (NSString *)pickerView:(UIPickerView *)wheels
             titleForRow:(NSInteger)row
            forComponent:(NSInteger)wheel {
    return wheel ? PRLEffortName(Efforts()[row]) : [_models[row] name];
}

- (void)pickerView:(UIPickerView *)wheels didSelectRow:(NSInteger)row inComponent:(NSInteger)wheel {
    if (wheel)
        _effort = Efforts()[row];
    else
        _model = [_models[row] identifier];
    [self showPrice];
}

// ---- open and close ----

- (void)slideIn {
    CGRect frame = _panel.frame;
    _panel.frame = CGRectOffset(frame, 0, frame.size.height);
    _shade.alpha = 0;
    [UIView animateWithDuration:.3
                     animations:^{
                         _panel.frame = frame;
                         _shade.alpha = .5;
                     }];
}

- (void)finish {
    _done(_model, _effort);
    [self close];
}

- (void)close {
    [UIView animateWithDuration:.25
        animations:^{
            _panel.frame = CGRectOffset(_panel.frame, 0, _panel.frame.size.height);
            _shade.alpha = 0;
        }
        completion:^(BOOL finished) { [self removeFromSuperview]; }];
}

@end
