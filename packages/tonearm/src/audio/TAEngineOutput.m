// The audio graph of TAEngine: the output unit, and between them if a preset is on, the iPod
// equalizer of Apple (the one behind Settings > Music > EQ).
#import "TAEngineInternal.h"
#import "TACore.h"
#if TARGET_OS_IPHONE
#import <AVFoundation/AVFoundation.h>
#endif

// Logs the failed call and returns NO.
#define TRY(x)                                                                                     \
    do {                                                                                           \
        OSStatus s_ = (x);                                                                         \
        if (s_ != noErr) {                                                                         \
            TALog(@"%s: %d", #x, (int)s_);                                                         \
            return NO;                                                                             \
        }                                                                                          \
    } while (0)

static const AudioComponentDescription kEqualizerComponent = {
    kAudioUnitType_Effect, kAudioUnitSubType_AUiPodEQ, kAudioUnitManufacturer_Apple, 0, 0};

// iOS asks for large blocks while the screen is locked.
static void AllowLargeSlices(AudioUnit unit) {
    UInt32 maximumFrames = 4096;
    AudioUnitSetProperty(unit, kAudioUnitProperty_MaximumFramesPerSlice, kAudioUnitScope_Global, 0,
                         &maximumFrames, sizeof maximumFrames);
}

@implementation TAEngine (OutputControl)

// The graph is: render callback, converter, equalizer, output. The equalizer has its own sample
// format, so the converter is necessary.
- (BOOL)connectEqualizer:(AUNode)equalizerNode
               converter:(AUNode)converterNode
                  output:(AUNode)outputNode
                    unit:(AudioUnit)outputUnit
                  format:(const AudioStreamBasicDescription *)pcm
                callback:(const AURenderCallbackStruct *)callback {
    AudioUnit converter;
    TRY(AUGraphNodeInfo(_graph, converterNode, NULL, &converter));
    TRY(AUGraphNodeInfo(_graph, equalizerNode, NULL, &_equalizer));
    AllowLargeSlices(converter);
    AllowLargeSlices(_equalizer);
    AudioStreamBasicDescription format;
    UInt32 size = sizeof format;
    TRY(AudioUnitGetProperty(_equalizer, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 0,
                             &format, &size));
    format.mSampleRate = OUTPUT_RATE;
    TRY(AudioUnitSetProperty(converter, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 0,
                             pcm, sizeof *pcm));
    TRY(AudioUnitSetProperty(converter, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Output, 0,
                             &format, sizeof format));
    TRY(AudioUnitSetProperty(_equalizer, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 0,
                             &format, sizeof format));
    TRY(AudioUnitSetProperty(_equalizer, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Output, 0,
                             &format, sizeof format));
    TRY(AudioUnitSetProperty(outputUnit, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 0,
                             &format, sizeof format));
    TRY(AUGraphSetNodeInputCallback(_graph, converterNode, 0, callback));
    TRY(AUGraphConnectNodeInput(_graph, converterNode, 0, equalizerNode, 0));
    TRY(AUGraphConnectNodeInput(_graph, equalizerNode, 0, outputNode, 0));
    return YES;
}
- (BOOL)buildGraph {
    AudioComponentDescription outputComponent = {kAudioUnitType_Output, kAudioUnitSubType_RemoteIO,
                                                 kAudioUnitManufacturer_Apple, 0, 0};
    AudioComponentDescription converterComponent = {kAudioUnitType_FormatConverter,
                                                    kAudioUnitSubType_AUConverter,
                                                    kAudioUnitManufacturer_Apple, 0, 0};
    // 16-bit stereo, as in the ring: 4 bytes in each frame.
    AudioStreamBasicDescription pcm = {OUTPUT_RATE,
                                       kAudioFormatLinearPCM,
                                       kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked,
                                       4,
                                       1,
                                       4,
                                       2,
                                       16,
                                       0};
    AUNode outputNode, converterNode, equalizerNode;
    AudioUnit outputUnit;
    TRY(NewAUGraph(&_graph));
    TRY(AUGraphAddNode(_graph, &outputComponent, &outputNode));
    if (_eqPreset) {
        TRY(AUGraphAddNode(_graph, &converterComponent, &converterNode));
        TRY(AUGraphAddNode(_graph, &kEqualizerComponent, &equalizerNode));
    }
    TRY(AUGraphOpen(_graph));
    TRY(AUGraphNodeInfo(_graph, outputNode, NULL, &outputUnit));
    AllowLargeSlices(outputUnit);
    AURenderCallbackStruct callback = {TAEngineRenderCallback, (__bridge void *)self};
    if (_eqPreset) {
        if (![self connectEqualizer:equalizerNode
                          converter:converterNode
                             output:outputNode
                               unit:outputUnit
                             format:&pcm
                           callback:&callback])
            return NO;
    } else {
        TRY(AudioUnitSetProperty(outputUnit, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input,
                                 0, &pcm, sizeof pcm));
        TRY(AUGraphSetNodeInputCallback(_graph, outputNode, 0, &callback));
    }
    TRY(AUGraphInitialize(_graph));
    [self applyPresetNow];
    return YES;
}
- (void)applyPresetNow {
    if (!_equalizer) return;
    CFArrayRef presets = NULL;
    UInt32 size = sizeof presets;
    if (AudioUnitGetProperty(_equalizer, kAudioUnitProperty_FactoryPresets, kAudioUnitScope_Global,
                             0, &presets, &size) != noErr ||
        !presets)
        return;
    if (_eqPreset - 1 < CFArrayGetCount(presets)) { // 0 is "Off"
        AUPreset *preset = (AUPreset *)CFArrayGetValueAtIndex(presets, _eqPreset - 1);
        AudioUnitSetProperty(_equalizer, kAudioUnitProperty_PresentPreset, kAudioUnitScope_Global,
                             0, preset, sizeof(AUPreset));
    }
    CFRelease(presets);
}

#pragma mark start and stop

- (BOOL)buildGraphOrPlainGraph {
    if ([self buildGraph]) return YES;
    [self dropGraph];
    if (!_eqPreset) return NO;
    _eqPreset = 0; // try again without the equalizer
    if ([self buildGraph]) return YES;
    [self dropGraph];
    return NO;
}
- (void)startNow {
    if (_graphRunning || (!_graph && ![self buildGraphOrPlainGraph])) return;
#if TARGET_OS_IPHONE
    [[AVAudioSession sharedInstance] setActive:YES error:NULL]; // the music of other apps stops
#endif
    OSStatus status = AUGraphStart(_graph);
    _graphRunning = status == noErr;
    if (status != noErr) TALog(@"AUGraphStart: %d", (int)status);
}
- (void)dropGraph {
    if (_graph) {
        AUGraphStop(_graph);
        AUGraphUninitialize(_graph);
        DisposeAUGraph(_graph);
    }
    _graph = NULL;
    _equalizer = NULL;
    _graphRunning = NO;
}

#pragma mark for the other files

// The first start of the audio hardware takes 0.2 s, and the iPhone 4 has only one processor core.
// So the first start waits until the player screen is open. Later starts are fast.
- (void)startOutput {
    if (_offline) return;
    int64_t delay = _startedBefore ? 0 : NSEC_PER_SEC * 0.4;
    _startedBefore = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, delay), _outputQueue, ^{
        if (_playing) [self startNow]; // the user can stop before the start is complete
    });
}
- (void)stopOutput {
    dispatch_async(_outputQueue, ^{
        if (_playing || !_graphRunning) return;
        AUGraphStop(_graph);
        _graphRunning = NO;
    });
}
- (void)applyPreset {
    dispatch_async(_outputQueue, ^{ [self applyPresetNow]; });
}
@end

@implementation TAEngine (Output)
- (void)prepareOutput {
    dispatch_async(_outputQueue, ^{
        if (!_graph) [self buildGraphOrPlainGraph];
    });
}
- (void)restartOutput {
    dispatch_async(_outputQueue, ^{ [self dropGraph]; });
    [self startOutput];
}
// The names come from the equalizer itself, so that names and order always agree.
+ (NSArray *)eqNames {
    static NSArray *names;
    if (names) return names;
    NSMutableArray *list = [NSMutableArray arrayWithObject:Tr(@"Off")];
    AudioComponent component = AudioComponentFindNext(NULL, &kEqualizerComponent);
    AudioUnit unit;
    if (component && AudioComponentInstanceNew(component, &unit) == noErr) {
        CFArrayRef presets = NULL;
        UInt32 size = sizeof presets;
        if (AudioUnitGetProperty(unit, kAudioUnitProperty_FactoryPresets, kAudioUnitScope_Global, 0,
                                 &presets, &size) == noErr &&
            presets) {
            for (CFIndex i = 0; i < CFArrayGetCount(presets); i++) {
                AUPreset *preset = (AUPreset *)CFArrayGetValueAtIndex(presets, i);
                [list addObject:[(__bridge NSString *)preset->presetName copy] ?: @"?"];
            }
            CFRelease(presets);
        }
        AudioComponentInstanceDispose(unit);
    }
    return names = list;
}
@end
