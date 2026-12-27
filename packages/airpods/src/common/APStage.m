#import "APStage.h"
#import "APModel.h"
#import "APPods.h"
#import "APResources.h"

UILabel *APMakeLabel(UIFont *font, UIColor *color, UIColor *shadowColor, CGFloat shadowOffset) {
    UILabel *label = [UILabel new];
    label.font = font;
    label.textColor = color;
    label.shadowColor = shadowColor;
    label.shadowOffset = CGSizeMake(0, shadowOffset);
    label.backgroundColor = [UIColor clearColor];
    label.textAlignment = NSTextAlignmentCenter;
    return label;
}

// ---- one product on its battery ----

// The pictures slab*.png: a glass battery of 84 x 14 points, with a margin of 10 points for its
// glow.
static const CGFloat SlabWidth = 104, SlabHeight = 34, SlabMargin = 10, GlassWidth = 84;
// The ends of the battery are not vertical. The charge starts and ends this far from the corners.
static const CGFloat LeftSlant = 6.5, RightSlant = 13;
static const CGFloat StageHeight = 118;
static const CGFloat Floor = StageHeight - 37;  // here the product touches the glass
static const CGFloat ReflectionHeight = 17;     // the lowest part of each product picture
static const int LowLevel = 20, FullLevel = 97; // percent; above FullLevel there is no front edge

@interface APStand : UIView
- (id)initWithPicture:(NSString *)name onLightPage:(BOOL)isOnLightPage;
- (void)showBattery:(APBattery)battery animated:(BOOL)animated;
@end

@implementation APStand {
    UIImageView *_product, *_glass, *_charge, *_chargeEdge, *_bolt;
    UIView *_chargeClip; // shows only the left part of the charge
    UILabel *_percent;
}

- (id)initWithPicture:(NSString *)name onLightPage:(BOOL)isOnLightPage {
    if (!(self = [super initWithFrame:CGRectMake(0, 0, SlabWidth, StageHeight)])) return nil;
    CGFloat slabTop = Floor - 15;

    UIImage *picture = APImage(name);
    CGSize size = picture.size;
    _product = [[UIImageView alloc] initWithImage:picture];
    _product.frame = CGRectMake(roundf(SlabWidth - size.width) / 2,
                                Floor - (size.height - ReflectionHeight), size.width, size.height);

    _glass = [[UIImageView alloc] initWithImage:APImage(@"slab")];
    _glass.frame = CGRectMake(0, slabTop, SlabWidth, SlabHeight);

    _charge = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, SlabWidth, SlabHeight)];
    _chargeClip = [[UIView alloc] initWithFrame:_glass.frame];
    _chargeClip.clipsToBounds = YES;
    [_chargeClip addSubview:_charge];
    _chargeEdge = [UIImageView new];

    UIColor *slate = [UIColor colorWithRed:.30 green:.34 blue:.42 alpha:1];
    UIFont *font = [UIFont boldSystemFontOfSize:15];
    _percent = isOnLightPage ? APMakeLabel(font, slate, [UIColor whiteColor], 1)
                             : APMakeLabel(font, [UIColor whiteColor], [UIColor blackColor], -1);
    _percent.frame = CGRectMake(0, Floor + 13, SlabWidth, 20);
    _bolt = [[UIImageView alloc] initWithImage:APImage(@"bolt")];

    for (UIView *view in @[ _product, _glass, _chargeClip, _chargeEdge, _percent, _bolt ])
        [self addSubview:view];
    return self;
}

- (void)placeChargeAtLevel:(int)level {
    CGFloat length = GlassWidth - LeftSlant - RightSlant;
    CGFloat end =
        level >= FullLevel ? SlabWidth : SlabMargin + LeftSlant + length * level / FullLevel;
    CGFloat top = _glass.frame.origin.y;
    _chargeClip.frame = CGRectMake(0, top, end, SlabHeight);
    _chargeEdge.frame = CGRectMake(end - 1, top, 14, SlabHeight);
    _chargeEdge.alpha = level > 0 && level < FullLevel;
}

- (void)placeBolt {
    CGFloat shift = _bolt.hidden ? 0 : 5; // text and bolt together are in the center
    CGFloat textWidth = [_percent.text sizeWithFont:_percent.font].width;
    CGFloat center = SlabWidth / 2 - shift;
    _percent.center = CGPointMake(center, _percent.center.y);
    _bolt.frame =
        CGRectMake(roundf(center + textWidth / 2 + 3), _percent.frame.origin.y + 3, 8, 14);
}

- (void)showBattery:(APBattery)battery animated:(BOOL)animated {
    BOOL isVisible = battery.isKnown && battery.isConnected;
    BOOL isLow = battery.level <= LowLevel && !battery.isCharging;
    NSString *color = isLow ? @"slab-red" : @"slab-green";
    _charge.image = APImage(color);
    _chargeEdge.image = APImage([color stringByAppendingString:@"-cap"]);
    _chargeClip.hidden = _chargeEdge.hidden = !isVisible;
    _product.alpha = isVisible ? 1 : .35;
    _percent.alpha = isVisible ? 1 : .5;
    _percent.text = isVisible ? [NSString stringWithFormat:@"%d %%", battery.level] : @"–";
    _bolt.hidden = !(isVisible && battery.isCharging);
    [self placeBolt];

    int level = isVisible ? battery.level : 0;
    if (!animated || !level) {
        [self placeChargeAtLevel:level];
        return;
    }
    [self placeChargeAtLevel:0];
    // A full battery needs more time than an empty one, so that all of them fill at the same speed.
    [UIView animateWithDuration:.25 + level * .009
        delay:.35
        options:UIViewAnimationOptionCurveEaseOut
        animations:^{
            [self placeChargeAtLevel:level];
            _chargeEdge.alpha = 1;
        }
        completion:^(BOOL finished) { [self placeChargeAtLevel:level]; }];
}

@end

// ---- all products next to each other ----

@implementation APStage {
    NSMutableDictionary *_stands; // APBatteryPart -> APStand
    NSString *_layout;            // what the stands show now: the pictures, and if there is a case
}

+ (CGFloat)height {
    return StageHeight;
}

- (void)showPods:(APPods *)pods animated:(BOOL)animated {
    APModel *model =
        [APModel modelWithProduct:pods.product] ?: [APModel modelWithProduct:APProductAirPodsPro2];
    BOOL hasCase = !model.isHeadphones && [pods battery:APCase].isConnected;
    NSString *layout = [NSString stringWithFormat:@"%@ %d", model.pictures, hasCase];
    if (![layout isEqual:_layout]) {
        BOOL isFirst = _layout == nil;
        _layout = layout;
        [self placeStandsForModel:model hasCase:hasCase animated:!isFirst];
    }
    for (NSNumber *part in _stands) {
        APBattery battery = [pods battery:part.intValue];
        if (model.isHeadphones && !battery.isKnown) {
            // Some Beats report a left and a right battery although they are one piece.
            int level = pods.lowestLevel;
            battery = (APBattery){.isKnown = level >= 0, .isConnected = level >= 0, .level = level};
        }
        [_stands[part] showBattery:battery animated:animated];
    }
}

- (void)placeStandsForModel:(APModel *)model hasCase:(BOOL)hasCase animated:(BOOL)animated {
    NSArray *parts = model.isHeadphones ? @[ @(APHeadphones) ]
                     : hasCase          ? @[ @(APLeft), @(APRight), @(APCase) ]
                                        : @[ @(APLeft), @(APRight) ];
    CGFloat distance = hasCase ? 96 : 116;
    CGFloat x = roundf(self.bounds.size.width / 2 - (parts.count - 1) * distance / 2);
    NSDictionary *oldStands = _stands;
    _stands = [NSMutableDictionary dictionary];

    for (NSNumber *part in parts) {
        NSString *picture = model.pictures;
        if (!model.isHeadphones) {
            NSString *suffix = @[ @"l", @"r", @"c" ][part.intValue];
            picture = [NSString stringWithFormat:@"%@-%@", model.pictures, suffix];
        }
        APStand *stand = [[APStand alloc] initWithPicture:picture onLightPage:_isOnLightPage];
        UIView *oldStand = oldStands[part];
        CGPoint target = CGPointMake(x, StageHeight / 2);
        stand.center = oldStand ? oldStand.center : target;
        stand.alpha = oldStand || !animated ? 1 : 0;
        [self addSubview:stand];
        _stands[part] = stand;
        x += distance;
        if (!animated) continue;
        [UIView animateWithDuration:.3
                         animations:^{
                             stand.center = target;
                             stand.alpha = 1;
                         }];
    }
    [oldStands.allValues makeObjectsPerformSelector:@selector(removeFromSuperview)];
}

@end
