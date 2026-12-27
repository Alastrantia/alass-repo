// A photo that the user adds to a question.
#import <UIKit/UIKit.h>

@interface PRLPhoto : NSObject
@property (nonatomic, readonly) NSData *jpeg;  // for the API: at most 1568 pixels on each side
@property (nonatomic, readonly) NSData *small; // for the chat
@property (nonatomic, readonly) UIImage *thumbnail;
+ (void)makeFrom:(UIImage *)image done:(void (^)(PRLPhoto *photo))done; // works in the background
@end
