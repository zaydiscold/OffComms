// Standalone selected test app. Never looks up a default device or reads sample data.
#include <CoreAudio/CoreAudio.h>
#include <CoreFoundation/CoreFoundation.h>
#include <stdio.h>
#include <unistd.h>
#include <poll.h>

static OSStatus discard(AudioDeviceID device, const AudioTimeStamp *now, const AudioBufferList *in,
                        const AudioTimeStamp *it, AudioBufferList *out, const AudioTimeStamp *ot, void *context) {
    (void)device; (void)now; (void)in; (void)it; (void)out; (void)ot; (void)context;
    return noErr;
}
int main(void) {
    AudioObjectPropertyAddress addr = { kAudioHardwarePropertyTranslateUIDToDevice, kAudioObjectPropertyScopeGlobal, 0 };
    CFStringRef uid = CFSTR("wtf.zayd.offcomms.microphone");
    AudioDeviceID device = kAudioObjectUnknown;
    UInt32 size = sizeof device;
    OSStatus status = AudioObjectGetPropertyData(kAudioObjectSystemObject, &addr, sizeof uid, &uid, &size, &device);
    if (status != noErr || device == kAudioObjectUnknown) return 1;
    AudioDeviceIOProcID proc = NULL;
    status = AudioDeviceCreateIOProcID(device, discard, NULL, &proc);
    if (status != noErr) return 2;
    status = AudioDeviceStart(device, proc);
    if (status == noErr) {
        struct pollfd watch = { STDIN_FILENO, POLLIN, 0 };
        poll(&watch, 1, 10000);
        AudioDeviceStop(device, proc);
    } else fprintf(stderr, "Reader start: %d\n", (int)status);
    AudioDeviceDestroyIOProcID(device, proc);
    return status == noErr ? 0 : 3;
}
