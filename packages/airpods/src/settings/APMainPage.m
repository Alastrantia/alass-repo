#import "APCells.h"
#import "APModel.h"
#import "APPages.h"
#import "APResources.h"
#import "APStage.h"

static NSString *const NameRow = @"name";
static NSString *const ModeRow = @"mode";
static const CGFloat StageMargin = 14;

@implementation APMainPage {
    APStage *_stage;
    NSArray *_adaptiveRows; // the slider of the Adaptive mode, visible only in this mode
}

- (NSString *)layoutKey { // the information packet comes last, and has the values for Info
    return [NSString stringWithFormat:@"%@ %@", [super layoutKey], [APPods shared].serialNumber];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    CGFloat width = 320;
    CGRect headerFrame = CGRectMake(0, 0, width, StageMargin + [APStage height]);
    UIView *header = [[UIView alloc] initWithFrame:headerFrame];
    _stage = [[APStage alloc] initWithFrame:CGRectMake(0, StageMargin, width, [APStage height])];
    _stage.isOnLightPage = YES;
    _stage.autoresizingMask =
        UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
    [header addSubview:_stage];
    self.table.tableHeaderView = header;
    [_stage showPods:[APPods shared] animated:YES];
}

// ---- rows ----

- (NSArray *)makeRows {
    APPods *pods = [APPods shared];
    if (!pods.isOpen) [self useLastPods];
    self.title = [APModel modelWithProduct:pods.product].name ?: @"AirPods";
    return pods.isOpen ? [self makeConnectedRows] : [self makeDisconnectedRows];
}

- (void)useLastPods {
    APPods *pods = [APPods shared];
    NSString *name = nil;
    NSString *address = [APModel lastUsedAddress:&name];
    if (!address) return;
    pods.address = address;
    pods.product = [APModel productOfAddress:address];
    pods.name = name;
}

- (NSArray *)makeDisconnectedRows {
    return @[
        [self groupWithTitle:nil footer:@"away-foot"],
        [self buttonWithText:@"Connect" action:@selector(connect)],
        [self groupWithTitle:nil footer:nil],
        [self linkWithText:@"On This iPhone" page:[APPhonePage class]],
    ];
}

- (NSArray *)makeConnectedRows {
    NSMutableArray *rows = [NSMutableArray array];
    [rows addObject:[self groupWithTitle:nil footer:nil]];
    [rows addObject:[self rowWithText:@"Name" cell:PSEditTextCell identifier:NameRow]];
    [self addModeRowsTo:rows];
    [self addSwitchWithText:@"Conversation Awareness"
                    setting:APSettingConversation
                     footer:@"talk-foot"
                         to:rows];
    [self addSwitchWithText:@"Personalized Volume"
                    setting:APSettingPersonalVolume
                     footer:@"personal-foot"
                         to:rows];
    [self addHoldRowsTo:rows];
    [rows addObject:[self groupWithTitle:nil footer:@"ears-foot"]];
    [rows addObject:[self switchWithText:@"Automatic Ear Detection" preference:@"ears"]];
    [self addSwitchWithText:@"Volume Control"
                    setting:APSettingVolumeSwipe
                     footer:@"swipe-foot"
                         to:rows];
    [self addOtherRowsTo:rows];
    [rows addObject:[self groupWithTitle:nil footer:nil]];
    [rows addObject:[self buttonWithText:@"Disconnect" action:@selector(disconnect)]];
    return rows;
}

// Add a group with one switch, but only if the AirPods have this setting.
- (void)addSwitchWithText:(NSString *)text
                  setting:(APSetting)setting
                   footer:(NSString *)footer
                       to:(NSMutableArray *)rows {
    if (![[APPods shared] hasSetting:setting]) return;
    [rows addObject:[self groupWithTitle:nil footer:footer]];
    [rows addObject:[self switchWithText:text setting:setting]];
}

- (void)addModeRowsTo:(NSMutableArray *)rows {
    if ([APPods shared].modes.count < 2) return;
    [rows addObject:[self groupWithTitle:@"Listening Mode" footer:nil]];
    PSSpecifier *row = [self rowWithText:nil cell:PSSliderCell identifier:ModeRow];
    [row setProperty:[APModeCell class] forKey:@"cellClass"];
    [row setProperty:@([APModeCell height]) forKey:@"height"];
    [rows addObject:row];
    if (self.needsAdaptiveRows) [rows addObjectsFromArray:self.adaptiveRows];
}

- (void)addHoldRowsTo:(NSMutableArray *)rows {
    APPods *pods = [APPods shared];
    if (![pods hasSetting:APSettingHoldAction]) return;
    NSArray *values = @[ @1, @5 ], *titles = @[ @"Listening Mode", @"Voice Control" ];
    [rows addObject:[self groupWithTitle:@"Press and Hold" footer:nil]];
    PSSpecifier *left = [self choiceWithText:@"Left"
                                     setting:APSettingHoldAction
                                      values:values
                                      titles:titles];
    [left setProperty:@YES forKey:APRowUsesSecondValue];
    [rows addObject:left];
    [rows addObject:[self choiceWithText:@"Right"
                                 setting:APSettingHoldAction
                                  values:values
                                  titles:titles]];
    if ([pods hasSetting:APSettingModeCycle]) {
        [rows addObject:[self linkWithText:@"Listening Modes" page:[APModeCyclePage class]]];
    }
}

- (void)addOtherRowsTo:(NSMutableArray *)rows {
    APPods *pods = [APPods shared];
    [rows addObject:[self groupWithTitle:nil footer:nil]];
    if ([pods hasSetting:APSettingSleepPause]) {
        [rows addObject:[self switchWithText:@"Pause for Sleep"
                                     setting:APSettingSleepPause]];
    }
    if ([pods hasSetting:APSettingCaseSounds]) {
        [rows addObject:[self switchWithText:@"Charging Case Sounds" setting:APSettingCaseSounds]];
    }
    if ([pods hasSetting:APSettingMicrophone]) {
        [rows
            addObject:[self choiceWithText:@"Microphone"
                                   setting:APSettingMicrophone
                                    values:@[ @0, @2, @1 ]
                                    titles:@[
                                        @"Automatic", @"Always Left AirPod", @"Always Right AirPod"
                                    ]]];
    }
    BOOL hasAccessibility = [pods hasSetting:APSettingPressSpeed] ||
                            [pods hasSetting:APSettingHoldTime] ||
                            [pods hasSetting:APSettingToneVolume];
    if (hasAccessibility)
        [rows addObject:[self linkWithText:@"Accessibility" page:[APAccessibilityPage class]]];
    [rows addObject:[self linkWithText:@"On This iPhone" page:[APPhonePage class]]];
    [rows addObject:[self linkWithText:@"Info" page:[APInformationPage class]]];
}

- (BOOL)needsAdaptiveRows {
    APPods *pods = [APPods shared];
    return pods.mode == APModeAdaptive && [pods hasSetting:APSettingAdaptiveLevel];
}

- (NSArray *)adaptiveRows {
    if (!_adaptiveRows) {
        PSSpecifier *slider = [self sliderForSetting:APSettingAdaptiveLevel
                                                left:@"Less Noise"
                                               right:@"More Noise"
                                          isReversed:YES];
        _adaptiveRows = @[ [self groupWithTitle:nil footer:nil], slider ];
    }
    return _adaptiveRows;
}

// ---- values ----

- (id)valueOfRow:(PSSpecifier *)row {
    BOOL isName = [[row propertyForKey:@"id"] isEqual:NameRow];
    return isName ? [APPods shared].name ?: @"" : [super valueOfRow:row];
}

- (void)setValue:(id)value ofRow:(PSSpecifier *)row {
    if (![[row propertyForKey:@"id"] isEqual:NameRow]) {
        [super setValue:value ofRow:row];
        return;
    }
    NSString *name =
        [value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if (name.length && ![name isEqual:[APPods shared].name]) [[APPods shared] rename:name];
}

- (void)podsDidChange {
    [super podsDidChange];
    [_stage showPods:[APPods shared] animated:NO];

    PSSpecifier *modeRow = [self specifierForID:ModeRow];
    BOOL hasAdaptiveRows = _adaptiveRows && [_specifiers containsObject:_adaptiveRows.lastObject];
    if (!modeRow || hasAdaptiveRows == self.needsAdaptiveRows) return;
    if (hasAdaptiveRows) {
        [self removeContiguousSpecifiers:_adaptiveRows animated:YES];
    } else {
        [self insertContiguousSpecifiers:self.adaptiveRows afterSpecifier:modeRow animated:YES];
    }
}

// ---- connect and disconnect ----

- (BluetoothDevice *)device {
    NSString *address = [APModel lastUsedAddress:NULL];
    Class manager = NSClassFromString(@"BluetoothManager");
    for (BluetoothDevice *device in [[manager sharedInstance] pairedDevices]) {
        if (address && ![device.address caseInsensitiveCompare:address]) return device;
    }
    return nil;
}

- (void)connect {
    Class manager = NSClassFromString(@"BluetoothManager");
    if (self.device) [[manager sharedInstance] connectDevice:self.device];
}

- (void)disconnect {
    [self.device disconnect];
}

@end
