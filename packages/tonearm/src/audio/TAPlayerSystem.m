// TAPlayer and iOS: interruptions, headphones and speakers, the lock screen and remote controls.
#import "TAPlayerInternal.h"
#import <AVFoundation/AVFoundation.h>
#import <MediaPlayer/MediaPlayer.h>

@implementation TAPlayer (SystemInternal)

- (void)observeAudioSession {
    AVAudioSession *session = [AVAudioSession sharedInstance];
    [session setCategory:AVAudioSessionCategoryPlayback error:NULL];
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self
               selector:@selector(interrupted:)
                   name:AVAudioSessionInterruptionNotification
                 object:nil];
    [center addObserver:self
               selector:@selector(routeChanged:)
                   name:AVAudioSessionRouteChangeNotification
                 object:nil];
    [center addObserver:self
               selector:@selector(mediaReset)
                   name:AVAudioSessionMediaServicesWereResetNotification
                 object:nil];
}

// To send the cover to iOS takes time. So this waits for the end of the animation on the screen,
// and changes that come together make only one update.
- (void)updateNowPlaying {
    SEL send = @selector(sendNowPlaying);
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:send object:nil];
    [self performSelector:send withObject:nil afterDelay:0.6];
}

- (void)sendNowPlaying {
    MPNowPlayingInfoCenter *center = [MPNowPlayingInfoCenter defaultCenter];
    TATrack *track = self.track;
    if (!track) {
        center.nowPlayingInfo = nil;
        return;
    }
    NSMutableDictionary *info = [NSMutableDictionary dictionary];
    info[MPMediaItemPropertyTitle] = track.title;
    if (track.artist) info[MPMediaItemPropertyArtist] = track.artist;
    if (track.album) info[MPMediaItemPropertyAlbumTitle] = track.album;
    info[MPMediaItemPropertyPlaybackDuration] = @(self.duration);
    info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = @(self.position);
    info[MPNowPlayingInfoPropertyPlaybackRate] = @(self.playing ? 1.0 : 0.0);
    UIImage *cover = [TACovers cached:track size:TACoverLarge];
    if (cover) info[MPMediaItemPropertyArtwork] = [[MPMediaItemArtwork alloc] initWithImage:cover];
    center.nowPlayingInfo = info;
    if (!cover) // load it, then do this again
        [TACovers load:track
                  size:TACoverLarge
                  done:^(UIImage *image) {
                      if (image && [self.track isEqual:track]) [self updateNowPlaying];
                  }];
}

#pragma mark events

- (void)interrupted:(NSNotification *)notification {
    if ([notification.userInfo[AVAudioSessionInterruptionTypeKey] intValue] ==
        AVAudioSessionInterruptionTypeBegan) {
        _resumeAfterInterruption = self.playing;
        if (self.playing) {
            [_engine pause];
            [self postChange];
        }
        return;
    }
    BOOL resume = _resumeAfterInterruption &&
                  [notification.userInfo[AVAudioSessionInterruptionOptionKey] intValue] ==
                      AVAudioSessionInterruptionOptionShouldResume;
    _resumeAfterInterruption = NO;
    [_engine restartOutput];
    if (resume) [self performSelector:@selector(resume) withObject:nil afterDelay:0.3];
}
// Stop if the headphones come out. If an AirPlay speaker goes away while the app is open, the song
// continues on the phone, as in the player of Apple.
- (void)routeChanged:(NSNotification *)notification {
    if ([notification.userInfo[AVAudioSessionRouteChangeReasonKey] intValue] !=
            AVAudioSessionRouteChangeReasonOldDeviceUnavailable ||
        !self.playing)
        return;
    AVAudioSessionRouteDescription *previous =
        notification.userInfo[AVAudioSessionRouteChangePreviousRouteKey];
    for (AVAudioSessionPortDescription *output in previous.outputs)
        if ([output.portType isEqualToString:AVAudioSessionPortAirPlay] &&
            [UIApplication sharedApplication].applicationState == UIApplicationStateActive)
            return;
    TAMain(^{ [self pause]; });
}
- (void)mediaReset {
    TAMain(^{
        [[AVAudioSession sharedInstance] setCategory:AVAudioSessionCategoryPlayback error:NULL];
        [_engine restartOutput];
    });
}
@end

@implementation TAPlayer (System)
- (void)remote:(UIEvent *)event {
    if (event.type != UIEventTypeRemoteControl) return;
    switch (event.subtype) {
    case UIEventSubtypeRemoteControlPlay:
        [self resume];
        break;
    case UIEventSubtypeRemoteControlPause:
    case UIEventSubtypeRemoteControlStop:
        [self pause];
        break;
    case UIEventSubtypeRemoteControlTogglePlayPause:
        [self toggle];
        break;
    case UIEventSubtypeRemoteControlNextTrack:
        [self forward];
        break;
    case UIEventSubtypeRemoteControlPreviousTrack:
        [self back];
        break;
    default:
        break;
    }
}
@end
