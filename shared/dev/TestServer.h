// A small server in the test builds (`./build --dev`). The tests send it commands to move around in
// the app, and ask it what is on the screen. It listens on this device only, not on the Wi-Fi.
//
// One connection carries one command: "name argument". The answer is a text, JSON or a PNG.
// Each app adds its own commands. These commands are in all apps (see TestServer.m):
//   tree      each visible view, as JSON (see ViewTree.h)
//   shot      a PNG of the screen
//   press X   touch the control with the title or accessibility label X
//   touch X,Y touch the control at this position (only its action, without a real touch)
//   type X    put the text X into the text field that has the keyboard, or into the first one
//   row S,N   select row N in section S of the list ("row N": section 0)
//   scroll Y  scroll the largest list to Y
//   screen    the class name of the screen in front
//   frames    frames per second in the next 2 seconds
//   state     memory and processor use
#import <UIKit/UIKit.h>

// Returns an NSString, NSData, or an array or dictionary for JSON. Runs on the main thread.
typedef id (^TestCommand)(NSString *argument);

@interface TestServer : NSObject
+ (void)addCommand:(NSString *)name block:(TestCommand)block;
@end
