#import "BridgingHeader.h"

// Swift converts an incoming AURenderPullInputBlock into an escaping closure,
// copying the block and allocating a context on every non-nil pull. Build the
// outer block here once. Only the synchronous render body may use the pointer.
@implementation TruceRenderUnit
// Subclasses must supply the renderBody getter, as TruceAUAudioUnit does in Swift.
@dynamic renderBody;
- (AUInternalRenderBlock)internalRenderBlock {
    TruceRenderBody render = self.renderBody;
    return ^AUAudioUnitStatus(AudioUnitRenderActionFlags *flags,
                             const AudioTimeStamp *ts, AUAudioFrameCount frames,
                             NSInteger bus, AudioBufferList *out,
                             const AURenderEvent *events,
                             __unsafe_unretained AURenderPullInputBlock pull) {
        return render(ts, frames, out, events, (__bridge const void *)pull);
    };
}
@end
