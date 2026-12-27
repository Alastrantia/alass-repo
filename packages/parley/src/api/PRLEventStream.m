#import "PRLEventStream.h"
#import "PRLCore.h"

@implementation PRLEventStream {
    NSMutableData *_line; // the start of a line that is not complete
}

- (id)init {
    if ((self = [super init])) _line = [NSMutableData data];
    return self;
}

// Each event of the Claude API has all its data in one line, and the data contains the type too. So
// the other lines are not important.
static NSDictionary *EventOfLine(NSData *line) {
    static const char prefix[] = "data:";
    const NSUInteger length = sizeof prefix - 1;
    if (line.length <= length || memcmp(line.bytes, prefix, length)) return nil;
    NSData *json = [line subdataWithRange:NSMakeRange(length, line.length - length)];
    NSDictionary *event = PRLDictionary(PRLJSONObject(json));
    return event.count ? event : nil;
}

- (NSArray *)eventsWithData:(NSData *)data {
    NSMutableArray *events = [NSMutableArray array];
    const char *start = data.bytes, *end = start + data.length;
    while (start < end) {
        const char *lineEnd = memchr(start, '\n', end - start);
        [_line appendBytes:start length:(lineEnd ?: end) - start];
        if (!lineEnd) break;
        NSDictionary *event = EventOfLine(_line);
        if (event) [events addObject:event];
        _line.length = 0;
        start = lineEnd + 1;
    }
    return events;
}

@end
