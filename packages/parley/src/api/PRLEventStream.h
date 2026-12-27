// Takes the parts of a stream of server-sent events and gives complete events.
//
//     event: content_block_delta
//     data: {"type": "content_block_delta", ...}
//     (empty line)
#import <Foundation/Foundation.h>

@interface PRLEventStream : NSObject
- (NSArray *)eventsWithData:(NSData *)data; // the events that are complete now, as dictionaries
@end
