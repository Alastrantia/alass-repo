// What the user selected, the API key, and how much money the app used.
#import <Foundation/Foundation.h>

@interface PRLSettings : NSObject

// ---- for new chats ----
+ (NSString *)model;
+ (NSString *)effort; // "low", "medium", "high", "xhigh" or "max"
+ (void)setModel:(NSString *)model effort:(NSString *)effort;
+ (BOOL)usesSearch;
+ (void)setUsesSearch:(BOOL)usesSearch;
+ (NSString *)instructions; // what Claude must know in each chat
+ (void)setInstructions:(NSString *)instructions;

// ---- the look ----
+ (int)textSize; // 0: small, 1: medium, 2: large
+ (void)setTextSize:(int)textSize;

// ---- the API key: in the keychain of iOS, encrypted ----
+ (NSString *)key;              // nil if there is none
+ (BOOL)setKey:(NSString *)key; // nil removes it. NO if iOS could not save it.

// ---- money, in US dollars ----
+ (void)addCost:(double)cost;
+ (double)costThisMonth;
+ (double)costLastMonth;

@end
