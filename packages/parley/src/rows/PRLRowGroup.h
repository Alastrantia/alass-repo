// The rows of one message.
#import "PRLChat.h"
#import "PRLRow.h"

@interface PRLRowGroup : NSObject

@property (nonatomic, readonly) PRLMessage *message;
@property (nonatomic, readonly) NSArray *rows; // of PRLRow
@property (nonatomic, readonly) CGFloat height;

@property (nonatomic) BOOL isLast; // the last answer has buttons
@property (nonatomic) BOOL showsSteps, showsSources;

- (id)initWithMessage:(PRLMessage *)message chat:(PRLChat *)chat sizeStep:(int)sizeStep;

// Makes the rows again. Rows of parts that did not change stay the same objects, so the list does
// not draw them again. This is important while an answer arrives. It can work in the background.
- (void)update;

@end
