// Small helpers that all files use: texts, threads, files, and values from JSON.
#import <Foundation/Foundation.h>

// The English text is the key. res/de.lproj contains the German text.
#define Tr(text) ([[NSBundle mainBundle] localizedStringForKey:(text) value:nil table:nil])

void PRLMain(dispatch_block_t work);
void PRLBackground(dispatch_block_t work);

// A path in the data folder of the app. It makes the folders on the way.
NSString *PRLDataPath(NSString *name);

// Small values that stay when the app ends. Use them on the main thread.
id PRLSavedValue(NSString *key);
void PRLSaveValue(NSString *key, id value); // nil removes the value

// Data from a server can have a different type than expected. These return an empty value then.
NSString *PRLString(id value);
NSDictionary *PRLDictionary(id value);
NSArray *PRLArray(id value);
double PRLNumber(id value);

NSData *PRLJSONData(id object);
id PRLJSONObject(NSData *data); // nil if the data is damaged

NSString *PRLStart(NSString *text, NSUInteger length); // never cuts an emoji in two
NSString *PRLTrimmed(NSString *text); // without spaces and empty lines at both ends
