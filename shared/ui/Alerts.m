#import "Alerts.h"
#import <objc/runtime.h>
#if TARGET_OS_MACCATALYST
#import "dev/TestServer.h"

static NSArray *choices; // of the last ShowChoices
static void (^chooseDone)(NSInteger index);

@interface MacAlerts : NSObject
@end
@implementation MacAlerts
+ (void)load {
    [TestServer addCommand:@"choose"
                     block:^id(NSString *title) {
                         NSUInteger index = [choices indexOfObject:title];
                         if (index == NSNotFound)
                             return [NSString stringWithFormat:@"no such button in %@", choices];
                         // The red button is the last one in the list.
                         BOOL isRed =
                             objc_getAssociatedObject(choices, "red") && index == choices.count - 1;
                         chooseDone(isRed ? -1 : index);
                         return nil;
                     }];
}
@end

void ShowAlert(NSString *title, NSString *text) {}

void AskForText(NSString *title, NSString *message, NSString *value, NSString *placeholder,
                NSString *okTitle, void (^done)(NSString *text)) {
    done(value.length ? value : @"Test");
}

void AskForOK(NSString *title, NSString *message, NSString *okTitle, dispatch_block_t done) {
    done();
}

void ShowChoices(NSString *title, NSArray *titles, NSString *redTitle, UIView *view,
                 void (^done)(NSInteger index)) {
    choices = redTitle ? [titles arrayByAddingObject:redTitle] : [titles copy];
    objc_setAssociatedObject(choices, "red", redTitle, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    chooseDone = [done copy];
}

#else

static NSString *CancelTitle(void) {
    return [[NSBundle mainBundle] localizedStringForKey:@"Cancel" value:nil table:nil];
}

// The delegate of one alert or sheet. It holds the block for the answer.
@interface AlertDelegate : NSObject <UIAlertViewDelegate, UIActionSheetDelegate>
@property (nonatomic, copy) void (^text)(NSString *text);
@property (nonatomic, copy) dispatch_block_t plain;
@property (nonatomic, copy) void (^choice)(NSInteger index);
@end

@implementation AlertDelegate

// An alert does not keep its delegate. So the delegate belongs to the alert as an extra object.
- (void)attachTo:(id)alert {
    static char key;
    [alert setDelegate:self];
    objc_setAssociatedObject(alert, &key, self, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (void)alertView:(UIAlertView *)alert didDismissWithButtonIndex:(NSInteger)index {
    if (index == alert.cancelButtonIndex) return;
    if (_text) {
        NSString *entry = [[alert textFieldAtIndex:0].text
            stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (entry.length) _text(entry);
    }
    if (_plain) _plain();
}

- (void)actionSheet:(UIActionSheet *)sheet didDismissWithButtonIndex:(NSInteger)index {
    if (index == sheet.cancelButtonIndex || index < 0) return;
    _choice(index == sheet.destructiveButtonIndex ? -1 : index);
}

@end

static UIAlertView *MakeAlert(NSString *title, NSString *message, NSString *cancelTitle,
                              NSString *okTitle) {
    return [[UIAlertView alloc] initWithTitle:title
                                      message:message
                                     delegate:nil
                            cancelButtonTitle:cancelTitle
                            otherButtonTitles:okTitle, nil];
}

void ShowAlert(NSString *title, NSString *text) {
    [MakeAlert(title, text, @"OK", nil) show];
}

void AskForText(NSString *title, NSString *message, NSString *value, NSString *placeholder,
                NSString *okTitle, void (^done)(NSString *text)) {
    UIAlertView *alert = MakeAlert(title, message, CancelTitle(), okTitle);
    alert.alertViewStyle = UIAlertViewStylePlainTextInput;
    UITextField *field = [alert textFieldAtIndex:0];
    field.text = value;
    field.placeholder = placeholder;
    field.autocapitalizationType = UITextAutocapitalizationTypeSentences;
    field.clearButtonMode = UITextFieldViewModeWhileEditing;
    AlertDelegate *delegate = [AlertDelegate new];
    delegate.text = done;
    [delegate attachTo:alert];
    [alert show];
}

void AskForOK(NSString *title, NSString *message, NSString *okTitle, dispatch_block_t done) {
    UIAlertView *alert = MakeAlert(title, message, CancelTitle(), okTitle);
    AlertDelegate *delegate = [AlertDelegate new];
    delegate.plain = done;
    [delegate attachTo:alert];
    [alert show];
}

void ShowChoices(NSString *title, NSArray *titles, NSString *redTitle, UIView *view,
                 void (^done)(NSInteger index)) {
    UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:title
                                                       delegate:nil
                                              cancelButtonTitle:nil
                                         destructiveButtonTitle:nil
                                              otherButtonTitles:nil];
    sheet.actionSheetStyle = UIActionSheetStyleBlackTranslucent;
    // Add the buttons one by one: their number is not fixed. Cancel is the last one.
    for (NSString *item in titles)
        [sheet addButtonWithTitle:item];
    if (redTitle) sheet.destructiveButtonIndex = [sheet addButtonWithTitle:redTitle];
    sheet.cancelButtonIndex = [sheet addButtonWithTitle:CancelTitle()];
    AlertDelegate *delegate = [AlertDelegate new];
    delegate.choice = done;
    [delegate attachTo:sheet];
    [sheet showInView:view.window ?: view];
}

#endif
