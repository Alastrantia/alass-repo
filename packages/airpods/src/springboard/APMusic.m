#import "APMusic.h"
#import "APPods.h"
#import "APResources.h"
#import "SpringBoardPrivate.h"

// The speech level goes from 1 (the user speaks) to 9 (silence).
static const int LoudSpeech = 2, NoSpeech = 8;
static const float VolumeDuringSpeech = .3; // a part of the volume that the user selected

@implementation APMusic {
    int _budsInEar;
    BOOL _didPause; // we stopped the music, not the user

    float _userVolume; // the volume before the user started to speak, or -1
    float _targetVolume;
    NSTimer *_volumeTimer;
}

- (void)start {
    _budsInEar = -1;
    _userVolume = -1;
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self
               selector:@selector(earsDidChange:)
                   name:APPodsEarsDidChange
                 object:nil];
    [center addObserver:self
               selector:@selector(speechDidChange:)
                   name:APPodsSpeechDidChange
                 object:nil];
    [center addObserver:self selector:@selector(channelDidClose) name:APPodsDidClose object:nil];
}

- (SBMediaController *)player {
    return (id)[SB(SBMediaController) sharedInstance];
}

- (void)channelDidClose {
    _budsInEar = -1;
    _didPause = NO;
    [self changeVolumeToPart:1];
}

- (void)earsDidChange:(NSNotification *)notification {
    int before = _budsInEar, now = [notification.object budsInEar];
    _budsInEar = now;
    if (before < 0 || now < 0 || !APPreference(@"ears", YES)) return;
    BOOL isPlaying = self.player.isPlaying;
    if (now < before && isPlaying) {
        [self.player pause];
        _didPause = YES;
    } else if (now > before && _didPause && !isPlaying) {
        [self.player play];
        _didPause = NO;
    } else if (isPlaying) {
        _didPause = NO; // the user started the music again
    }
}

- (void)speechDidChange:(NSNotification *)notification {
    int level = [notification.object speechLevel];
    float part = VolumeDuringSpeech;
    if (level >= NoSpeech) {
        part = 1;
    } else if (level > LoudSpeech) {
        float progress = (level - LoudSpeech) / (float)(NoSpeech - LoudSpeech);
        part += (1 - VolumeDuringSpeech) * progress;
    }
    [self changeVolumeToPart:part];
}

- (void)changeVolumeToPart:(float)part {
    if (_userVolume < 0) {
        if (part >= 1) return;
        _userVolume = self.player.volume;
    }
    _targetVolume = _userVolume * part;
    if (_volumeTimer) return;
    _volumeTimer = [NSTimer scheduledTimerWithTimeInterval:.05
                                                    target:self
                                                  selector:@selector(moveVolume)
                                                  userInfo:nil
                                                   repeats:YES];
}

// Go down quickly, because the user already speaks. Go up slowly, because this is more pleasant.
- (void)moveVolume {
    const float stepDown = .05, stepUp = .025;
    float volume = self.player.volume;
    float difference = _targetVolume - volume;
    if (fabsf(difference) >= stepDown) {
        [self.player setVolume:volume + (difference > 0 ? stepUp : -stepDown)];
        return;
    }
    [self.player setVolume:_targetVolume];
    [_volumeTimer invalidate];
    _volumeTimer = nil;
    BOOL isRestored = _targetVolume >= _userVolume;
    if (isRestored) _userVolume = -1;
}

@end
