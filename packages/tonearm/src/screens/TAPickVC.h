// A list with a check mark, to select one value of a setting.
#import "TAScreens.h"

// The table of a settings screen: grouped, on light linen. owner is its data source and delegate.
UITableView *TAMakeGroupedTable(TAVC *owner);

@interface TAPickVC : TAVC
// note is the text below the list, or nil. pick gets the index of the selected item.
- (instancetype)initWithTitle:(NSString *)title
                        items:(NSArray *)items
                     selected:(NSInteger)selected
                         note:(NSString *)note
                         pick:(void (^)(NSInteger))pick;
@end
