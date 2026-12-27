// A page with a text. With `done`, the user can change the text.
#import "PRLSkin.h"

@interface PRLTextVC : PRLViewController
@property (nonatomic, copy) NSString *hint; // small, above the text
- (id)initWithTitle:(NSString *)title text:(NSString *)text done:(void (^)(NSString *text))done;
@end
