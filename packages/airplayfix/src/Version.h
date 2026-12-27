// The name and version with which iOS 6 introduces itself to an AirPlay speaker.
#include <stddef.h>

// Both texts have the same length, so one can replace the other in memory.
#define OLD_VERSION "AirPlay/160.10"
#define NEW_VERSION "AirPlay/380.20"

// The first complete OLD_VERSION between `start` and `end`, or NULL. The final 0 belongs to it, so
// a longer text such as "AirPlay/160.101" does not match.
char *FindOldVersion(char *start, char *end);
