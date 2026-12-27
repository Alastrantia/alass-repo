#import "APPage.h"
#import "APCells.h"
#import "APResources.h"

NSString *const APRowUsesSecondValue = @"APUsesSecondValue";
static NSString *const RowIdentifier = @"id"; // Settings itself uses this key
static NSString *const RowSetting = @"APSetting";
static NSString *const RowPreference = @"APPreference";
static NSString *const RowInformation = @"APInformation";
static NSString *const RowIsChoice = @"APIsChoice";

@implementation APPage {
    NSMutableDictionary *_shownValues; // identifier of a row -> the value on the screen
    NSString *_shownLayout;
}

- (NSArray *)makeRows {
    return @[];
}

- (NSString *)layoutKey {
    const int lastSetting = 0x3F;
    APPods *pods = [APPods shared];
    NSMutableString *key = [NSMutableString stringWithFormat:@"%d", pods.isOpen];
    for (int setting = 1; setting <= lastSetting; setting++)
        [key appendString:[pods hasSetting:setting] ? @"1" : @"0"];
    return key;
}

- (NSArray *)specifiers {
    if (_specifiers) return _specifiers;
    _shownLayout = self.layoutKey;
    _shownValues = [NSMutableDictionary dictionary];
    _specifiers = [self.makeRows mutableCopy];
    for (PSSpecifier *row in _specifiers) {
        NSString *identifier = [row propertyForKey:RowIdentifier];
        if (identifier) _shownValues[identifier] = [self valueOfRow:row] ?: @"";
    }
    return _specifiers;
}

// ---- make rows ----

- (PSSpecifier *)rowWithText:(NSString *)text cell:(int)cell identifier:(NSString *)identifier {
    PSSpecifier *row = [PSSpecifier preferenceSpecifierNamed:text ? APText(text) : nil
                                                      target:self
                                                         set:@selector(setValue:ofRow:)
                                                         get:@selector(valueOfRow:)
                                                      detail:Nil
                                                        cell:cell
                                                        edit:Nil];
    if (identifier) [row setProperty:identifier forKey:RowIdentifier];
    return row;
}

- (PSSpecifier *)groupWithTitle:(NSString *)text footer:(NSString *)footer {
    PSSpecifier *row = [self rowWithText:text cell:PSGroupCell identifier:nil];
    if (footer) [row setProperty:APText(footer) forKey:@"footerText"];
    return row;
}

- (PSSpecifier *)linkWithText:(NSString *)text page:(Class)page {
    return [PSSpecifier preferenceSpecifierNamed:APText(text)
                                          target:self
                                             set:NULL
                                             get:NULL
                                          detail:page
                                            cell:PSLinkCell
                                            edit:Nil];
}

- (PSSpecifier *)switchWithText:(NSString *)text setting:(APSetting)setting {
    NSString *identifier = [NSString stringWithFormat:@"switch-%d", setting];
    PSSpecifier *row = [self rowWithText:text cell:PSSwitchCell identifier:identifier];
    [row setProperty:@(setting) forKey:RowSetting];
    return row;
}

- (PSSpecifier *)switchWithText:(NSString *)text preference:(NSString *)key {
    PSSpecifier *row = [self rowWithText:text cell:PSSwitchCell identifier:key];
    [row setProperty:key forKey:RowPreference];
    return row;
}

- (PSSpecifier *)choiceWithText:(NSString *)text
                        setting:(APSetting)setting
                         values:(NSArray *)values
                         titles:(NSArray *)titles {
    PSSpecifier *row = [PSSpecifier preferenceSpecifierNamed:APText(text)
                                                      target:self
                                                         set:@selector(setValue:ofRow:)
                                                         get:@selector(valueOfRow:)
                                                      detail:[PSListItemsController class]
                                                        cell:PSLinkListCell
                                                        edit:Nil];
    [row setProperty:[NSString stringWithFormat:@"choice-%d-%@", setting, text]
              forKey:RowIdentifier];
    [row setProperty:@(setting) forKey:RowSetting];
    [row setProperty:@YES forKey:RowIsChoice];
    NSMutableArray *texts = [NSMutableArray array];
    for (NSString *title in titles)
        [texts addObject:APText(title)];
    [row setValues:values titles:texts];
    return row;
}

- (PSSpecifier *)informationWithText:(NSString *)text value:(NSString *)value {
    PSSpecifier *row = [self rowWithText:text cell:PSTitleValueCell identifier:text];
    [row setProperty:value ?: @"" forKey:RowInformation];
    return row;
}

- (PSSpecifier *)buttonWithText:(NSString *)text action:(SEL)action {
    PSSpecifier *row = [self rowWithText:text cell:PSButtonCell identifier:nil];
    row.buttonAction = action;
    const int center = 2;
    [row setProperty:@(center) forKey:@"alignment"];
    return row;
}

- (PSSpecifier *)sliderForSetting:(APSetting)setting
                             left:(NSString *)left
                            right:(NSString *)right
                       isReversed:(BOOL)isReversed {
    PSSpecifier *row = [self rowWithText:nil cell:PSSliderCell identifier:nil];
    [row setProperty:[APSliderCell class] forKey:@"cellClass"];
    [row setProperty:@([APSliderCell height]) forKey:@"height"];
    [row setProperty:@(setting) forKey:APCellSetting];
    [row setProperty:APText(left) forKey:APCellLeftText];
    [row setProperty:APText(right) forKey:APCellRightText];
    [row setProperty:@(isReversed) forKey:APCellIsReversed];
    return row;
}

// ---- values ----

- (id)valueOfRow:(PSSpecifier *)row {
    NSString *preference = [row propertyForKey:RowPreference];
    if (preference) return @(APPreference(preference, YES));
    NSString *information = [row propertyForKey:RowInformation];
    if (information) return information;
    NSNumber *setting = [row propertyForKey:RowSetting];
    if (!setting) return nil;
    APPods *pods = [APPods shared];
    BOOL usesSecondValue = [[row propertyForKey:APRowUsesSecondValue] boolValue];
    int value = usesSecondValue ? [pods secondValueOfSetting:setting.intValue]
                                : [pods valueOfSetting:setting.intValue];
    BOOL isChoice = [[row propertyForKey:RowIsChoice] boolValue];
    return isChoice ? @(value) : @(value == 1); // a switch: 1 is on, 2 is off
}

- (void)setValue:(id)value ofRow:(PSSpecifier *)row {
    NSString *identifier = [row propertyForKey:RowIdentifier];
    if (identifier) _shownValues[identifier] = value;
    NSString *preference = [row propertyForKey:RowPreference];
    if (preference) {
        APSetPreference(preference, value);
        return;
    }
    NSNumber *settingNumber = [row propertyForKey:RowSetting];
    if (!settingNumber) return;
    APPods *pods = [APPods shared];
    APSetting setting = settingNumber.intValue;
    if (setting == APSettingHoldAction) { // one value for each bud: send both
        BOOL isSecond = [[row propertyForKey:APRowUsesSecondValue] boolValue];
        int first = isSecond ? [pods valueOfSetting:setting] : [value intValue];
        int second = isSecond ? [value intValue] : [pods secondValueOfSetting:setting];
        [pods setSetting:setting to:first second:second];
    } else if ([[row propertyForKey:RowIsChoice] boolValue]) {
        [pods setSetting:setting to:[value intValue]];
    } else {
        [pods setSetting:setting to:[value boolValue] ? 1 : 2];
    }
}

// ---- updates ----

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (_specifiers) [self podsDidChange];
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center removeObserver:self name:APPodsDidChange object:nil];
    [center addObserver:self selector:@selector(podsDidChange) name:APPodsDidChange object:nil];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    [[NSNotificationCenter defaultCenter] removeObserver:self name:APPodsDidChange object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)podsDidChange {
    // During a connection, the settings arrive one after the other. To make all rows again is slow
    // on an iPhone 4. Thus wait until no new settings arrive.
    [NSObject cancelPreviousPerformRequestsWithTarget:self
                                             selector:@selector(updateLayout)
                                               object:nil];
    if (![self.layoutKey isEqual:_shownLayout]) {
        [self performSelector:@selector(updateLayout) withObject:nil afterDelay:.25];
        return;
    }
    for (PSSpecifier *row in [_specifiers copy]) {
        NSString *identifier = [row propertyForKey:RowIdentifier];
        id value = identifier ? [self valueOfRow:row] : nil;
        if (!value || [value isEqual:_shownValues[identifier]]) continue;
        _shownValues[identifier] = value;
        [self reloadSpecifier:row];
    }
}

- (void)updateLayout {
    if (![self.layoutKey isEqual:_shownLayout]) [self reloadSpecifiers];
}

@end
