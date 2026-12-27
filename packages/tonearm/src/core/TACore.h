// The basic helpers that all files use: texts, log, notifications, files, preferences and threads.
// This header also imports the model, the network and the YouTube headers.
// Files that import only this header also build on the Mac (see tools/).
#import <Foundation/Foundation.h>
#import "TATrack.h"
#import "TAHTTP.h"
#import "TAYouTube.h"
#import "TAVolume.h"

// The English text is the key. res/de.lproj holds the German text.
#define Tr(s) ([[NSBundle mainBundle] localizedStringForKey:(s) value:nil table:nil])

#define TALog(...) NSLog(@"[Tonearm] " __VA_ARGS__)

extern NSString *const TALibraryChanged;   // userInfo: none
extern NSString *const TADownloadsChanged; // userInfo: @"id" when a single track moved
extern NSString *const TAPlayerChanged;    // track, state or queue changed

// ---- files
NSString *TADocs(NSString *subpath);   // ~/Documents/<subpath>, makes the parent folders
NSString *TACaches(NSString *subpath); // the same, in the cache folder
NSString *TAClock(double seconds);     // 3:07, 1:02:33
int TASecondsFromClock(NSString *text);

// ---- preferences
BOOL TAPref(NSString *key);
void TASetPref(NSString *key, BOOL on);

// ---- threads and errors
void TABackground(dispatch_block_t work);
void TAMain(dispatch_block_t work);
NSError *TAError(NSString *message);
