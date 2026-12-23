#include <ApplicationServices/ApplicationServices.h>

// Undocumented, but the only exact link between an Accessibility window and its
// picture. Weakly linked, so the app still starts if macOS ever removes it.
extern AXError _AXUIElementGetWindow(AXUIElementRef element, CGWindowID *identifier)
    __attribute__((weak_import));

/// The window's ID, or 0 if it is unavailable.
static inline CGWindowID ExposeWindowID(AXUIElementRef element) {
    CGWindowID identifier = 0;
    if (_AXUIElementGetWindow == NULL) return 0;
    return _AXUIElementGetWindow(element, &identifier) == kAXErrorSuccess ? identifier : 0;
}
