// Compile without ARC. The host gives the AU a borrowed stack block.
// A copy to the heap retains its captured object, even if released immediately.
#import <AudioToolbox/AudioToolbox.h>
#import <assert.h>

@interface PullWitness : NSObject {
@public
    int copies;
    int calls;
}
@end

@implementation PullWitness
- (id)retain {
    ++copies;
    return [super retain];
}
@end

void check_borrowed_pull(AUAudioUnit *unit) {
    AUInternalRenderBlock render = unit.internalRenderBlock;
    PullWitness *witness = [PullWitness new];
    AudioTimeStamp timestamp = { .mSampleTime = 42, .mFlags = kAudioTimeStampSampleTimeValid };
    AudioBufferList output = {0};
    AudioUnitRenderActionFlags flags = 0;
    for (int i = 0; i < 128; ++i) {
        OSStatus result = render(&flags, &timestamp, 256, 0, &output, NULL,
            ^AUAudioUnitStatus(AudioUnitRenderActionFlags *f, const AudioTimeStamp *ts,
                               AUAudioFrameCount frames, NSInteger bus, AudioBufferList *out) {
                ++witness->calls;
                assert(bus == 0 && frames == 256 && ts->mSampleTime == 42 && out);
                // Stop before calling the mock DSP. Errors must propagate to the host.
                return kAudioUnitErr_NoConnection;
            });
        assert(result == kAudioUnitErr_NoConnection);
    }
    fprintf(stderr, "pull calls=%d copies=%d\n", witness->calls, witness->copies);
    assert(witness->calls == 128 && witness->copies == 0);
    [witness release];
}
