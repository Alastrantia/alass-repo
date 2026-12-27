// Finds a part of a loaded program or library in memory.
#include <mach-o/loader.h>
#include <stddef.h>

typedef struct {
    char *start; // NULL if the image does not have this section
    size_t size;
} Section;

// For example FindSection(image, "__TEXT", "__cstring"): all C strings of the image.
Section FindSection(const struct mach_header *image, const char *segment, const char *section);
