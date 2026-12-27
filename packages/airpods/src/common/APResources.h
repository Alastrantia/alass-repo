// Texts, pictures and preferences. SpringBoard, Settings and the app use the same files.
#import <UIKit/UIKit.h>

NSString *APText(NSString *key);   // the text in the language of the phone
UIImage *APImage(NSString *name);  // a picture from res/, already unpacked
void APPreloadImages(int product); // load the pictures of the popup in the background

// The preferences of the tweak itself. The settings of the AirPods are in the AirPods.
BOOL APPreference(NSString *key, BOOL standard);
void APSetPreference(NSString *key, id value);
extern const char *const APPreferencesChanged; // a Darwin notification
// Darwin notifications that ask SpringBoard to do this
extern const char *const APConnect, *const APDisconnect;

NSString *APPhoneAddress(void); // the Bluetooth address of this phone
