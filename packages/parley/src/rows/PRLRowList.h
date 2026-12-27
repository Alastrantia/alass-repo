// The scrolling list of a chat. It has views only for the rows on the screen.
//
// UITableView of iOS 6 makes all visible cells again after each change. While an answer arrives
// there are ten changes each second. This list keeps the views of all rows that stay the same.
#import "PRLRow.h"

@protocol PRLRowListDelegate
- (void)didTouch:(PRLAction *)action inRow:(PRLRow *)row;
@end

@interface PRLRowList : UIScrollView

@property (nonatomic, weak) id<PRLRowListDelegate> rowDelegate;

// Set it after each change. The first row on the screen stays at its place.
@property (nonatomic, copy) NSArray *rows;

// YES: rows get their views a little before they are visible. Set it after the screen opened, so
// that the start of the movement does not wait for rows that nobody can see.
@property (nonatomic) BOOL isPreparingRows;

@property (nonatomic, readonly) CGFloat lowestOffset; // of the end of the list
- (CGFloat)topOfRow:(PRLRow *)row;
- (PRLRow *)rowAt:(CGPoint)point;

@end
