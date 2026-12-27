#include "Section.h"
#include <string.h>

// An image starts with a header. After it come the load commands, and each segment command contains
// the list of its sections. The names have 16 bytes, without a final 0 if they use all of them.
Section FindSection(const struct mach_header *image, const char *segment, const char *section) {
    const struct load_command *command = (const void *)(image + 1);
    ptrdiff_t slide = 0; // the difference between the address in the file and in memory
    for (uint32_t i = 0; i < image->ncmds; i++) {
        if (command->cmd == LC_SEGMENT) {
            const struct segment_command *info = (const void *)command;
            const struct section *sections = (const void *)(info + 1);
            // __TEXT contains the header, so its address in memory is known. It is always first.
            if (!strncmp(info->segname, "__TEXT", 16)) slide = (char *)image - (char *)info->vmaddr;
            for (uint32_t k = 0; k < info->nsects; k++)
                if (!strncmp(sections[k].segname, segment, 16) &&
                    !strncmp(sections[k].sectname, section, 16))
                    return (Section){(char *)sections[k].addr + slide, sections[k].size};
        }
        command = (const void *)((const char *)command + command->cmdsize);
    }
    return (Section){NULL, 0};
}
