// Exercise the compiled plug-in in an isolated process. No devices are opened.
#include <CoreAudio/AudioServerPlugIn.h>
#include <CoreFoundation/CoreFoundation.h>
#include <dlfcn.h>
#include <math.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define CHECK(c) do { if (!(c)) { fprintf(stderr, "FAIL Driver.c:%d: %s\n", __LINE__, #c); exit(1); } } while (0)
static AudioServerPlugInDriverRef driver;
static AudioObjectID mic, sink, inputStream, outputStream;
static AudioObjectID resolve(CFStringRef uid) {
    AudioObjectPropertyAddress addr = { kAudioPlugInPropertyTranslateUIDToDevice, kAudioObjectPropertyScopeGlobal, 0 };
    AudioObjectID obj = kAudioObjectUnknown;
    UInt32 size = sizeof(obj);
    CHECK((*driver)->GetPropertyData(driver, kAudioObjectPlugInObject, 0, &addr, sizeof(uid), &uid, size, &size, &obj) == noErr);
    CHECK(size == sizeof(obj));
    return obj;
}
static void get(AudioObjectID obj, UInt32 selector, UInt32 scope, void *out, UInt32 size) {
    AudioObjectPropertyAddress addr = { selector, scope, 0 };
    UInt32 actualSize = 0;
    CHECK((*driver)->GetPropertyData(driver, obj, 0, &addr, 0, NULL, size, &actualSize, out) == noErr);
    CHECK(actualSize == size);
}
static AudioObjectID inspect(AudioObjectID device, bool isInput) {
    AudioObjectID stream;
    UInt32 hidden = 0;
    get(device, kAudioDevicePropertyIsHidden, kAudioObjectPropertyScopeGlobal, &hidden, sizeof hidden);
    CHECK(hidden == !isInput);
    get(device, kAudioDevicePropertyStreams, isInput ? kAudioObjectPropertyScopeInput : kAudioObjectPropertyScopeOutput, &stream, sizeof stream);
    AudioStreamBasicDescription fmt;
    get(stream, kAudioStreamPropertyPhysicalFormat, kAudioObjectPropertyScopeGlobal, &fmt, sizeof fmt);
    CHECK(fmt.mSampleRate == 48000 && fmt.mChannelsPerFrame == 1 && fmt.mBytesPerFrame == sizeof(float));
    CHECK(fmt.mFormatID == kAudioFormatLinearPCM && (fmt.mFormatFlags & kAudioFormatFlagIsFloat));
    return stream;
}
static void run(AudioObjectID device, bool on) {
    CHECK((on ? (*driver)->StartIO : (*driver)->StopIO)(driver, device, 42) == noErr);
}
static void io(bool writing, float *samples, UInt32 n) {
    AudioServerPlugInIOCycleInfo cycle = {0};
    CHECK((*driver)->DoIOOperation(driver, writing ? sink : mic, writing ? outputStream : inputStream, 42,
        writing ? kAudioServerPlugInIOOperationWriteMix : kAudioServerPlugInIOOperationReadInput,
        n, &cycle, samples, NULL) == noErr);
}
enum { BLOCK = 512 };
static void writeBlock(void) {
    float block[BLOCK];
    for (unsigned i = 0; i < BLOCK; ++i) block[i] = (i+1) / 1024.0f;
    io(true, block, BLOCK);
}
static void expectSilence(const char *reason) {
    float block[BLOCK];
    memset(block, 0xff, sizeof block);
    io(false, block, BLOCK);
    for (unsigned i = 0; i < BLOCK; ++i) {
        if (block[i] != 0) {
            fprintf(stderr, "FAIL %s, sample %u = %g\n", reason, i, block[i]);
            exit(1);
        }
    }
}
static atomic_uint ready;
static void *stress(void *arg) {
    int role = *(int *)arg;
    atomic_fetch_add(&ready, 1);
    while (atomic_load(&ready) < 3) {}
    for (unsigned n = 0; n < 20000; ++n) {
        if (role == 0) writeBlock();
        if (role == 1) {
            float block[BLOCK];
            io(false, block, BLOCK);
            for (unsigned i = 0; i < BLOCK; ++i)
                CHECK(block[i] == 0 || block[i] == (i+1) / 1024.0f ||
                      block[i] == ((i + 128) % BLOCK + 1) / 1024.0f);
        }
        if (role == 2) {
            AudioObjectID device = n % 2 ? sink : mic;
            run(device, false);
            run(device, true);
        }
        Float64 sample;
        UInt64 host, seed;
        CHECK((*driver)->GetZeroTimeStamp(driver, mic, 42, &sample, &host, &seed) == noErr);
        CHECK(seed > 0 && host >= seed && sample >= 0 && fmod(sample, 4800) == 0);
    }
    return NULL;
}

static void testThreads(void) {
    pthread_t workers[3];
    int roles[] = {0,1,2};
    for (int i = 0; i < 3; i++) CHECK(!pthread_create(&workers[i], NULL, stress, &roles[i]));
    for (int i = 0; i < 3; i++) CHECK(!pthread_join(workers[i], NULL));
    run(sink,false);
    run(sink,true);
    expectSilence("stress reconnect");
    puts("PASS simultaneous HAL writes, reads, timestamps and 20,000 reconnects");
}
int main(int argc, char **argv) {
    CHECK(argc == 2);
    void *bundle = dlopen(argv[1], RTLD_NOW | RTLD_LOCAL);
    if (!bundle) { fprintf(stderr, "%s\n", dlerror()); return 1; }
    void *(*factory)(CFAllocatorRef, CFUUIDRef) = dlsym(bundle, "TurnOffDriverCreate");
    CHECK(factory && factory(NULL, NULL) == NULL);
    driver = factory(NULL, kAudioServerPlugInTypeUUID);
    AudioServerPlugInHostInterface host = {0};
    CHECK(driver && (*driver)->Initialize(driver, &host) == noErr);
    mic = resolve(CFSTR("wtf.zayd.offcomms.microphone"));
    sink = resolve(CFSTR("wtf.zayd.offcomms.microphone.sink"));
    CHECK(mic && sink && mic != sink && !resolve(CFSTR("not.turnoff")));
    CFStringRef name = NULL;
    get(mic, kAudioObjectPropertyName, kAudioObjectPropertyScopeGlobal, &name, sizeof name);
    CHECK(name && CFEqual(name, CFSTR("TurnOff")));
    CFRelease(name);
    inputStream = inspect(mic, true);
    outputStream = inspect(sink, false);
    run(mic, true);
    expectSilence("no writer");
    run(sink, true);
    float sent[BLOCK], received[BLOCK + 13];
    for (unsigned n = 1; n <= BLOCK; ++n) {
        for (unsigned i = 0; i < n; ++i) sent[i] = sinf((float)i / 10);
        memset(received, 0xff, sizeof received);
        io(true, sent, n);
        io(false, received, n + 13);
        CHECK(memcmp(sent, received, n * sizeof(float)) == 0);
        for (unsigned j = n; j < n + 13; ++j) CHECK(received[j] == 0);
    }
    writeBlock();
    run(sink, false);
    expectSilence("writer exit");
    run(sink, true);
    expectSilence("writer restart");
    writeBlock();
    run(mic, false);
    writeBlock();
    run(mic, true);
    expectSilence("reader reconnect with writer still active");
    for (int i = 0; i < 100; ++i) writeBlock();
    float zeros[BLOCK] = {0};
    for (int i = 0; i < 8; ++i) io(true, zeros, BLOCK);
    expectSilence("overflow backlog preceding newest silence");
    testThreads();
    run(sink, false);
    run(mic, false);
    puts("PASS isolated HAL plug-in: IDs, visibility, 48 kHz mono, 512 block lengths, underrun, overflow, writer exit, reconnect");
    return 0;
}
