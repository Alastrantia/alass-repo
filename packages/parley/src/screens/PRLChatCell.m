#import "PRLChatCell.h"
#import "PRLCore.h"
#import "PRLSkin.h"

const CGFloat PRLChatCellHeight = 62;

// "14:05" today, "Yesterday", "Tuesday" in the last week, or "03.12.26"
static NSString *TimeText(NSTimeInterval time) {
    static NSDateFormatter *hours, *weekdays, *dates;
    if (!hours) {
        hours = [NSDateFormatter new];
        hours.dateStyle = NSDateFormatterNoStyle;
        hours.timeStyle = NSDateFormatterShortStyle;
        weekdays = [NSDateFormatter new];
        weekdays.dateFormat = @"EEEE";
        dates = [NSDateFormatter new];
        dates.dateStyle = NSDateFormatterShortStyle;
    }
    NSCalendar *calendar = [NSCalendar currentCalendar];
    NSDate *date = [NSDate dateWithTimeIntervalSince1970:time], *day, *today;
    [calendar rangeOfUnit:NSDayCalendarUnit startDate:&day interval:NULL forDate:date];
    [calendar rangeOfUnit:NSDayCalendarUnit startDate:&today interval:NULL forDate:[NSDate date]];
    NSInteger days = round([today timeIntervalSinceDate:day] / 86400);
    if (days <= 0) return [hours stringFromDate:date];
    if (days == 1) return Tr(@"Yesterday");
    return [(days < 7 ? weekdays : dates) stringFromDate:date];
}

@interface PRLChatCellView : UIView
@property (nonatomic, copy) NSString *title, *time, *preview;
@end

@implementation PRLChatCellView

- (void)drawRect:(CGRect)rect {
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetShadowWithColor(context, CGSizeMake(0, 1), 0,
                                [UIColor colorWithWhite:1 alpha:.7].CGColor);
    CGFloat timeWidth = ceilf([_time sizeWithFont:PRLFont(13)].width);
    [PRLRust set];
    [_time drawInRect:CGRectMake(306 - timeWidth, 14, timeWidth, 16) withFont:PRLFont(13)];
    [PRLInk set];
    [_title drawInRect:CGRectMake(16, 10, 280 - timeWidth, 22)
              withFont:PRLSerifBoldFont(17)
         lineBreakMode:NSLineBreakByTruncatingTail];
    [PRLFadedInk set];
    [_preview drawInRect:CGRectMake(16, 33, 288, 18)
                withFont:PRLFont(14)
           lineBreakMode:NSLineBreakByTruncatingTail];
    CGContextSetShadowWithColor(context, CGSizeZero, 0, NULL);
    [Picture(@"line") drawInRect:CGRectMake(16, PRLChatCellHeight - 2, 288, 2)];
}

@end

@implementation PRLChatCell {
    PRLChatCellView *_view;
}

- (id)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if ((self = [super initWithStyle:style reuseIdentifier:identifier])) {
        _view = [[PRLChatCellView alloc] initWithFrame:CGRectMake(0, 0, 320, PRLChatCellHeight)];
        _view.backgroundColor = [UIColor clearColor];
        _view.contentMode = UIViewContentModeLeft;
        [self.contentView addSubview:_view];
        self.backgroundColor = [UIColor clearColor];
        self.selectedBackgroundView = [[UIImageView alloc] initWithImage:Picture(@"row-down")];
        self.isAccessibilityElement = YES;
    }
    return self;
}

- (void)showChat:(PRLChat *)chat isWriting:(BOOL)isWriting {
    _view.title = chat.title.length ? chat.title : Tr(@"New Chat");
    _view.time = TimeText(chat.changeTime);
    _view.preview = isWriting ? Tr(@"Claude is writing…") : chat.preview;
    [_view setNeedsDisplay];
    self.accessibilityLabel = _view.title;
}

@end
