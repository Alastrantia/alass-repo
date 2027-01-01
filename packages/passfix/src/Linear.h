// Draws barcodes that have only lines. iOS 6 can draw QR, PDF417 and Aztec, but none of these.
#include <stdbool.h>
#include <stddef.h>

typedef enum {
    LinearNone,
    LinearCode128,
    LinearCode39,
    LinearEAN13,
    LinearITF,
    LinearCodabar,
} LinearFormat;

// PassKit shows a wide barcode in a frame of 245 x 64 points. These are the pixels of an iPhone 4.
enum { LinearWidth = 490, LinearHeight = 128 };

// Write one row of pixels: 0 is black and 255 is white. Return false if the format cannot contain
// the text, or if the barcode is too wide.
bool DrawLinearCode(LinearFormat format, const unsigned char *text, size_t length,
                    unsigned char row[LinearWidth]);
