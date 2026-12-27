#import "PRLWork.h"
#import "PRLCore.h"
#import "PRLMarkdown.h"
#import <UIKit/UIKit.h>

NSString *const PRLWorkDidChange = @"PRLWorkDidChange";

@implementation PRLWork

static NSMutableDictionary *Exchanges(void) { // ID of the chat -> PRLExchange
    static NSMutableDictionary *exchanges;
    if (!exchanges) exchanges = [NSMutableDictionary dictionary];
    return exchanges;
}

+ (PRLExchange *)exchangeOf:(PRLChat *)chat {
    return Exchanges()[chat.identifier];
}

+ (PRLExchange *)startAnswerFor:(PRLChat *)chat {
    PRLExchange *exchange = [[PRLExchange alloc] initWithChat:chat];
    Exchanges()[chat.identifier] = exchange;
    UIApplication *application = [UIApplication sharedApplication];
    application.networkActivityIndicatorVisible = YES;
    // iOS 6 lets an app work for 10 minutes after the user leaves it.
    __block UIBackgroundTaskIdentifier task =
        [application beginBackgroundTaskWithExpirationHandler:^{ [exchange stop]; }];
    exchange.onEnd = ^{
        [Exchanges() removeObjectForKey:chat.identifier];
        application.networkActivityIndicatorVisible = Exchanges().count > 0;
        [self answerDidEnd:chat];
        [application endBackgroundTask:task];
    };
    [chat save];
    [exchange start];
    [[NSNotificationCenter defaultCenter] postNotificationName:PRLWorkDidChange object:chat];
    return exchange;
}

+ (void)answerDidEnd:(PRLChat *)chat {
    PRLAnswer *answer = chat.messages.lastObject;
    if (!chat.title.length && answer.text.length) PRLMakeTitle(chat);
    [[NSNotificationCenter defaultCenter] postNotificationName:PRLWorkDidChange object:chat];
    if ([UIApplication sharedApplication].applicationState == UIApplicationStateActive) return;
    UILocalNotification *note = [UILocalNotification new];
    NSString *start = PRLStart(PRLPlainText(answer.text), 120);
    note.alertBody = answer.errorText ?: [NSString stringWithFormat:Tr(@"Claude: %@"), start];
    note.soundName = UILocalNotificationDefaultSoundName;
    note.userInfo = @{@"chat" : chat.identifier};
    [[UIApplication sharedApplication] presentLocalNotificationNow:note];
}

@end
