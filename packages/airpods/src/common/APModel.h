// The headphones that use the control channel: product number, name and pictures.
#import <Foundation/Foundation.h>

@interface APModel : NSObject
@property (nonatomic, readonly) NSString *name;
@property (nonatomic, readonly) NSString *pictures; // the first part of the picture names in res/
@property (nonatomic, readonly) BOOL isHeadphones;  // one battery, no case

// Return nil if this is not a product from Apple or Beats.
+ (APModel *)modelWithProduct:(int)product;

// Return the product number that a Bluetooth device reported when it paired, or 0.
+ (int)productOfAddress:(NSString *)address;

// Return the address of the headphones that this phone used last, or nil.
+ (NSString *)lastUsedAddress:(NSString **)name;
@end

extern const int APProductAirPodsPro2;
