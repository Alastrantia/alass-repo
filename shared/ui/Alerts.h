// Alerts and action sheets of iOS 6, with blocks in place of a delegate.
#import <UIKit/UIKit.h>

void ShowAlert(NSString *title, NSString *text);

// Asks for a text. The block does not run if the user selects "Cancel" or enters nothing.
void AskForText(NSString *title, NSString *message, NSString *value, NSString *placeholder,
                NSString *okTitle, void (^done)(NSString *text));

void AskForOK(NSString *title, NSString *message, NSString *okTitle, dispatch_block_t done);

// A list of buttons. `redTitle` is for a button that deletes something, or nil. The block gets the
// index of the button, or -1 for the red one. It does not run for "Cancel".
void ShowChoices(NSString *title, NSArray *titles, NSString *redTitle, UIView *view,
                 void (^done)(NSInteger index));

// On the Mac no alert opens, because the screen tests could not close it. AskForText and AskForOK
// get the answer "OK" immediately. The command "choose TITLE" selects a button of ShowChoices.
