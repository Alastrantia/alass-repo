// The parts of the Preferences framework that this tweak uses. It has no public headers. A
// "specifier" describes one row of a page in Settings.
#import <UIKit/UIKit.h>

#ifdef AP_APP
// The app shows the same pages, but it does not use the private framework: it has its own classes
// with these methods (see APRows.m). Their names must not be the names of Apple's classes.
#define PSSpecifier APSpecifier
#define PSListController APListController
#define PSListItemsController APListItemsController
#define PSTableCell APTableCell
#endif

enum { // kinds of rows
    PSGroupCell = 0,
    PSLinkCell = 1,
    PSLinkListCell = 2,
    PSTitleValueCell = 4,
    PSSliderCell = 5,
    PSSwitchCell = 6,
    PSEditTextCell = 8,
    PSButtonCell = 13,
};

@interface PSSpecifier : NSObject
+ (id)preferenceSpecifierNamed:(NSString *)name
                        target:(id)target
                           set:(SEL)setter
                           get:(SEL)getter
                        detail:(Class)detailClass
                          cell:(int)cellType
                          edit:(Class)editClass;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, readonly) NSString *identifier;
@property (nonatomic) SEL buttonAction;
- (void)setProperty:(id)value forKey:(NSString *)key;
- (id)propertyForKey:(NSString *)key;
- (void)setValues:(NSArray *)values titles:(NSArray *)titles;
@end

@interface PSListController : UIViewController {
    NSArray *_specifiers;
}
- (NSArray *)specifiers;
- (PSSpecifier *)specifierForID:(NSString *)identifier;
- (void)reloadSpecifiers;
- (void)reloadSpecifier:(PSSpecifier *)specifier;
- (void)insertContiguousSpecifiers:(NSArray *)rows
                    afterSpecifier:(PSSpecifier *)row
                          animated:(BOOL)animated;
- (void)removeContiguousSpecifiers:(NSArray *)rows animated:(BOOL)animated;
- (UITableView *)table;
@end

@interface PSListItemsController : PSListController // a page with a list of choices
@end

@interface PSTableCell : UITableViewCell
- (id)initWithStyle:(int)style
    reuseIdentifier:(NSString *)identifier
          specifier:(PSSpecifier *)specifier;
@end
