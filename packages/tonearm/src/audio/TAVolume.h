// The system volume for media. See TAVolume.m.
#import <Foundation/Foundation.h>

// Posted when the volume changes, or when the sound moves to a different speaker.
extern NSString *const TAVolumeChanged;

float TAVolumeNow(void); // 0…1
void TASetVolume(float volume);
