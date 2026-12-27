// NOANIM(x) runs x without the implicit animations of Core Animation. Use it for each layer change
// that a display link or a gesture drives: the change must show at once.
#import <QuartzCore/QuartzCore.h>

#define NOANIM(x)                                                                                  \
    do {                                                                                           \
        [CATransaction begin];                                                                     \
        [CATransaction setDisableActions:YES];                                                     \
        x;                                                                                         \
        [CATransaction commit];                                                                    \
    } while (0)
