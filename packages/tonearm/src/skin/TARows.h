// The table rows and section headers of the lists.
#import <UIKit/UIKit.h>
#import "TACore.h"

#define TARowHeight 50

// The base cell: separator line, amber selection and text shadows that follow the press state.
@interface TARow : UITableViewCell
@property (nonatomic) BOOL noLine, dark;
- (void)prepareLabels;       // set the fonts and colours. A subclass without labels does nothing.
- (NSArray *)engravedLabels; // the labels that have a shadow. Subclasses give their own.
- (void)tint;                // set the shadow colour of those labels
@end

// The row of one song.
@interface TATrackRow : TARow
@property (nonatomic, readonly) TATrack *track;
@property (nonatomic) BOOL compact; // album page: number instead of cover, 44 pt
- (void)setTrack:(TATrack *)track accessory:(BOOL)accessory; // accessory: the add button
- (void)refresh; // show the playing mark and the download state
@property (nonatomic, copy) void (^onHold)(TATrack *track);
@end

@interface TASectionHead : UIView
- (instancetype)initWithTitle:(NSString *)title;
@end
