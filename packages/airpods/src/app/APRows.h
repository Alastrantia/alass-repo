// Tables with the look of the Settings app. The class names are different in the app: see
// PreferencesPrivate.h.
#import "PreferencesPrivate.h"

// What the tables must know about a row
@interface PSSpecifier ()
@property (nonatomic, readonly) int cellType;
@property (nonatomic, readonly) Class detailClass;
@property (nonatomic, weak, readonly) id target;
@property (nonatomic, readonly) NSArray *values, *titles; // of a list of choices
- (id)value;
- (void)changeValue:(id)value;
@end

@interface PSListItemsController ()
@property (nonatomic, strong) PSSpecifier *row; // the row that opened this page
@end
