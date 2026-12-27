// The commands of Parley for the tests (see shared/dev/TestServer.h). Only in the test builds.
#import "PRLChatVC.h"
#import "PRLCore.h"
#import "PRLRowList.h"
#import "PRLSettings.h"
#import "PRLWork.h"
#import "dev/MacScreen.h"
#import "dev/TestServer.h"

@interface PRLTestCommands : NSObject
@end

static UINavigationController *Root(void) {
#if TARGET_OS_MACCATALYST
    return (UINavigationController *)MacScreenRoot();
#else
    return (UINavigationController *)[UIApplication sharedApplication].keyWindow.rootViewController;
#endif
}

static PRLChatVC *ChatScreen(void) {
    id top = Root().topViewController;
    return [top isKindOfClass:[PRLChatVC class]] ? top : nil;
}

static PRLRowList *List(void) {
    for (UIView *view in ChatScreen().view.subviews)
        if ([view isKindOfClass:[PRLRowList class]]) return (PRLRowList *)view;
    return nil;
}

// The rows of the chat: class, text, position and the actions that a touch can start.
static NSArray *Rows(void) {
    NSMutableArray *result = [NSMutableArray array];
    for (PRLRow *row in List().rows)
        [result addObject:@{
            @"kind" : NSStringFromClass(row.class),
            @"text" : row.spokenText ?: @"",
            @"top" : @([List() topOfRow:row]),
            @"height" : @(row.height)
        }];
    return result;
}

// Touches the first action of this kind (see PRLRow.h) in the last row that has one.
static void Touch(PRLActionKind kind) {
    for (PRLRow *row in List().rows.reverseObjectEnumerator)
        for (CGFloat y = 2; y < row.contentHeight; y += 6)
            for (CGFloat x = 6; x < 316; x += 6) {
                PRLAction *action = [row actionAt:CGPointMake(x, y)];
                if (action.kind == kind && action)
                    return [(id)ChatScreen() didTouch:action inRow:row];
            }
}

@implementation PRLTestCommands

+ (void)load {
    NSOperationQueue *queue = [NSOperationQueue mainQueue];
    [queue addOperationWithBlock:^{ [self addCommands]; }];
}

+ (void)on:(NSString *)name do:(void (^)(NSString *argument))block {
    [TestServer addCommand:name
                     block:^id(NSString *argument) {
                         block(argument);
                         return @"ok";
                     }];
}

+ (void)addCommands {
    [TestServer addCommand:@"rows" block:^id(NSString *argument) { return Rows(); }];
    [TestServer addCommand:@"chat"
                     block:^id(NSString *argument) {
                         PRLChat *chat = ChatScreen().chat;
                         return @{
                             @"title" : chat.title ?: @"",
                             @"messages" : @(chat.messages.count),
                             @"cost" : @(chat.cost),
                             @"isRunning" : @([PRLWork exchangeOf:chat] != nil),
                             @"offset" : @(List().contentOffset.y),
                             @"end" : @(List().lowestOffset)
                         };
                     }];
    [self on:@"key"
          do:^(NSString *argument) { [PRLSettings setKey:argument.length ? argument : nil]; }];
    [self on:@"new" do:^(NSString *argument) { [self open:[[PRLStore shared] newChat]]; }];
    [self
        on:@"open"
        do:^(NSString *argument) { [self open:[[PRLStore shared] chats][argument.integerValue]]; }];
    [self on:@"list" do:^(NSString *argument) { [Root() popToRootViewControllerAnimated:NO]; }];
    [self on:@"back" do:^(NSString *argument) { [Root() popViewControllerAnimated:YES]; }];
    [self on:@"action" do:^(NSString *argument) { Touch(argument.intValue); }];
    [self on:@"size" do:^(NSString *argument) { [PRLSettings setTextSize:argument.intValue]; }];
    [self on:@"menu"
          do:^(NSString *argument) { // of the message with this row
              PRLRow *row = List().rows[argument.integerValue];
              id group = [ChatScreen() performSelector:@selector(groupOfRow:) withObject:row];
              [ChatScreen() performSelector:@selector(showMenuOf:) withObject:group];
          }];
    [self on:@"photo"
          do:^(NSString *argument) {
              UIImage *image = [UIImage imageWithContentsOfFile:argument];
              [ChatScreen() performSelector:@selector(addPhoto:) withObject:image];
          }];
}

+ (void)open:(PRLChat *)chat {
    UINavigationController *root = Root();
    PRLChatVC *screen = [[PRLChatVC alloc] initWithChat:chat];
    [root setViewControllers:@[ root.viewControllers[0], screen ] animated:NO];
    [root.view layoutIfNeeded]; // now the screen is in front, not later
}

@end
