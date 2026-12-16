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

void check_sidechain_pull(AUAudioUnit *unit) {
    AUInternalRenderBlock render = unit.internalRenderBlock;
    PullWitness *witness = [PullWitness new];
    AudioUnitRenderActionFlags flags = 0;
    AudioTimeStamp timestamp = { .mFlags = kAudioTimeStampSampleTimeValid };
    float left[256], right[256];
    struct { UInt32 count; AudioBuffer buffers[2]; } output = {
        2, {{1, sizeof(left), left}, {1, sizeof(right), right}}
    };
    // Disconnect on the second render. The previous sidechain must not leak through.
    for (int pass = 0; pass < 2; ++pass) {
        timestamp.mSampleTime = pass * 256;
        OSStatus result = render(&flags, &timestamp, 256, 0, (AudioBufferList *)&output, NULL,
            ^AUAudioUnitStatus(AudioUnitRenderActionFlags *f, const AudioTimeStamp *ts,
                               AUAudioFrameCount frames, NSInteger bus, AudioBufferList *out) {
                assert(bus == witness->calls % 2 && frames == 256);
                ++witness->calls;
                assert(out->mNumberBuffers == (bus == 0 ? 2 : 1));
                if (bus == 1 && pass == 1) return kAudioUnitErr_NoConnection;
                for (UInt32 c = 0; c < out->mNumberBuffers; ++c) {
                    float *samples = out->mBuffers[c].mData;
                    for (UInt32 i = 0; i < frames; ++i)
                        samples[i] = bus == 1 ? 0.5f : (c == 0 ? 0.25f : -0.25f);
                }
                return noErr;
            });
        assert(result == noErr);
        for (int i = 0; i < 256; ++i) {
            assert(left[i] == (pass == 0 ? 0.75f : 0.25f));
            assert(right[i] == (pass == 0 ? 0.25f : -0.25f));
        }
    }
    assert(witness->calls == 4 && witness->copies == 0);
    [witness release];
}
