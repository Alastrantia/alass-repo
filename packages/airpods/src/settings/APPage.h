// The base of all AirPods pages in Settings. Its rows read and write the settings of the AirPods,
// or the preferences of this tweak.
#import "PreferencesPrivate.h"
#import "APPods.h"

@interface APPage : PSListController

// A page must implement this method: make all rows.
- (NSArray *)makeRows;
// A text that is different when the page needs other rows. The standard: which settings exist.
- (NSString *)layoutKey;
// Called when a value changed. The standard updates the rows with a different value.
- (void)podsDidChange;

// Functions that make rows. `text` and `footer` are keys for APText.
- (PSSpecifier *)groupWithTitle:(NSString *)text footer:(NSString *)footer;
- (PSSpecifier *)rowWithText:(NSString *)text cell:(int)cell identifier:(NSString *)identifier;
- (PSSpecifier *)linkWithText:(NSString *)text page:(Class)page;
- (PSSpecifier *)switchWithText:(NSString *)text setting:(APSetting)setting;
- (PSSpecifier *)switchWithText:(NSString *)text preference:(NSString *)key;
- (PSSpecifier *)choiceWithText:(NSString *)text
                        setting:(APSetting)setting
                         values:(NSArray *)values
                         titles:(NSArray *)titles;
- (PSSpecifier *)informationWithText:(NSString *)text value:(NSString *)value;
- (PSSpecifier *)buttonWithText:(NSString *)text action:(SEL)action;
- (PSSpecifier *)sliderForSetting:(APSetting)setting
                             left:(NSString *)left
                            right:(NSString *)right
                       isReversed:(BOOL)isReversed;

// The current value of a row, and a new value from the user. Pages with special rows replace these.
- (id)valueOfRow:(PSSpecifier *)row;
- (void)setValue:(id)value ofRow:(PSSpecifier *)row;

@end

// A property of a choice row: the row changes the second value of the setting (the left bud).
extern NSString *const APRowUsesSecondValue;
