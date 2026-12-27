// The MP4 parser (see TAMP4.h). All numbers in an MP4 file are big-endian. A file is a tree of
// boxes: 4 bytes of size, 4 bytes of type, then the content.
#import "TAMP4.h"

@implementation TASegment {
  @public
    uint32_t *_offsets, *_sizes;
}
- (void)dealloc {
    free(_offsets);
    free(_sizes);
}
@end

static inline uint32_t Read32(const uint8_t *p) {
    return (uint32_t)p[0] << 24 | p[1] << 16 | p[2] << 8 | p[3];
}
static inline uint64_t Read64(const uint8_t *p) {
    return (uint64_t)Read32(p) << 32 | Read32(p + 4);
}

// Finds the box `type` directly inside [data, data + length). Returns its content.
static const uint8_t *FindBox(const uint8_t *data, size_t length, const char *type,
                              size_t *contentLength) {
    size_t position = 0;
    while (position + 8 <= length) {
        size_t boxSize = Read32(data + position), headerSize = 8;
        if (boxSize == 1 && position + 16 <= length) { // the size is in the next 8 bytes
            boxSize = (size_t)Read64(data + position + 8);
            headerSize = 16;
        }
        if (boxSize < headerSize || position + boxSize > length) return NULL;
        if (memcmp(data + position + 4, type, 4) == 0) {
            *contentLength = boxSize - headerSize;
            return data + position + headerSize;
        }
        position += boxSize;
    }
    return NULL;
}
// Follows a path of boxes such as "trak/mdia/mdhd".
static const uint8_t *FindBoxAtPath(const uint8_t *data, size_t length, const char *path,
                                    size_t *contentLength) {
    while (data && *path) {
        data = FindBox(data, length, path, &length);
        path += 4;
        if (*path == '/') path++;
    }
    *contentLength = length;
    return data;
}

#pragma mark index

// HE-AAC shows only in the AudioSpecificConfig inside "esds". There, one packet decodes to 2048
// frames, not 1024.
static void DetectHighEfficiency(const uint8_t *esds, size_t length,
                                 AudioStreamBasicDescription *format) {
    for (size_t k = 4; k + 3 < length; k++)
        if (esds[k] == 0x05) { // the tag of DecoderSpecificInfo
            size_t q = k + 1;
            while (q < length && (esds[q] & 0x80)) // the length can use more than one byte
                q++;
            const uint8_t *config = esds + q + 1;
            if (q + 2 < length) {
                int objectType = config[0] >> 3; // 2: AAC-LC, 5: HE-AAC, 29: HE-AAC v2
                if (objectType == 5 || objectType == 29) {
                    format->mFormatID =
                        objectType == 5 ? kAudioFormatMPEG4AAC_HE : kAudioFormatMPEG4AAC_HE_V2;
                    format->mFramesPerPacket = 2048;
                }
                if (objectType == 2 || objectType == 5 || objectType == 29) break;
            }
        }
}
// The audio format and the decoder configuration, from the "moov" box.
static BOOL ReadFormat(const uint8_t *moov, size_t moovLength, AudioStreamBasicDescription *format,
                       NSData **cookie) {
    size_t length;
    const uint8_t *mdhd = FindBoxAtPath(moov, moovLength, "trak/mdia/mdhd", &length);
    const uint8_t *stsd = FindBoxAtPath(moov, moovLength, "trak/mdia/minf/stbl/stsd", &length);
    if (!mdhd || !stsd || length < 16) return NO;
    // The mp4a sample entry: 8 bytes of box header, 28 bytes of audio fields, then more boxes.
    const uint8_t *entry = stsd + 8;
    size_t entryLength = Read32(entry);
    if (entryLength < 36 || entryLength > length - 8 || memcmp(entry + 4, "mp4a", 4)) return NO;
    size_t esdsLength;
    const uint8_t *esds = FindBox(entry + 36, entryLength - 36, "esds", &esdsLength);
    if (!esds || esdsLength < 4) return NO;
    AudioStreamBasicDescription description = {0};
    description.mFormatID = kAudioFormatMPEG4AAC;
    description.mFramesPerPacket = 1024;
    description.mChannelsPerFrame = entry[24] << 8 | entry[25];
    description.mSampleRate = Read32(entry + 32) >> 16; // 16.16 fixed point
    // AudioToolbox takes the content of "esds" (after version and flags) as the magic cookie.
    *cookie = [NSData dataWithBytes:esds + 4 length:esdsLength - 4];
    DetectHighEfficiency(esds, esdsLength, &description);
    *format = description;
    return YES;
}
BOOL TAMP4ReadIndex(NSData *header, TAMP4Index *index, NSData **cookie) {
    const uint8_t *data = header.bytes;
    size_t length = header.length, moovLength;
    const uint8_t *moov = FindBox(data, length, "moov", &moovLength);
    if (!moov) return NO;
    AudioStreamBasicDescription format;
    NSData *decoderCookie;
    if (!ReadFormat(moov, moovLength, &format, &decoderCookie)) return NO;

    // "sidx" gives the size and the duration of each segment.
    size_t sidxLength;
    const uint8_t *sidx = FindBox(data, length, "sidx", &sidxLength);
    if (!sidx || sidxLength < 32) return NO;
    size_t sidxEnd = (size_t)(sidx - data) + sidxLength;
    double timeScale = Read32(sidx + 8); // ticks per second
    BOOL version1 = sidx[0] == 1;        // version 1 has 64-bit fields
    uint64_t offset = sidxEnd + (version1 ? Read64(sidx + 20) : Read32(sidx + 16));
    const uint8_t *reference = sidx + (version1 ? 28 : 20);
    int count = reference[2] << 8 | reference[3];
    reference += 4;
    if (!count || timeScale <= 0 || (size_t)(reference - sidx) + 12 * (size_t)count > sidxLength)
        return NO;
    TASegmentEntry *entries = calloc(count, sizeof(TASegmentEntry));
    double time = 0;
    for (int i = 0; i < count; i++, reference += 12) {
        entries[i] = (TASegmentEntry){offset, Read32(reference) & 0x7fffffff, time,
                                      Read32(reference + 4) / timeScale, NO};
        offset += entries[i].size;
        time += entries[i].duration;
    }
    index->entries = entries;
    index->count = count;
    index->duration = time;
    index->format = format;
    *cookie = decoderCookie;
    return YES;
}

#pragma mark segment

// The default packet size from "tfhd", or 0.
static uint32_t DefaultPacketSize(const uint8_t *traf, size_t trafLength) {
    size_t length;
    const uint8_t *tfhd = FindBox(traf, trafLength, "tfhd", &length);
    if (!tfhd || length < 8) return 0;
    uint32_t flags = Read32(tfhd) & 0xffffff;
    size_t position = 8; // after version, flags and track id
    if (flags & 1) position += 8;
    if (flags & 2) position += 4;
    if (flags & 8) position += 4;
    return flags & 16 && position + 4 <= length ? Read32(tfhd + position) : 0;
}
TASegment *TAMP4ReadSegment(NSData *data) {
    const uint8_t *bytes = data.bytes;
    uint32_t total = (uint32_t)data.length;
    size_t moofLength, trafLength, trunLength;
    const uint8_t *moof = FindBox(bytes, total, "moof", &moofLength);
    const uint8_t *traf = moof ? FindBox(moof, moofLength, "traf", &trafLength) : NULL;
    const uint8_t *trun = traf ? FindBox(traf, trafLength, "trun", &trunLength) : NULL;
    if (!trun || trunLength < 16) return nil;
    uint32_t defaultSize = DefaultPacketSize(traf, trafLength);

    // "trun" lists the packets. Its flags tell which fields each row has.
    uint32_t flags = Read32(trun) & 0xffffff, count = Read32(trun + 4);
    size_t position = 8;
    uint32_t base = (uint32_t)(moof - 8 - bytes), packetOffset = base;
    if (flags & 1) { // the offset of the first packet, from the start of "moof"
        packetOffset = base + Read32(trun + position);
        position += 4;
    }
    if (flags & 4) position += 4;
    // Number of 4-byte fields in each row.
    int fields = !!(flags & 0x100) + !!(flags & 0x200) + !!(flags & 0x400) + !!(flags & 0x800);
    // Each packet has at least one byte, so a larger count is an error in the file.
    if (count > total || position + (size_t)count * fields * 4 > trunLength) return nil;
    TASegment *segment = [TASegment new];
    segment->_offsets = malloc(4 * (count + 1));
    segment->_sizes = malloc(4 * (count + 1));
    int found = 0;
    for (uint32_t k = 0; k < count; k++, position += fields * 4) {
        // 0x200: the row has a size. It follows the duration (0x100) if the row has one.
        uint32_t size =
            flags & 0x200 ? Read32(trun + position + (flags & 0x100 ? 4 : 0)) : defaultSize;
        if (!size || packetOffset > total || size > total - packetOffset) break;
        segment->_offsets[found] = packetOffset;
        segment->_sizes[found] = size;
        found++;
        packetOffset += size;
    }
    segment.data = data;
    segment.count = found;
    return found ? segment : nil;
}
