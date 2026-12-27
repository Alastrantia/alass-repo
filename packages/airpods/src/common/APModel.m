#import "APModel.h"

const int APProductAirPodsPro2 = 0x2014;

#if TARGET_OS_OSX // the unit tests: a file in the current folder
static NSString *const PairedDevices = @"paired.plist";
#else
static NSString *const PairedDevices =
    @"/var/mobile/Library/Preferences/com.apple.MobileBluetooth.devices.plist";
#endif
static const int VendorApple = 76;

typedef struct {
    int product;
    __unsafe_unretained NSString *name, *pictures;
    BOOL isHeadphones;
} Entry;

// The product numbers and names are the same as in macOS 27.
static const Entry entries[] = {
    {0x2002, @"AirPods", @"classic"},
    {0x200F, @"AirPods 2", @"classic"},
    {0x2013, @"AirPods 3", @"open"},
    {0x2019, @"AirPods 4", @"open"},
    {0x201E, @"AirPods 4", @"open"},
    {0x201B, @"AirPods 4 ANC", @"open"},
    {0x2020, @"AirPods 4 ANC", @"open"},
    {0x2030, @"AirPods 5", @"open"},
    {0x2032, @"AirPods 5", @"open"},
    {0x2036, @"AirPods 5", @"open"},
    {0x2037, @"AirPods 5", @"open"},
    {0x200E, @"AirPods Pro", @"pro"},
    {0x2014, @"AirPods Pro 2", @"pro"},
    {0x2024, @"AirPods Pro 2", @"pro"},
    {0x2028, @"AirPods Pro 2", @"pro"},
    {0x2027, @"AirPods Pro 3", @"pro"},
    {0x200A, @"AirPods Max", @"max", YES},
    {0x201F, @"AirPods Max", @"max", YES},
    {0x202D, @"AirPods Max 2", @"max", YES},
    {0x2003, @"Powerbeats3", @"power", YES},
    {0x2005, @"BeatsX", @"beats", YES},
    {0x2006, @"Beats Solo3", @"solo", YES},
    {0x2009, @"Beats Studio3", @"solo", YES},
    {0x200B, @"Powerbeats Pro", @"power", YES},
    {0x200C, @"Beats Solo Pro", @"solo", YES},
    {0x200D, @"Powerbeats4", @"power", YES},
    {0x2010, @"Beats Flex", @"beats", YES},
    {0x2011, @"Beats Studio Buds", @"beats", YES},
    {0x2012, @"Beats Fit Pro", @"beats", YES},
    {0x2016, @"Beats Studio Buds +", @"beats", YES},
    {0x2017, @"Beats Studio Pro", @"solo", YES},
    {0x201D, @"Powerbeats Pro 2", @"power", YES},
    {0x2025, @"Beats Solo 4", @"solo", YES},
    {0x2026, @"Beats Solo Buds", @"beats", YES},
    {0x202F, @"Powerbeats Fit", @"power", YES},
    {0x2038, @"Beats 360", @"solo", YES},
};

@implementation APModel

- (id)initWithName:(NSString *)name pictures:(NSString *)pictures isHeadphones:(BOOL)isHeadphones {
    if ((self = [super init])) {
        _name = name;
        _pictures = pictures;
        _isHeadphones = isHeadphones;
    }
    return self;
}

+ (APModel *)modelWithProduct:(int)product {
    for (size_t i = 0; i < sizeof entries / sizeof *entries; i++) {
        if (entries[i].product != product) continue;
        return [[self alloc] initWithName:entries[i].name
                                 pictures:entries[i].pictures
                             isHeadphones:entries[i].isHeadphones];
    }
    // A product that is newer than this list
    BOOL isApple = (product & 0xff00) == 0x2000;
    return isApple ? [[self alloc] initWithName:@"AirPods" pictures:@"open" isHeadphones:NO] : nil;
}

+ (int)productOfAddress:(NSString *)address {
    // Simulated AirPods (tests/common/airpods) have their product number in the address.
    unsigned high, low;
    if (sscanf(address.UTF8String ?: "", "00:00:00:00:%x:%x", &high, &low) == 2) {
        return high << 8 | low;
    }
    NSDictionary *devices = [NSDictionary dictionaryWithContentsOfFile:PairedDevices];
    for (NSString *key in devices) {
        if ([key caseInsensitiveCompare:address ?: @""]) continue;
        NSDictionary *device = devices[key];
        BOOL isApple = [device[@"DeviceIdVendor"] intValue] == VendorApple;
        return isApple ? [device[@"DeviceIdProduct"] intValue] : 0;
    }
    return 0;
}

+ (NSString *)lastUsedAddress:(NSString **)name {
    NSDictionary *devices = [NSDictionary dictionaryWithContentsOfFile:PairedDevices];
    NSString *lastAddress = nil;
    double lastTime = -1;
    for (NSString *address in devices) {
        NSDictionary *device = devices[address];
        double time = [device[@"LastSeenTime"] doubleValue];
        if ([device[@"DeviceIdVendor"] intValue] != VendorApple || time <= lastTime) continue;
        if (![self modelWithProduct:[device[@"DeviceIdProduct"] intValue]]) continue;
        lastAddress = address;
        lastTime = time;
        if (name) *name = device[@"Name"] ?: device[@"DefaultName"];
    }
    return lastAddress;
}

@end
