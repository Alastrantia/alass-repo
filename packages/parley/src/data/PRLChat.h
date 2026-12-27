// One chat, and the store with all chats. Each chat has a folder: chat.json and its photos.
#import "PRLMessage.h"

@interface PRLChat : NSObject

@property (nonatomic, readonly) NSString *identifier;
@property (nonatomic, copy) NSString *title;     // empty until the chat has one
@property (nonatomic, copy) NSString *preview;   // the start of the last message
@property (nonatomic) NSTimeInterval changeTime; // since 1970

@property (nonatomic, copy) NSString *model, *effort;
@property (nonatomic, copy) NSString *draft;
@property (nonatomic) double cost;

// The API checks that these stay the same in the whole chat. So the chat keeps its own copy.
@property (nonatomic, readonly) NSString *instructions;
@property (nonatomic, readonly) BOOL usesSearch;
// Set after the API found a difference. Then it ignores the old thoughts of Claude.
@property (nonatomic) BOOL dropsOldThoughts;

@property (nonatomic, readonly) NSMutableArray *messages;

- (PRLQuestion *)addQuestion:(NSString *)text photos:(NSArray *)photos;
- (PRLAnswer *)addAnswer;

// `small` is the version for the screen. Returns the file name.
- (NSString *)addPhoto:(NSData *)jpeg small:(NSData *)small;
- (NSString *)pathOfPhoto:(NSString *)name;
- (NSString *)pathOfSmallPhoto:(NSString *)name;
- (void)save;
@end

extern NSString *const PRLChatsDidChange; // the list of chats, or a title

@interface PRLStore : NSObject
+ (PRLStore *)shared;
- (NSArray *)chats;   // the newest first. Their messages load when you ask for them.
- (PRLChat *)newChat; // not in the list until it is saved
- (void)remove:(PRLChat *)chat;
- (NSArray *)chatsWithText:(NSString *)text; // reads all chats, so call it in the background
@end
