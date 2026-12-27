#include "Version.h"
#include <string.h>

_Static_assert(sizeof OLD_VERSION == sizeof NEW_VERSION, "the texts must have the same length");

char *FindOldVersion(char *start, char *end) {
    return start < end ? memmem(start, end - start, OLD_VERSION, sizeof OLD_VERSION) : NULL;
}
