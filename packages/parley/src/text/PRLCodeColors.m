#import "PRLCodeColors.h"

static NSSet *Words(NSString *text) {
    return [NSSet setWithArray:[text componentsSeparatedByString:@" "]];
}

// The important words of the usual languages together. The list does not need to be complete.
static NSSet *Keywords(void) {
    static NSSet *words;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        words = Words(
            @"if else elif for while do switch case default break continue return function def "
            @"class struct enum union interface protocol extension import from include export "
            @"const let var val fun func fn static final public private protected internal new "
            @"delete try except catch finally throw throws raise with as in is not and or "
            @"lambda yield async await pass global nonlocal self this super true false True False "
            @"nil null None void int float double char bool boolean string String long short "
            @"unsigned signed auto typedef sizeof extends implements package use pub impl trait "
            @"mut match where then fi done esac echo local end begin module require select "
            @"insert update create table values into group order by limit join SELECT FROM WHERE "
            @"INSERT INTO UPDATE DELETE CREATE TABLE VALUES GROUP ORDER BY LIMIT JOIN AND OR NOT");
    });
    return words;
}

// The mark that starts a comment, or nil if the text is not a program.
static NSString *CommentMark(NSString *language) {
    static NSSet *hash, *dashes, *none;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        hash = Words(
            @"python py sh bash zsh shell console ruby rb yaml yml toml ini make makefile perl r "
            @"dockerfile elixir nginx");
        dashes = Words(@"sql lua haskell hs applescript");
        none = Words(@"text txt plain plaintext markdown md html xml csv diff json log");
    });
    language = language.lowercaseString;
    if (!language.length || [none containsObject:language]) return nil;
    return [hash containsObject:language] ? @"#" : [dashes containsObject:language] ? @"--" : @"//";
}

static NSUInteger EndOfWord(NSString *code, NSUInteger start) {
    while (start < code.length) {
        unichar c = [code characterAtIndex:start];
        if (!isalnum(c) && c != '_') break;
        start++;
    }
    return start;
}

// The end of a text in quotation marks. A text in ' or " does not go over the end of the line.
static NSUInteger EndOfQuotes(NSString *code, NSUInteger start) {
    unichar mark = [code characterAtIndex:start];
    for (NSUInteger i = start + 1; i < code.length; i++) {
        unichar c = [code characterAtIndex:i];
        if (c == '\\') i++;
        if (c == mark) return i + 1;
        if (c == '\n' && mark != '`') return i;
    }
    return code.length;
}

static NSUInteger EndOfText(NSString *code, NSUInteger start, NSString *end) {
    NSRange rest = NSMakeRange(start, code.length - start);
    NSRange found = [code rangeOfString:end options:NSLiteralSearch range:rest];
    return found.location == NSNotFound ? code.length : NSMaxRange(found);
}

static BOOL HasPrefixAt(NSString *code, NSUInteger position, NSString *prefix) {
    return [code compare:prefix
                 options:NSLiteralSearch
                   range:NSMakeRange(position, MIN(prefix.length, code.length - position))] ==
           NSOrderedSame;
}

NSArray *PRLRunsOfCode(NSString *code, NSString *language) {
    NSMutableArray *runs = [NSMutableArray array];
    __block NSUInteger plain = 0; // the code from here on has no colour yet
    void (^add)(NSUInteger, NSUInteger, PRLStyle) =
        ^(NSUInteger start, NSUInteger end, PRLStyle style) {
            if (start > plain) {
                PRLRun *before = [PRLRun new];
                before.text = [code substringWithRange:NSMakeRange(plain, start - plain)];
                [runs addObject:before];
            }
            plain = end;
            if (end <= start) return;
            PRLRun *run = [PRLRun new];
            run.text = [code substringWithRange:NSMakeRange(start, end - start)];
            run.style = style;
            [runs addObject:run];
        };
    NSString *commentMark = CommentMark(language);
    NSUInteger i = 0;
    while (commentMark && i < code.length) {
        unichar c = [code characterAtIndex:i];
        NSUInteger end = i + 1;
        if (HasPrefixAt(code, i, commentMark)) {
            end = EndOfText(code, i, @"\n");
            add(i, end, PRLStyleComment);
        } else if ([commentMark isEqual:@"//"] && HasPrefixAt(code, i, @"/*")) {
            end = EndOfText(code, i, @"*/");
            add(i, end, PRLStyleComment);
        } else if (c == '"' || c == '\'' || c == '`') {
            end = EndOfQuotes(code, i);
            add(i, end, PRLStyleLiteral);
        } else if (isalnum(c) || c == '_') {
            end = EndOfWord(code, i);
            NSString *word = [code substringWithRange:NSMakeRange(i, end - i)];
            if (isdigit(c))
                add(i, end, PRLStyleLiteral);
            else if ([Keywords() containsObject:word])
                add(i, end, PRLStyleKeyword);
        }
        i = end;
    }
    add(code.length, code.length, 0);
    return runs;
}
