#import "APPages.h"
#import "APModel.h"
#import "APResources.h"

static NSString *const RowMode = @"APMode"; // a switch for one mode, see APModeCyclePage

@implementation APModeCyclePage

- (NSString *)layoutKey {
    APPods *pods = [APPods shared];
    return [NSString
        stringWithFormat:@"%d %@", pods.isOpen, [pods.modes componentsJoinedByString:@","]];
}

- (NSArray *)makeRows {
    self.title = APText(@"Listening Modes");
    APPods *pods = [APPods shared];
    NSMutableArray *rows = [@[ [self groupWithTitle:nil footer:@"cycle-foot"] ] mutableCopy];
    for (NSNumber *mode in pods.modes) {
        PSSpecifier *row = [self rowWithText:nil
                                        cell:PSSwitchCell
                                  identifier:APModeKey(mode.intValue)];
        row.name = APModeName(mode.intValue);
        [row setProperty:mode forKey:RowMode];
        [rows addObject:row];
    }
    if ([pods hasSetting:APSettingAllowOff]) {
        [rows addObject:[self groupWithTitle:nil footer:@"off-foot"]];
        [rows addObject:[self switchWithText:@"Off Listening Mode" setting:APSettingAllowOff]];
    }
    return rows;
}

// The setting has one bit for each mode.
static int BitForMode(APMode mode) {
    switch (mode) {
    case APModeOff:
        return 1;
    case APModeCancellation:
        return 2;
    case APModeTransparency:
        return 4;
    case APModeAdaptive:
        return 8;
    }
    return 0;
}

- (id)valueOfRow:(PSSpecifier *)row {
    NSNumber *mode = [row propertyForKey:RowMode];
    if (!mode) return [super valueOfRow:row];
    int cycle = [[APPods shared] valueOfSetting:APSettingModeCycle];
    return @((cycle & BitForMode(mode.intValue)) != 0);
}

- (void)setValue:(id)value ofRow:(PSSpecifier *)row {
    NSNumber *mode = [row propertyForKey:RowMode];
    if (!mode) {
        [super setValue:value ofRow:row];
        return;
    }
    int cycle = [[APPods shared] valueOfSetting:APSettingModeCycle];
    int bit = BitForMode(mode.intValue);
    cycle = [value boolValue] ? cycle | bit : cycle & ~bit;
    BOOL canCycle = __builtin_popcount(cycle) >= 2;
    if (canCycle) {
        [[APPods shared] setSetting:APSettingModeCycle to:cycle];
    } else { // move the switch back, when its own animation is complete
        [self performSelector:@selector(reloadSpecifier:) withObject:row afterDelay:.3];
    }
}

@end

@implementation APAccessibilityPage

- (NSArray *)makeRows {
    self.title = APText(@"Accessibility");
    APPods *pods = [APPods shared];
    NSMutableArray *rows = [NSMutableArray array];
    if ([pods hasSetting:APSettingPressSpeed]) {
        [rows addObject:[self groupWithTitle:nil footer:@"speed-foot"]];
        [rows addObject:[self choiceWithText:@"Press Speed"
                                     setting:APSettingPressSpeed
                                      values:@[ @0, @1, @2 ]
                                      titles:@[ @"Default", @"Slower", @"Slowest" ]]];
    }
    if ([pods hasSetting:APSettingHoldTime]) {
        [rows addObject:[self groupWithTitle:nil footer:@"hold-foot"]];
        [rows addObject:[self choiceWithText:@"Press and Hold Duration"
                                     setting:APSettingHoldTime
                                      values:@[ @0, @1, @2 ]
                                      titles:@[ @"Default", @"Shorter", @"Shortest" ]]];
    }
    if ([pods hasSetting:APSettingOneBudCancellation]) {
        [rows addObject:[self groupWithTitle:nil footer:@"onebud-foot"]];
        [rows addObject:[self switchWithText:@"Noise Cancellation with One AirPod"
                                     setting:APSettingOneBudCancellation]];
    }
    if ([pods hasSetting:APSettingToneVolume]) {
        [rows addObject:[self groupWithTitle:@"Tone Volume" footer:nil]];
        [rows addObject:[self sliderForSetting:APSettingToneVolume
                                          left:@"Quieter"
                                         right:@"Louder"
                                    isReversed:NO]];
    }
    return rows;
}

@end

@implementation APPhonePage

- (NSArray *)makeRows {
    self.title = APText(@"On This iPhone");
    return @[
        [self groupWithTitle:nil footer:@"popup-foot"],
        [self switchWithText:@"Show When Connecting" preference:@"popup"],
        [self groupWithTitle:nil footer:@"hud-foot"],
        [self switchWithText:@"Show Mode Changes" preference:@"hud"],
        [self groupWithTitle:nil footer:nil],
        [self switchWithText:@"Battery in Status Bar" preference:@"bar"],
        [self switchWithText:@"Low Battery Alerts" preference:@"warn"],
    ];
}

@end

@implementation APInformationPage

- (NSArray *)makeRows {
    self.title = APText(@"Info");
    APPods *pods = [APPods shared];
    return @[
        [self groupWithTitle:nil footer:nil],
        [self informationWithText:@"Model Name" value:[APModel modelWithProduct:pods.product].name],
        [self informationWithText:@"Model Number" value:pods.modelNumber],
        [self informationWithText:@"Serial Number" value:pods.serialNumber],
        [self informationWithText:@"Version" value:pods.firmware],
    ];
}

@end
