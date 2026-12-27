// Lets the tests control the network of an app. The networking code of each app reads these values
// in the test builds. Commands: "offline 1", "offline 0" and "server PORT".
#import <Foundation/Foundation.h>

extern BOOL TestNetworkOffline; // act as with no internet connection

// The port of a stand-in server on this device, or 0 for the real internet. Then each connection
// goes there, without encryption. ALASS_SERVER sets it at the start of the app.
extern int TestNetworkServer;
