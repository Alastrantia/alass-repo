#import "PRLRowGroup.h"
#import "PRLCore.h"

@implementation PRLRowGroup {
    __weak PRLChat *_chat;
    int _sizeStep;       // of the text
    NSArray *_blocks;    // of the last update
    NSArray *_blockRows; // for each block: its rows
}

- (id)initWithMessage:(PRLMessage *)message chat:(PRLChat *)chat sizeStep:(int)sizeStep {
    if ((self = [super init])) {
        _message = message;
        _chat = chat;
        _sizeStep = sizeStep;
    }
    return self;
}

- (CGFloat)height {
    CGFloat height = 0;
    for (PRLRow *row in _rows)
        height += row.height;
    return height;
}

- (void)update {
    BOOL isAnswer = [_message isKindOfClass:[PRLAnswer class]];
    _rows = isAnswer ? [self rowsOfAnswer:(PRLAnswer *)_message]
                     : [self rowsOfQuestion:(PRLQuestion *)_message];
}

- (NSArray *)rowsOfQuestion:(PRLQuestion *)question {
    NSMutableArray *paths = [NSMutableArray array];
    for (NSString *name in question.photos)
        [paths addObject:[_chat pathOfSmallPhoto:name]];
    PRLQuestionRow *row = [[PRLQuestionRow alloc] initWithText:question.text
                                                        photos:paths
                                                      sizeStep:_sizeStep];
    row.gap = 16;
    return @[ row ];
}

// ---- the text of an answer ----

static NSArray *RowsOfBlock(PRLBlock *block, int sizeStep) {
    switch (block.kind) {
    case PRLBlockCode:
        return [PRLCodeRow rowsOfBlock:block sizeStep:sizeStep];
    case PRLBlockTable:
        return [PRLTableRow rowsOfBlock:block sizeStep:sizeStep];
    case PRLBlockRule:
        return @[ [PRLRuleRow new] ];
    default:
        return @[ [[PRLTextRow alloc] initWithBlock:block sizeStep:sizeStep] ];
    }
}

static CGFloat GapBetween(PRLBlock *above, PRLBlock *block) {
    if (!above) return 10;
    if (block.kind == PRLBlockHeading) return block.level <= 2 ? 20 : 16;
    if (above.kind == PRLBlockHeading) return 6;
    if (above.kind == PRLBlockItem && block.kind == PRLBlockItem) return 5;
    if (block.kind == PRLBlockRule || above.kind == PRLBlockRule) return 18;
    return 11;
}

- (NSArray *)rowsOfText:(NSString *)text isOpen:(BOOL)isOpen {
    NSArray *blocks = PRLBlocksOfMarkdown(text, isOpen);
    NSMutableArray *blockRows = [NSMutableArray array], *rows = [NSMutableArray array];
    for (NSUInteger i = 0; i < blocks.count; i++) {
        PRLBlock *block = blocks[i], *above = i ? blocks[i - 1] : nil;
        BOOL isSame = i < _blocks.count && [_blocks[i] isEqual:block];
        NSArray *ownRows = isSame ? _blockRows[i] : RowsOfBlock(block, _sizeStep);
        if (!isSame) {
            [ownRows[0] setGap:GapBetween(above, block)];
            if (block.isQuote && !above.isQuote && [ownRows[0] isKindOfClass:[PRLTextRow class]])
                [ownRows[0] setStartsQuote:YES];
        }
        [blockRows addObject:ownRows];
        [rows addObjectsFromArray:ownRows];
    }
    _blocks = blocks;
    _blockRows = blockRows;
    return rows;
}

// ---- what Claude did ----

static NSString *TimeText(NSTimeInterval seconds) {
    int whole = MAX(1, (int)round(seconds));
    if (whole < 60) return [NSString stringWithFormat:Tr(@"%d s"), whole];
    return [NSString stringWithFormat:Tr(@"%d min %d s"), whole / 60, whole % 60];
}

static NSString *SummaryOfSteps(NSArray *steps, NSUInteger *searches) {
    NSTimeInterval seconds = 0;
    *searches = 0;
    for (PRLStep *step in steps) {
        if (step.kind == PRLStepSearch) (*searches)++;
        seconds += step.seconds;
    }
    if (*searches == 1) return Tr(@"Searched the web");
    if (*searches)
        return [NSString stringWithFormat:Tr(@"Searched the web %d times"), (int)*searches];
    return [NSString stringWithFormat:Tr(@"Thought for %@"), TimeText(seconds)];
}

- (NSArray *)rowsOfSteps:(NSArray *)steps {
    NSMutableArray *details = [NSMutableArray array];
    NSTimeInterval seconds = 0;
    for (PRLStep *step in steps) {
        seconds += step.seconds;
        if (step.kind == PRLStepThinking) {
            if (!step.text.length) continue;
            [details addObject:[[PRLNoteRow alloc] initWithText:step.text
                                                           link:nil
                                                         number:0
                                                       sizeStep:_sizeStep]];
        } else {
            NSString *text = [NSString stringWithFormat:@"**“%@”**", step.text];
            [details addObject:[[PRLNoteRow alloc] initWithText:text
                                                           link:nil
                                                         number:0
                                                       sizeStep:_sizeStep]];
            for (NSDictionary *page in step.pages)
                [details addObject:[[PRLNoteRow alloc] initWithText:page[@"title"]
                                                               link:page[@"url"]
                                                             number:0
                                                           sizeStep:_sizeStep]];
        }
    }
    NSUInteger searches;
    NSString *summary = SummaryOfSteps(steps, &searches);
    // A thought without a text and of less than a second is not interesting.
    if (!details.count && !searches && seconds < 1) return @[];
    PRLStepsRow *row = [[PRLStepsRow alloc] initWithText:summary
                                                isSearch:searches > 0
                                                  isOpen:_showsSteps
                                                 canOpen:details.count > 0];
    row.gap = 12;
    if (!_showsSteps) return @[ row ];
    [details setValue:@8 forKey:@"gap"];
    return [@[ row ] arrayByAddingObjectsFromArray:details];
}

- (PRLRow *)statusRowOfAnswer:(PRLAnswer *)answer {
    PRLStep *step = answer.steps.lastObject;
    NSString *text = answer.text.length ? Tr(@"Writing…") : Tr(@"Waiting for Claude…");
    if (step.isRunning && step.kind == PRLStepSearch) {
        text = step.text.length ? [NSString stringWithFormat:Tr(@"Searching for “%@”…"), step.text]
                                : Tr(@"Searching…");
    } else if (step.isRunning) {
        text = step.seconds < 3
                   ? Tr(@"Thinking…")
                   : [NSString stringWithFormat:Tr(@"Thinking… %@"), TimeText(floor(step.seconds))];
    }
    PRLStatusRow *row = [[PRLStatusRow alloc] initWithText:text];
    row.gap = 8;
    return row;
}

// ---- all rows of an answer ----

- (NSArray *)rowsOfAnswer:(PRLAnswer *)answer {
    NSMutableArray *rows = [NSMutableArray array];
    NSString *text = answer.text;
    NSMutableArray *finishedSteps = [NSMutableArray array];
    for (PRLStep *step in answer.steps)
        if (!step.isRunning) [finishedSteps addObject:step];
    if (finishedSteps.count) [rows addObjectsFromArray:[self rowsOfSteps:finishedSteps]];
    [rows addObjectsFromArray:[self rowsOfText:text isOpen:!answer.isFinished]];
    if (!answer.isFinished) {
        [rows addObject:[self statusRowOfAnswer:answer]];
        return rows;
    }
    if (answer.errorText) [rows addObject:[self problemRowOfAnswer:answer]];
    NSArray *sources = answer.sources;
    BOOL hasButtons = _isLast && text.length;
    if (hasButtons || sources.count) {
        PRLFooterRow *footer = [PRLFooterRow new];
        footer.gap = 4;
        footer.text = text;
        footer.hasButtons = hasButtons;
        footer.sourceCount = sources.count;
        [rows addObject:footer];
    }
    for (int i = 0; _showsSources && i < sources.count; i++) {
        PRLNoteRow *row = [[PRLNoteRow alloc] initWithText:sources[i][@"title"]
                                                      link:sources[i][@"url"]
                                                    number:i + 1
                                                  sizeStep:_sizeStep];
        row.gap = 8;
        [rows addObject:row];
    }
    return rows;
}

- (PRLRow *)problemRowOfAnswer:(PRLAnswer *)answer {
    BOOL canRetry = _isLast && !answer.isRefused;
    BOOL isKey = answer.isWrongKey;
    PRLProblemRow *row =
        [[PRLProblemRow alloc] initWithText:answer.errorText
                                     button:!canRetry ? nil
                                            : isKey   ? Tr(@"Open Settings")
                                                      : Tr(@"Try Again")
                                     action:isKey ? PRLActionSettings : PRLActionRetry];
    row.gap = 12;
    return row;
}

@end
