// The leather bar at the bottom of a chat: a camera button, a field for the text and a round button
// to send. The field grows with the text.
#import "PRLPhoto.h"

@class PRLInputBar;

@protocol PRLInputBarDelegate
- (void)inputBarDidChangeHeight;
- (void)inputBarSend;
- (void)inputBarStop;
- (void)inputBarAddPhoto;
@end

@interface PRLInputBar : UIView
@property (nonatomic, weak) id<PRLInputBarDelegate> delegate;
@property (nonatomic, copy) NSString *text;
@property (nonatomic, readonly) NSArray *photos; // of PRLPhoto
@property (nonatomic) BOOL isRunning;            // Claude writes: the button stops it
@property (nonatomic, readonly) CGFloat neededHeight;
@property (nonatomic, readonly) UITextView *field;
- (void)expectPhoto; // the app prepares a photo. The user cannot send until addPhoto: comes.
- (void)addPhoto:(PRLPhoto *)photo;
- (void)clear;
@end
