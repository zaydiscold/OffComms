// This file is linked only into the standalone demand test. No audio hardware is opened.
#include <CoreAudio/CoreAudio.h>
#include <CoreFoundation/CoreFoundation.h>
#include <assert.h>
#include <string.h>

enum { mic = 2, sink = 3, input = 4 };
static int readers, source = input, failing;
static unsigned live, created, starts;

void simulate(int count, int device, int fail) { readers = count; source = device; failing = fail; }
unsigned devicesOpen(void) { return live; }
unsigned totalStarts(void) { return starts; }
unsigned allocated(void) { return created; }

OSStatus AudioObjectGetPropertyData(AudioObjectID device, const AudioObjectPropertyAddress *address,
                                   UInt32 qualifierSize, const void *qualifier, UInt32 *size, void *data) {
    if (address->mSelector == kAudioDevicePropertyStreamFormat) {
        assert(device == input && *size == sizeof(AudioStreamBasicDescription));
        AudioStreamBasicDescription format = { .mSampleRate = 48000, .mFormatID = kAudioFormatLinearPCM,
            .mBitsPerChannel = 32, .mFormatFlags = kAudioFormatFlagIsFloat };
        memcpy(data, &format, sizeof(format));
        return noErr;
    }
    assert(*size == sizeof(UInt32));
    UInt32 value;
    switch (address->mSelector) {
        case kAudioHardwarePropertyTranslateUIDToDevice: {
            assert(qualifierSize == sizeof(CFStringRef));
            CFStringRef uid = *(const CFStringRef *)qualifier;
            if (CFEqual(uid, CFSTR("wtf.zayd.offcomms.microphone"))) value = mic;
            else if (CFEqual(uid, CFSTR("wtf.zayd.offcomms.microphone.sink"))) value = sink;
            else return kAudioHardwareBadDeviceError;
            break;
        }
        case kAudioHardwarePropertyDefaultInputDevice: value = source; break;
        case kAudioDevicePropertyDeviceIsRunningSomewhere:
            assert(device == mic);
            if (readers < 0) return kAudioHardwareBadDeviceError;
            value = readers > 0;
            break;
        default: return kAudioHardwareUnknownPropertyError;
    }
    memcpy(data,&value,sizeof(value));
    return noErr;
}

static OSStatus unused(AudioDeviceID d, const AudioTimeStamp *a, const AudioBufferList *b,
                       const AudioTimeStamp *c, AudioBufferList *e, const AudioTimeStamp *f, void *g) {
    return noErr;
}

OSStatus AudioDeviceCreateIOProcIDWithBlock(AudioDeviceIOProcID *id, AudioDeviceID device,
                                            dispatch_queue_t queue, AudioDeviceIOBlock callback) {
    assert((device == input || device == sink) && !(created & (1u << device)));
    created |= 1u << device;
    *id = unused;
    return noErr;
}
OSStatus AudioDeviceStart(AudioDeviceID device, AudioDeviceIOProcID proc) {
    if (device == failing) return kAudioHardwareBadDeviceError;
    assert(!(live & (1u << device)));
    live |= 1u << device;
    starts++;
    return noErr;
}
OSStatus AudioDeviceStop(AudioDeviceID device, AudioDeviceIOProcID proc) {
    assert(live & (1u << device));
    live &= ~(1u << device);
    return noErr;
}
OSStatus AudioDeviceDestroyIOProcID(AudioDeviceID device, AudioDeviceIOProcID proc) {
    assert((created & (1u << device)) && !(live & (1u << device)));
    created &= ~(1u << device);
    return noErr;
}
