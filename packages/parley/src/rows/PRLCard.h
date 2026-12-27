// A card of white paper for a program or a table. It has a head, and it can go over several rows.
#import <UIKit/UIKit.h>

extern const CGFloat PRLCardHeadHeight; // 26

void PRLDrawCardHead(CGFloat height);
void PRLDrawCardMiddle(CGFloat y, CGFloat height);
void PRLDrawCardEnd(CGFloat y, CGFloat height);
