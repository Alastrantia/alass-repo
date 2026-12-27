#import "PRLMarkdown.h"
#import "PRLCore.h"

@implementation PRLBlock

- (BOOL)isEqual:(PRLBlock *)other {
    BOOL (^same)(id, id) = ^BOOL(id a, id b) { return a == b || [a isEqual:b]; };
    return [other isKindOfClass:[PRLBlock class]] && _kind == other.kind && _level == other.level &&
           _isQuote == other.isQuote && _isOpen == other.isOpen && same(_text, other.text) &&
           same(_marker, other.marker) && same(_language, other.language) &&
           same(_rows, other.rows);
}

- (NSUInteger)hash {
    return _text.hash + _kind;
}

@end

@implementation PRLRun
@end

// ---- one line ----

static NSUInteger LeadingSpaces(NSString *line) {
    NSUInteger count = 0;
    while (count < line.length && [line characterAtIndex:count] == ' ')
        count++;
    return count;
}

// "```python" gives "```". nil if the line does not start or end a block of code.
static NSString *FenceOfLine(NSString *line) {
    NSString *text = PRLTrimmed(line);
    for (NSString *mark in @[ @"```", @"~~~" ]) {
        if (![text hasPrefix:mark]) continue;
        NSUInteger length = 3;
        while (length < text.length && [text characterAtIndex:length] == [mark characterAtIndex:0])
            length++;
        // `code` in one line with three marks is not a block.
        if ([[text substringFromIndex:length] rangeOfString:mark].location != NSNotFound)
            return nil;
        return [text substringToIndex:length];
    }
    return nil;
}

static int HeadingLevel(NSString *line) {
    int level = 0;
    while (level < line.length && [line characterAtIndex:level] == '#')
        level++;
    BOOL hasSpace = level < line.length && [line characterAtIndex:level] == ' ';
    return level <= 6 && hasSpace ? level : 0;
}

static BOOL IsRule(NSString *line) {
    NSString *marks = [line stringByReplacingOccurrencesOfString:@" " withString:@""];
    if (marks.length < 3) return NO;
    unichar mark = [marks characterAtIndex:0];
    if (mark != '-' && mark != '*' && mark != '_') return NO;
    for (NSUInteger i = 1; i < marks.length; i++)
        if ([marks characterAtIndex:i] != mark) return NO;
    return YES;
}

// The position of the text after "- " or "12. ", or 0 if the line is not an item of a list.
static NSUInteger StartOfItemText(NSString *line, NSString **marker) {
    NSUInteger start = LeadingSpaces(line), position = start, length = line.length;
    if (position >= length) return 0;
    unichar first = [line characterAtIndex:position];
    if (first == '-' || first == '*' || first == '+') {
        position++;
        *marker = @"•";
    } else {
        while (position < length && isdigit([line characterAtIndex:position]))
            position++;
        if (position == start || position - start > 4 || position >= length) return 0;
        unichar end = [line characterAtIndex:position];
        if (end != '.' && end != ')') return 0;
        *marker = [[line substringWithRange:NSMakeRange(start, position - start)]
            stringByAppendingString:@"."];
        position++;
    }
    if (position < length && [line characterAtIndex:position] != ' ') return 0;
    return MIN(position + 1, length);
}

// "| a | b |" gives a and b. The mark \| is part of a cell.
static NSArray *CellsOfLine(NSString *line) {
    NSString *text = PRLTrimmed(line);
    if ([text hasPrefix:@"|"]) text = [text substringFromIndex:1];
    if ([text hasSuffix:@"|"] && ![text hasSuffix:@"\\|"])
        text = [text substringToIndex:text.length - 1];
    NSString *const Bar = @"\uE002";
    text = [text stringByReplacingOccurrencesOfString:@"\\|" withString:Bar];
    NSMutableArray *cells = [NSMutableArray array];
    for (NSString *cell in [text componentsSeparatedByString:@"|"])
        [cells addObject:[PRLTrimmed(cell) stringByReplacingOccurrencesOfString:Bar
                                                                     withString:@"|"]];
    return cells;
}

// The second line of a table, such as "|---|:--:|".
static BOOL IsTableLine(NSString *line) {
    if ([line rangeOfString:@"-"].location == NSNotFound) return NO;
    if ([line rangeOfString:@"|"].location == NSNotFound) return NO;
    NSCharacterSet *others =
        [[NSCharacterSet characterSetWithCharactersInString:@"|-: \t"] invertedSet];
    return [line rangeOfCharacterFromSet:others].location == NSNotFound;
}

// ---- blocks ----

@interface PRLBlockReader : NSObject {
    NSArray *_lines;
    NSUInteger _next; // the index of the next line
    NSMutableArray *_blocks;
    NSMutableArray *_text;    // the lines of the current paragraph or item
    PRLBlock *_textBlock;     // the block that gets _text
    NSMutableArray *_indents; // the start of the text in each open list, the outer list first
}
- (NSArray *)blocksOfText:(NSString *)markdown;
@end

@implementation PRLBlockReader

- (PRLBlock *)addBlock:(PRLBlockKind)kind {
    [self endText];
    PRLBlock *block = [PRLBlock new];
    block.kind = kind;
    block.level = (int)_indents.count;
    [_blocks addObject:block];
    return block;
}

- (void)endText {
    _textBlock.text = PRLTrimmed([_text componentsJoinedByString:@"\n"]);
    _textBlock = nil;
    [_text removeAllObjects];
}

- (NSArray *)blocksOfText:(NSString *)markdown {
    markdown = [markdown stringByReplacingOccurrencesOfString:@"\r\n" withString:@"\n"];
    markdown = [markdown stringByReplacingOccurrencesOfString:@"\t" withString:@"    "];
    _lines = [markdown componentsSeparatedByString:@"\n"];
    _blocks = [NSMutableArray array];
    _text = [NSMutableArray array];
    _indents = [NSMutableArray array];
    while (_next < _lines.count)
        [self readLine:_lines[_next++]];
    [self endText];
    return _blocks;
}

- (void)readLine:(NSString *)line {
    NSString *text = PRLTrimmed(line), *marker = nil;
    if (!text.length) {
        [self endText];
        return;
    }
    NSUInteger itemStart = IsRule(text) ? 0 : StartOfItemText(line, &marker);
    BOOL isAfterEmptyLine = !_textBlock;
    if (!itemStart && isAfterEmptyLine) [self closeListsAt:LeadingSpaces(line)];

    NSString *fence = FenceOfLine(line);
    int level = HeadingLevel(text);
    if (fence) {
        [self readCodeWithFence:fence line:line];
    } else if (level) {
        [_indents removeAllObjects];
        PRLBlock *heading = [self addBlock:PRLBlockHeading];
        heading.level = level;
        NSCharacterSet *marks = [NSCharacterSet characterSetWithCharactersInString:@"# "];
        heading.text = [text stringByTrimmingCharactersInSet:marks];
    } else if (IsRule(text)) {
        [self addBlock:PRLBlockRule];
    } else if ([text hasPrefix:@">"]) {
        [self readQuote:text];
    } else if (itemStart) {
        [self closeListsAt:LeadingSpaces(line)];
        [_indents addObject:@(itemStart)];
        _textBlock = [self addBlock:PRLBlockItem];
        _textBlock.marker = marker;
        [_text addObject:[line substringFromIndex:itemStart]];
    } else if ([text hasPrefix:@"|"] && _next < _lines.count && IsTableLine(_lines[_next])) {
        [self readTable:line];
    } else {
        if (!_textBlock) _textBlock = [self addBlock:PRLBlockText];
        [_text addObject:text];
    }
}

// A line that starts at column `spaces` ends all lists with a text further to the right.
- (void)closeListsAt:(NSUInteger)spaces {
    // Some lists have only two spaces for each level, also after "1. ". So one space less is OK.
    while (_indents.count && [_indents.lastObject unsignedIntegerValue] > spaces + 1)
        [_indents removeLastObject];
}

- (void)readCodeWithFence:(NSString *)fence line:(NSString *)line {
    PRLBlock *code = [self addBlock:PRLBlockCode];
    code.language = PRLTrimmed([PRLTrimmed(line) substringFromIndex:fence.length]);
    NSUInteger indent = LeadingSpaces(line);
    NSMutableArray *lines = [NSMutableArray array];
    while (_next < _lines.count) {
        NSString *codeLine = _lines[_next++];
        if ([PRLTrimmed(codeLine) hasPrefix:fence] && FenceOfLine(codeLine)) break;
        [lines addObject:[codeLine substringFromIndex:MIN(indent, LeadingSpaces(codeLine))]];
    }
    code.text = [lines componentsJoinedByString:@"\n"];
}

- (void)readQuote:(NSString *)text {
    NSMutableArray *lines = [NSMutableArray array];
    for (;;) {
        text = [text substringFromIndex:1];
        [lines addObject:[text hasPrefix:@" "] ? [text substringFromIndex:1] : text];
        if (_next >= _lines.count || ![PRLTrimmed(_lines[_next]) hasPrefix:@">"]) break;
        text = PRLTrimmed(_lines[_next++]);
    }
    [self endText];
    for (PRLBlock *block in
         [[PRLBlockReader new] blocksOfText:[lines componentsJoinedByString:@"\n"]]) {
        block.isQuote = YES;
        [_blocks addObject:block];
    }
}

- (void)readTable:(NSString *)head {
    PRLBlock *table = [self addBlock:PRLBlockTable];
    NSMutableArray *rows = [NSMutableArray arrayWithObject:CellsOfLine(head)];
    _next++; // the line with the dashes
    NSUInteger columns = [rows[0] count];
    while (_next < _lines.count && [_lines[_next] rangeOfString:@"|"].location != NSNotFound) {
        NSMutableArray *cells = [CellsOfLine(_lines[_next++]) mutableCopy];
        while (cells.count < columns)
            [cells addObject:@""];
        [rows addObject:[cells subarrayWithRange:NSMakeRange(0, columns)]];
    }
    table.rows = rows;
    table.text = @"";
}

@end

// The last line can be the start of a mark, such as "##" or the head of a table. Its meaning is
// clear only when more text arrives, so do not show it until then.
static NSString *WithoutUnclearEnd(NSString *markdown) {
    markdown = PRLTrimmed(markdown);
    NSRange lineBreak = [markdown rangeOfString:@"\n" options:NSBackwardsSearch];
    NSUInteger start = lineBreak.length ? NSMaxRange(lineBreak) : 0;
    NSString *line = PRLTrimmed([markdown substringFromIndex:start]);
    NSCharacterSet *marks = [NSCharacterSet characterSetWithCharactersInString:@"#`*_-+>|: "];
    BOOL isOnlyMarks = ![line stringByTrimmingCharactersInSet:marks].length;
    NSString *before = [markdown substringToIndex:start];
    if ([line hasPrefix:@"|"] && ![before hasSuffix:@"|\n"]) return before;
    if (!isOnlyMarks) return markdown;
    // Remove the head of a table too, until its second line is complete.
    return [line hasPrefix:@"|"] ? WithoutUnclearEnd(before) : before;
}

NSArray *PRLBlocksOfMarkdown(NSString *markdown, BOOL isOpen) {
    if (isOpen) markdown = WithoutUnclearEnd(markdown);
    NSArray *blocks = [[PRLBlockReader new] blocksOfText:markdown];
    [blocks.lastObject setIsOpen:isOpen];
    return blocks;
}

// ---- the text in a block ----

typedef struct {
    const unichar *text;
    NSUInteger length;
    BOOL isOpen;
    __unsafe_unretained NSMutableArray *runs; // the caller keeps it
} Reader;

static BOOL IsSpace(unichar c) {
    return c == ' ' || c == '\n' || c == 0xA0;
}

static BOOL IsWordCharacter(unichar c) {
    return isalnum(c) || (c >= 0xC0 && c < 0x2000);
}

static NSUInteger CountOf(unichar mark, const Reader *reader, NSUInteger start, NSUInteger end) {
    NSUInteger count = 0;
    while (start + count < end && reader->text[start + count] == mark)
        count++;
    return count;
}

static NSString *Text(const Reader *reader, NSUInteger start, NSUInteger end) {
    return [NSString stringWithCharacters:reader->text + start length:end - start];
}

static void AddRun(const Reader *reader, NSString *text, PRLStyle style, NSString *link) {
    if (!text.length) return;
    PRLRun *last = reader->runs.lastObject;
    BOOL isSame = last && last.style == style && !(style & PRLStyleSource) &&
                  (last.link == link || [last.link isEqual:link]);
    if (isSame) {
        last.text = [last.text stringByAppendingString:text];
        return;
    }
    PRLRun *run = [PRLRun new];
    run.text = text;
    run.style = style;
    run.link = link;
    [reader->runs addObject:run];
}

// The end of `code`: the position of the next group with the same number of marks.
static NSUInteger EndOfCode(const Reader *reader, NSUInteger start, NSUInteger end,
                            NSUInteger marks) {
    for (NSUInteger i = start; i < end; i++) {
        NSUInteger count = CountOf('`', reader, i, end);
        if (count == marks) return i;
        if (count) i += count - 1;
    }
    return NSNotFound;
}

// The end of *text*, **text** or ~~text~~. Groups of other lengths belong to a style in this text.
static NSUInteger EndOfStyle(const Reader *reader, NSUInteger start, NSUInteger end, unichar mark,
                             NSUInteger marks) {
    NSUInteger inner = 0; // the marks of the style in this text, if one is open
    for (NSUInteger i = start; i < end; i++) {
        unichar c = reader->text[i];
        if (c == '\\') {
            i++;
        } else if (c == '`') {
            NSUInteger count = CountOf('`', reader, i, end);
            NSUInteger codeEnd = EndOfCode(reader, i + count, end, count);
            i = codeEnd == NSNotFound ? i + count - 1 : codeEnd + count - 1;
        } else if (c == mark) {
            NSUInteger count = CountOf(mark, reader, i, end);
            unichar before = reader->text[i - 1],
                    after = i + count < end ? reader->text[i + count] : ' ';
            BOOL canEnd = !IsSpace(before) && !(mark == '_' && IsWordCharacter(after));
            if (canEnd && count == marks + inner && i > start) return i + inner;
            if (count != marks) inner = canEnd && inner == count ? 0 : count;
            i += count - 1;
        }
    }
    return NSNotFound;
}

static PRLStyle StyleOfMarks(unichar mark, NSUInteger count) {
    if (mark == '~') return count == 2 ? PRLStyleStrike : 0;
    if (count > 3) return 0;
    return (count & 1 ? PRLStyleItalic : 0) | (count & 2 ? PRLStyleBold : 0);
}

// The end of a URL in the text. A period at the end belongs to the sentence.
static NSUInteger EndOfURL(const Reader *reader, NSUInteger start, NSUInteger end) {
    NSUInteger i = start;
    int brackets = 0;
    for (; i < end; i++) {
        unichar c = reader->text[i];
        if (IsSpace(c) || c == '<' || c == '>' || c == '"' || c == '*' || c == '`' || c >= 0xE000)
            break;
        if (c == '(') brackets++;
        if (c == ')' && --brackets < 0) break;
    }
    while (i > start && strchr(".,;:!?'", reader->text[i - 1] < 128 ? reader->text[i - 1] : ' '))
        i--;
    return i;
}

static BOOL HasPrefix(const Reader *reader, NSUInteger start, NSUInteger end, const char *prefix) {
    for (; *prefix; prefix++, start++)
        if (start >= end || reader->text[start] != *prefix) return NO;
    return YES;
}

static BOOL StartsWithURL(const Reader *reader, NSUInteger start, NSUInteger end) {
    return HasPrefix(reader, start, end, "https://") || HasPrefix(reader, start, end, "http://");
}

static void ReadRuns(const Reader *reader, NSUInteger start, NSUInteger end, PRLStyle style,
                     NSString *link);

// [text](url). Returns the position after it, or `start` if this is not a link.
static NSUInteger ReadLink(const Reader *reader, NSUInteger start, NSUInteger end, PRLStyle style) {
    NSUInteger close = start + 1;
    int depth = 1;
    for (; close < end; close++) {
        unichar c = reader->text[close];
        if (c == '\\') close++;
        if (c == '[') depth++;
        if (c == ']' && !--depth) break;
    }
    if (close >= end) return start;
    if (close + 1 >= end || reader->text[close + 1] != '(') return start;
    NSUInteger urlStart = close + 2, urlEnd = urlStart;
    for (int brackets = 0; urlEnd < end; urlEnd++) {
        unichar c = reader->text[urlEnd];
        if (c == '(') brackets++;
        if (c == ')' && --brackets < 0) break;
    }
    if (urlEnd >= end) return start;
    // [text](url "title")
    NSString *url = [Text(reader, urlStart, urlEnd) componentsSeparatedByString:@" "][0];
    ReadRuns(reader, start + 1, close, style, url.length ? url : nil);
    return urlEnd + 1;
}

// "&amp;" and similar. Returns the position after it, or `start`.
static NSUInteger ReadEntity(const Reader *reader, NSUInteger start, NSUInteger end,
                             NSString **character) {
    static const struct {
        const char *name;
        unichar value;
    } entities[] = {{"&amp;", '&'},  {"&lt;", '<'},   {"&gt;", '>'},
                    {"&quot;", '"'}, {"&#39;", '\''}, {"&nbsp;", 0xA0},
                    {"<br>", '\n'},  {"<br/>", '\n'}, {"<br />", '\n'}};
    for (int i = 0; i < sizeof entities / sizeof *entities; i++) {
        if (!HasPrefix(reader, start, end, entities[i].name)) continue;
        *character = [NSString stringWithCharacters:&entities[i].value length:1];
        return start + strlen(entities[i].name);
    }
    return start;
}

static void ReadRuns(const Reader *reader, NSUInteger start, NSUInteger end, PRLStyle style,
                     NSString *link) {
    NSUInteger plain = start; // the text from here to `i` has no marks
    NSUInteger i = start;
    while (i < end) {
        unichar c = reader->text[i], before = i ? reader->text[i - 1] : ' ';
        NSUInteger next = i; // the position after the mark that starts at `i`
#define EndPlainText() AddRun(reader, Text(reader, plain, i), style, link)
        if (c == '\\' && i + 1 < end && reader->text[i + 1] < 128 && ispunct(reader->text[i + 1])) {
            EndPlainText();
            AddRun(reader, Text(reader, i + 1, i + 2), style, link);
            next = i + 2;
        } else if (c == '`') {
            NSUInteger marks = CountOf('`', reader, i, end);
            NSUInteger close = EndOfCode(reader, i + marks, end, marks);
            BOOL isIncomplete = close == NSNotFound && reader->isOpen && marks == 1;
            if (isIncomplete) close = end;
            if (close != NSNotFound) {
                EndPlainText();
                AddRun(reader, Text(reader, i + marks, close), style | PRLStyleCode, link);
                next = isIncomplete ? end : close + marks;
            } else {
                i += marks;
                continue;
            }
        } else if (c == '*' || c == '_' || c == '~') {
            NSUInteger marks = CountOf(c, reader, i, end);
            PRLStyle added = StyleOfMarks(c, marks);
            BOOL canStart = added && i + marks < end && !IsSpace(reader->text[i + marks]) &&
                            !(c == '_' && IsWordCharacter(before));
            NSUInteger close = canStart ? EndOfStyle(reader, i + marks, end, c, marks) : NSNotFound;
            // While the text arrives: show bold text immediately, and do not show a mark at the
            // end.
            BOOL isIncomplete = close == NSNotFound && reader->isOpen && marks > 1 &&
                                (canStart || i + marks == end);
            if (isIncomplete) close = end;
            if (close == NSNotFound) {
                i += marks;
                continue;
            }
            EndPlainText();
            ReadRuns(reader, MIN(i + marks, close), close, style | added, link);
            next = isIncomplete ? end : close + marks;
        } else if (c == '[' && !link) {
            NSMutableArray *linkRuns = [NSMutableArray array]; // use them only if this is a link
            Reader linkReader = *reader;
            linkReader.runs = linkRuns;
            NSUInteger textEnd = ReadLink(&linkReader, i, end, style);
            if (textEnd != i) {
                EndPlainText();
                [reader->runs addObjectsFromArray:linkRuns];
                next = textEnd;
            }
        } else if (c == 'h' && !link && !IsWordCharacter(before) && StartsWithURL(reader, i, end)) {
            NSUInteger urlEnd = EndOfURL(reader, i, end);
            NSString *url = Text(reader, i, urlEnd);
            EndPlainText();
            AddRun(reader, url, style, url);
            next = urlEnd;
        } else if (c == 0xE000) { // a source, see -[PRLAnswer text]
            NSUInteger close = i;
            while (close < end && reader->text[close] != 0xE001)
                close++;
            EndPlainText();
            AddRun(reader, Text(reader, i + 1, close), PRLStyleSource, nil);
            next = MIN(close + 1, end);
        } else if (c == '&' || c == '<') {
            NSString *character = nil;
            NSUInteger entityEnd = ReadEntity(reader, i, end, &character);
            if (entityEnd != i) {
                EndPlainText();
                AddRun(reader, character, style, link);
                next = entityEnd;
            }
        }
#undef EndPlainText
        if (next == i) {
            i++;
        } else {
            i = plain = next;
        }
    }
    AddRun(reader, Text(reader, plain, end), style, link);
}

NSArray *PRLRunsOfText(NSString *text, BOOL isOpen) {
    NSUInteger length = text.length;
    unichar *characters = malloc((length + 1) * sizeof *characters);
    [text getCharacters:characters range:NSMakeRange(0, length)];
    NSMutableArray *runs = [NSMutableArray array];
    Reader reader = {characters, length, isOpen, runs};
    ReadRuns(&reader, 0, length, 0, nil);
    free(characters);
    return runs;
}

// ---- plain text ----

static NSString *PlainRuns(NSString *text) {
    NSMutableString *result = [NSMutableString string];
    for (PRLRun *run in PRLRunsOfText(text, NO))
        if (!(run.style & PRLStyleSource)) [result appendString:run.text];
    return result;
}

NSString *PRLPlainText(NSString *markdown) {
    NSMutableArray *parts = [NSMutableArray array];
    PRLBlock *previous = nil;
    for (PRLBlock *block in PRLBlocksOfMarkdown(markdown, NO)) {
        NSString *part = block.kind == PRLBlockCode ? block.text : PlainRuns(block.text);
        if (block.kind == PRLBlockRule) part = @"---";
        if (block.kind == PRLBlockItem) {
            NSString *indent = [@"" stringByPaddingToLength:2 * (MAX(block.level, 1) - 1)
                                                 withString:@" "
                                            startingAtIndex:0];
            part = [NSString stringWithFormat:@"%@%@ %@", indent, block.marker, part];
        }
        if (block.kind == PRLBlockTable) {
            NSMutableArray *rows = [NSMutableArray array];
            for (NSArray *row in block.rows) {
                NSMutableArray *cells = [NSMutableArray array];
                for (NSString *cell in row)
                    [cells addObject:PlainRuns(cell)];
                [rows addObject:[cells componentsJoinedByString:@"\t"]];
            }
            part = [rows componentsJoinedByString:@"\n"];
        }
        BOOL isSameList = previous.kind == PRLBlockItem && block.kind == PRLBlockItem;
        if (previous) [parts addObject:isSameList ? @"\n" : @"\n\n"];
        [parts addObject:part];
        previous = block;
    }
    return [parts componentsJoinedByString:@""];
}
