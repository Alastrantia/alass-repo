// The requests to YouTube, the address of the audio, and YouTube links. There is no API key: the
// code uses the JSON endpoints of YouTube Music and of the YouTube player. The client names and
// versions come from yt-dlp, extractor/youtube/_base.py (public domain).
#import "TAYouTubeInternal.h"
#import "TAConnection.h"

@implementation TAStreamInfo
@end

// The visitor id that YouTube gives in each answer. Without it, the player endpoint asks to
// "confirm you're not a bot".
static NSString *gVisitorId;
static NSDictionary *gClientTable;

// The primary class has no Request or Browse methods: categories hold them.
@implementation TAYouTube

// The client table is in clients.plist, so that one file can fix a change at YouTube. A copy in
// Documents (iTunes file sharing or SSH) has priority over the copy in the app.
+ (NSDictionary *)clientTable {
    @synchronized(self) {
        if (!gClientTable)
            gClientTable = [NSDictionary dictionaryWithContentsOfFile:TADocs(@"clients.plist")];
        if (![gClientTable[@"players"] isKindOfClass:[NSArray class]])
            gClientTable = [NSDictionary
                dictionaryWithContentsOfFile:[[NSBundle mainBundle] pathForResource:@"clients"
                                                                             ofType:@"plist"]
                                                 ?: @(getenv("ALASS_CLIENTS") ?: "")];
        return gClientTable;
    }
}

#pragma mark request

// A POST request in the form that the YouTube clients use.
+ (NSURLRequest *)requestTo:(NSString *)url
                     client:(NSDictionary *)client
                     number:(NSString *)clientNumber
                      agent:(NSString *)userAgent
                       body:(NSDictionary *)body {
    NSMutableDictionary *context = [client mutableCopy];
    NSMutableDictionary *fullBody = [body mutableCopy];
    context[@"hl"] = @"en"; // as the app itself does; "gl" sets the country of charts and results
    NSString *country = [[NSLocale currentLocale] objectForKey:NSLocaleCountryCode];
    if (country.length == 2) context[@"gl"] = country;
    NSString *visitorId;
    @synchronized(self) {
        visitorId = gVisitorId;
    }
    if (visitorId) context[@"visitorData"] = visitorId;
    fullBody[@"context"] = @{@"client" : context};
    NSMutableURLRequest *request =
        [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]
                                cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                            timeoutInterval:25];
    request.HTTPMethod = @"POST";
    request.HTTPShouldHandleCookies = NO;
    request.HTTPBody = [NSJSONSerialization dataWithJSONObject:fullBody options:0 error:NULL];
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [request setValue:userAgent forHTTPHeaderField:@"User-Agent"];
    if (clientNumber) [request setValue:clientNumber forHTTPHeaderField:@"X-YouTube-Client-Name"];
    [request setValue:client[@"clientVersion"] forHTTPHeaderField:@"X-YouTube-Client-Version"];
    if (visitorId) [request setValue:visitorId forHTTPHeaderField:@"X-Goog-Visitor-Id"];
    if ([url hasPrefix:@"https://music."])
        [request setValue:@"https://music.youtube.com" forHTTPHeaderField:@"Origin"];
    return request;
}
// Sends the request and returns the JSON dictionary, or nil with an error.
+ (id)post:(NSString *)url
    client:(NSDictionary *)client
    number:(NSString *)clientNumber
     agent:(NSString *)userAgent
      body:(NSDictionary *)body
     error:(NSError **)error {
    NSURLRequest *request = [self requestTo:url
                                     client:client
                                     number:clientNumber
                                      agent:userAgent
                                       body:body];
    NSHTTPURLResponse *response;
    NSError *networkError;
    NSData *data = [TAHTTP sync:request response:&response error:&networkError];
    if (!data) {
        if (error) *error = networkError;
        return nil;
    }
    id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
    if (![json isKindOfClass:[NSDictionary class]] || response.statusCode != 200) {
        TALog(@"%@ -> HTTP %d", url, (int)response.statusCode);
        if (error)
            *error = TAError([NSString stringWithFormat:Tr(@"YouTube answered with an error (%d)."),
                                                        (int)response.statusCode]);
        return nil;
    }
    NSString *visitorId = TAJSONString(json, @"responseContext.visitorData");
    if (visitorId) {
        @synchronized(self) {
            if (!gVisitorId) gVisitorId = [visitorId copy];
        }
    }
    return json;
}
+ (id)music:(NSString *)path body:(NSDictionary *)body error:(NSError **)error {
    NSDictionary *musicClient = [self clientTable][@"music"];
    return [self
          post:[NSString
                   stringWithFormat:@"https://music.youtube.com/youtubei/v1/%@?prettyPrint=false",
                                    path]
        client:musicClient[@"client"]
        number:musicClient[@"number"]
         agent:musicClient[@"agent"]
          body:body
         error:error];
}

#pragma mark audio

// Gets a visitor id if there is none. `renew` replaces the old one. NO if there is no connection.
+ (BOOL)fetchVisitorId:(BOOL)renew error:(NSError **)error {
    BOOL have;
    @synchronized(self) {
        have = gVisitorId != nil;
    }
    if (have && !renew) return YES;
    @synchronized(self) {
        gVisitorId = nil;
    }
    NSError *failure = nil;
    [self music:@"music/get_search_suggestions" body:@{@"input" : @"a"} error:&failure];
    @synchronized(self) {
        have = gVisitorId != nil;
    }
    if (have) return YES;
    if (![failure.domain isEqualToString:NSURLErrorDomain])
        [self music:@"browse" body:@{@"browseId" : @"FEmusic_charts"} error:&failure];
    if (![failure.domain isEqualToString:NSURLErrorDomain]) return YES;
    if (error) *error = failure;
    return NO;
}
// YouTube decides for each connection and for each visitor id. So forget both.
+ (void)forgetVisitor {
    [TAConnection closeIdleToYouTube];
    @synchronized(self) {
        gVisitorId = nil;
    }
}
// A number that YouTube sends as a number or as a text. 0 if it is something else.
static double Number(id json, NSString *key) {
    id value = TAJSONValue(json, key);
    BOOL isNumber =
        [value isKindOfClass:[NSNumber class]] || [value isKindOfClass:[NSString class]];
    return isNumber ? [value doubleValue] : 0;
}
// The best AAC audio format in a player answer, or nil.
static NSDictionary *BestAudioFormat(id json) {
    NSDictionary *best = nil;
    for (id format in TAJSONList(json, @"streamingData.adaptiveFormats")) {
        NSString *type = TAJSONString(format, @"mimeType");
        if (![type hasPrefix:@"audio/mp4"] || !TAJSONString(format, @"url") ||
            !Number(format, @"contentLength"))
            continue;
        // Skip the dubbed versions.
        if ([TAJSONValue(format, @"audioTrack.audioIsDefault") isEqual:@NO]) continue;
        // AAC only: AC-3 and E-AC-3 do not play.
        if ([type rangeOfString:@"mp4a.40."].location == NSNotFound) continue;
        // itag 140 is the usual 128 kbit/s AAC; take the nearest one.
        if (!best || fabs(Number(format, @"itag") - 140) < fabs(Number(best, @"itag") - 140))
            best = format;
    }
    return best;
}
+ (TAStreamInfo *)resolve:(NSString *)vid attempt:(int)attempt error:(NSError **)error {
    if (![self fetchVisitorId:attempt == 2 error:error]) return nil;
    NSString *reason = nil; // the first reason that YouTube gives
    BOOL saysBot = NO;
    NSError *networkError = nil;
    NSArray *players = [self clientTable][@"players"];
    for (NSUInteger k = 0; k < players.count; k++) {
        // From the fourth attempt on, start with the second client.
        NSDictionary *player = players[(k + (attempt > 2 ? 1 : 0)) % players.count];
        id json = [self post:@"https://www.youtube.com/youtubei/v1/player?prettyPrint=false"
                      client:player[@"client"]
                      number:player[@"number"]
                       agent:player[@"agent"]
                        body:@{@"videoId" : vid, @"contentCheckOk" : @YES, @"racyCheckOk" : @YES}
                       error:&networkError];
        if (!json) continue;
        NSString *status = TAJSONString(json, @"playabilityStatus.status");
        if (![status isEqualToString:@"OK"]) {
            NSString *text = TAJSONString(json, @"playabilityStatus.reason") ?: status;
            reason = reason ?: text;
            // The requests ask for English texts. An age limit has the same status.
            if ([status isEqualToString:@"LOGIN_REQUIRED"] &&
                [text rangeOfString:@"a bot"].location != NSNotFound) {
                saysBot = YES;
                [self forgetVisitor];
                [self fetchVisitorId:NO error:NULL];
            }
            continue;
        }
        NSDictionary *best = BestAudioFormat(json);
        if (!best) {
            reason = reason ?: Tr(@"YouTube offered no AAC audio for this song.");
            continue;
        }
        TAStreamInfo *info = [TAStreamInfo new];
        info.url = best[@"url"];
        info.length = Number(best, @"contentLength");
        info.loudness = Number(best, @"loudnessDb");
        info.userAgent = player[@"agent"];
        info.client = player[@"client"][@"clientName"];
        return info;
    }
    NSError *result =
        reason ? TAError(reason) : (networkError ?: TAError(Tr(@"YouTube did not answer.")));
    if (saysBot)
        result = [NSError errorWithDomain:result.domain
                                     code:TAYouTubeSaysBot
                                 userInfo:result.userInfo];
    if (error) *error = result;
    return nil;
}

#pragma mark links

// The first capture group of the pattern in the text, or nil.
static NSString *FirstMatch(NSString *text, NSString *pattern) {
    if (!text) return nil;
    NSRegularExpression *expression = [NSRegularExpression regularExpressionWithPattern:pattern
                                                                                options:0
                                                                                  error:NULL];
    NSTextCheckingResult *match = [expression firstMatchInString:text
                                                         options:0
                                                           range:NSMakeRange(0, text.length)];
    return match ? [text substringWithRange:[match rangeAtIndex:1]] : nil;
}
+ (NSString *)videoIdFromText:(NSString *)text {
    return FirstMatch(text,
                      @"(?:youtu\\.be/|youtube\\.com/(?:watch\\?(?:[^#\\s]*&)?v=|shorts/|embed/|"
                      @"live/))([A-Za-z0-9_-]{11})");
}
+ (NSString *)playlistIdFromText:(NSString *)text {
    return FirstMatch(text, @"youtube\\.com/[^\\s]*[?&]list=([A-Za-z0-9_-]{13,})");
}
@end
