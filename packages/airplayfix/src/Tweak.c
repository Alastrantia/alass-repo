// AirPlayFix runs in mediaserverd, the program of iOS that plays all sounds.
//
// The problem: iOS 6 introduces itself to a speaker as "AirPlay/160.10". A HomePod with software 27
// answers "403 Forbidden" to each version below approximately 250, but it still knows the old
// protocol.
//
// The solution: this tweak changes the text in the memory of mediaserverd to a newer version. It
// changes no file of iOS and nothing on the speaker.
#include "Section.h"
#include "Version.h"
#include <mach-o/dyld.h>
#include <mach/mach.h>
#include <string.h>
#include <syslog.h>

// The linker makes this name. Its address is the start of this library.
extern const struct mach_header __dso_handle;

// The text is in memory that is read-only. Make its pages writable for a moment.
static kern_return_t Overwrite(char *text, const char *newText, size_t size) {
    vm_address_t first = trunc_page((vm_address_t)text);
    vm_size_t length = round_page((vm_address_t)text + size) - first;
    vm_prot_t writable = VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY;
    kern_return_t result = vm_protect(mach_task_self(), first, length, false, writable);
    if (result != KERN_SUCCESS) return result;
    memcpy(text, newText, size);
    return vm_protect(mach_task_self(), first, length, false, VM_PROT_READ | VM_PROT_EXECUTE);
}

// The system calls this for each library, because the text is not in mediaserverd itself.
static void LibraryLoaded(const struct mach_header *image, intptr_t slide) {
    // This library contains the old version too. If it changes its own memory, it crashes.
    if (image == &__dso_handle) return;
    Section strings = FindSection(image, "__TEXT", "__cstring");
    char *end = strings.start + strings.size;
    for (char *text = strings.start; (text = FindOldVersion(text, end)); text++) {
        kern_return_t result = Overwrite(text, NEW_VERSION, sizeof NEW_VERSION);
        syslog(LOG_NOTICE, "AirPlayFix: " OLD_VERSION " is now " NEW_VERSION " (result %d)",
               result);
    }
}

__attribute__((constructor)) static void Start(void) {
    _dyld_register_func_for_add_image(LibraryLoaded);
    syslog(LOG_NOTICE, "AirPlayFix: loaded");
}
