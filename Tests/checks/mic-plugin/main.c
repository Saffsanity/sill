// The mic-plugin check: Sill Microphone (Sources/SillMicrophone/SillMicrophone.c) against a stand-in Host, with no
// audio server: its factory and interface, every property the Host reads of its five objects, what may be set, the
// feed taken only from Sill, the shared zero time stamps, and the loopback from the feed to the microphone (a write
// at sample time T read back at T, silence where nothing was written for exactly T, the ring's wraparound, a stale
// second, a clock anchored again). The source is included whole (SILL_MICROPHONE_SOURCE), so its mutants compile
// with this file unchanged. Prints "FAIL …" for each failure and exits 1 if any.
#include SILL_MICROPHONE_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <math.h>

static int failures = 0, checks = 0;
static void check(bool ok, const char* what) {
    ++checks;
    if (!ok) { ++failures; printf("FAIL %s\n", what); }
}

static AudioServerPlugInDriverInterface** D;
static AudioServerPlugInHostInterface host;

static AudioObjectPropertyAddress addr(AudioObjectPropertySelector s, AudioObjectPropertyScope scope) {
    AudioObjectPropertyAddress a = { s, scope, kAudioObjectPropertyElementMain };
    return a;
}
static UInt32 u32(AudioObjectID o, AudioObjectPropertySelector s, AudioObjectPropertyScope scope, OSStatus* status) {
    AudioObjectPropertyAddress a = addr(s, scope);
    UInt32 v = 0xDEAD, size = 0;
    *status = (*D)->GetPropertyData(D, o, 0, &a, 0, NULL, sizeof(v), &size, &v);
    return v;
}
static UInt32 get32(AudioObjectID o, AudioObjectPropertySelector s) { OSStatus st; UInt32 v = u32(o, s, kAudioObjectPropertyScopeGlobal, &st); return st == 0 ? v : 0xFFFFFFFF; }
static bool str(AudioObjectID o, AudioObjectPropertySelector s, const char* want) {
    AudioObjectPropertyAddress a = addr(s, kAudioObjectPropertyScopeGlobal);
    CFStringRef v = NULL; UInt32 size = 0;
    if ((*D)->GetPropertyData(D, o, 0, &a, 0, NULL, sizeof(v), &size, &v) != 0 || v == NULL || size != sizeof(CFStringRef)) return false;
    CFStringRef w = CFStringCreateWithCString(NULL, want, kCFStringEncodingUTF8);
    bool same = CFStringCompare(v, w, 0) == kCFCompareEqualTo;
    CFRelease(w); CFRelease(v);
    return same;
}
static UInt32 list(AudioObjectID o, AudioObjectPropertySelector s, AudioObjectPropertyScope scope, AudioObjectID* out, UInt32 room) {
    AudioObjectPropertyAddress a = addr(s, scope);
    UInt32 size = 0;
    if ((*D)->GetPropertyData(D, o, 0, &a, 0, NULL, room * sizeof(AudioObjectID), &size, out) != 0) return 999;
    return size / sizeof(AudioObjectID);
}
static AudioObjectID translate(const char* uid) {
    AudioObjectPropertyAddress a = addr(kAudioPlugInPropertyTranslateUIDToDevice, kAudioObjectPropertyScopeGlobal);
    CFStringRef q = CFStringCreateWithCString(NULL, uid, kCFStringEncodingUTF8);
    AudioObjectID v = 12345; UInt32 size = 0;
    OSStatus st = (*D)->GetPropertyData(D, kAudioObjectPlugInObject, 0, &a, sizeof(q), &q, sizeof(v), &size, &v);
    CFRelease(q);
    return st == 0 ? v : 54321;
}
static AudioServerPlugInClientInfo client(UInt32 id, const char* bundle) {
    AudioServerPlugInClientInfo c;
    c.mClientID = id; c.mProcessID = (pid_t)(1000 + id); c.mIsNativeEndian = true;
    c.mBundleID = bundle ? CFStringCreateWithCString(NULL, bundle, kCFStringEncodingUTF8) : NULL;
    return c;
}
static AudioServerPlugInIOCycleInfo cycle(Float64 input, Float64 output) {
    AudioServerPlugInIOCycleInfo c;
    memset(&c, 0, sizeof(c));
    c.mIOCycleCounter = 1; c.mNominalIOBufferFrameSize = 480;
    c.mInputTime.mSampleTime = input; c.mOutputTime.mSampleTime = output;
    c.mInputTime.mFlags = c.mOutputTime.mFlags = kAudioTimeStampSampleTimeValid;
    return c;
}
static OSStatus feedWrite(UInt32 clientID, Float64 at, Float32* frames, UInt32 n) {
    AudioServerPlugInIOCycleInfo c = cycle(0, at);
    OSStatus a = (*D)->DoIOOperation(D, kObjectFeed, kObjectFeedStream, clientID, kAudioServerPlugInIOOperationProcessOutput, n, &c, frames, NULL);
    if (a != 0) return a;
    return (*D)->DoIOOperation(D, kObjectFeed, kObjectFeedStream, clientID, kAudioServerPlugInIOOperationWriteMix, n, &c, frames, NULL);
}
static OSStatus micRead(Float64 at, Float32* frames, UInt32 n) {
    AudioServerPlugInIOCycleInfo c = cycle(at, at + 100000);
    for (UInt32 i = 0; i < n; ++i) frames[i] = -7;      // never left as it was
    return (*D)->DoIOOperation(D, kObjectMicrophone, kObjectMicrophoneStream, 99, kAudioServerPlugInIOOperationReadInput, n, &c, frames, NULL);
}
static Float32 tone(int64_t t) { return (Float32)(0.001 * (double)((t % 997) + 1)); }

int main(void) {
    // The factory and IUnknown.
    check(SillMicrophone_Create(NULL, IUnknownUUID) == NULL, "the factory makes nothing for another type");
    D = (AudioServerPlugInDriverInterface**)SillMicrophone_Create(NULL, kAudioServerPlugInTypeUUID);
    check(D != NULL && *D != NULL, "the factory makes the driver for the Audio Server Plug-in type");
    if (D == NULL) { printf("FAIL no driver\n"); return 1; }
    LPVOID iface = NULL;
    check((*D)->QueryInterface(D, CFUUIDGetUUIDBytes(kAudioServerPlugInDriverInterfaceUUID), &iface) == S_OK && iface == D, "the driver interface");
    check((*D)->QueryInterface(D, CFUUIDGetUUIDBytes(IUnknownUUID), &iface) == S_OK && iface == D, "IUnknown");
    check((*D)->QueryInterface(D, CFUUIDGetUUIDBytes(kAudioServerPlugInTypeUUID), &iface) == E_NOINTERFACE && iface == NULL, "no other interface");
    memset(&host, 0, sizeof(host));
    check((*D)->Initialize(D, &host) == 0, "Initialize");
    check(gHostTicksPerFrame > 0, "a frame's host ticks known");
    AudioObjectID ids[8];

    // The plug-in object.
    check(get32(kAudioObjectPlugInObject, kAudioObjectPropertyClass) == kAudioPlugInClassID, "the plug-in's class");
    check(list(kAudioObjectPlugInObject, kAudioPlugInPropertyDeviceList, kAudioObjectPropertyScopeGlobal, ids, 8) == 2
          && ids[0] == kObjectMicrophone && ids[1] == kObjectFeed, "two devices: the microphone, the feed");
    check(list(kAudioObjectPlugInObject, kAudioPlugInPropertyDeviceList, kAudioObjectPropertyScopeGlobal, ids, 1) == 1, "a list cut to its room");
    check(translate("me.saffer.sill.microphone") == kObjectMicrophone, "the microphone found by its UID");
    check(translate("me.saffer.sill.microphone.feed") == kObjectFeed, "the feed found by its UID");
    check(translate("me.saffer.sill.microphone.fee") == kAudioObjectUnknown && translate("") == kAudioObjectUnknown
          && translate("me.saffer.sill.micro") == kAudioObjectUnknown, "no other UID, nor the start of one");
    check(str(kAudioObjectPlugInObject, kAudioObjectPropertyManufacturer, "Sill"), "the manufacturer");
    check(!(*D)->HasProperty(D, kAudioObjectPlugInObject, 0, &(AudioObjectPropertyAddress){ kAudioDevicePropertyDeviceUID, 0, 0 }), "the plug-in has no UID");

    // The devices.
    check(str(kObjectMicrophone, kAudioObjectPropertyName, "Sill Microphone"), "the microphone's name");
    check(str(kObjectFeed, kAudioObjectPropertyName, "Sill Microphone Feed"), "the feed's name");
    check(str(kObjectMicrophone, kAudioDevicePropertyDeviceUID, "me.saffer.sill.microphone"), "the microphone's UID");
    check(str(kObjectFeed, kAudioDevicePropertyDeviceUID, "me.saffer.sill.microphone.feed"), "the feed's UID");
    for (int d = 0; d < 2; ++d) {
        AudioObjectID dev = d == 0 ? kObjectMicrophone : kObjectFeed;
        check(get32(dev, kAudioObjectPropertyClass) == kAudioDeviceClassID, "a device's class");
        check(get32(dev, kAudioObjectPropertyOwner) == kAudioObjectPlugInObject, "a device's owner");
        check(get32(dev, kAudioDevicePropertyTransportType) == kAudioDeviceTransportTypeVirtual, "virtual");
        check(get32(dev, kAudioDevicePropertyDeviceIsAlive) == 1, "alive");
        check(get32(dev, kAudioDevicePropertyDeviceCanBeDefaultSystemDevice) == 0, "never the system's sound device");
        check(get32(dev, kAudioDevicePropertyZeroTimeStampPeriod) == 48000, "a period of 48,000 frames");
        check(get32(dev, kAudioDevicePropertyClockDomain) == 0, "one clock domain for both");
        AudioObjectPropertyAddress a = addr(kAudioDevicePropertyNominalSampleRate, kAudioObjectPropertyScopeGlobal);
        Float64 rate = 0; UInt32 size = 0;
        check((*D)->GetPropertyData(D, dev, 0, &a, 0, NULL, sizeof(rate), &size, &rate) == 0 && rate == 48000, "48 kHz");
        Boolean settable = false;
        check((*D)->IsPropertySettable(D, dev, 0, &a, &settable) == 0 && settable, "the rate may be set");
        Float64 other = 44100;
        check((*D)->SetPropertyData(D, dev, 0, &a, 0, NULL, sizeof(other), &other) != 0, "to no other rate");
        check((*D)->SetPropertyData(D, dev, 0, &a, 0, NULL, sizeof(rate), &rate) == 0, "to its own");
        a = addr(kAudioObjectPropertyName, kAudioObjectPropertyScopeGlobal);
        check((*D)->IsPropertySettable(D, dev, 0, &a, &settable) == 0 && !settable, "the name may not be set");
        UInt32 tiny = 0;
        a = addr(kAudioDevicePropertyNominalSampleRate, kAudioObjectPropertyScopeGlobal);
        check((*D)->GetPropertyData(D, dev, 0, &a, 0, NULL, sizeof(tiny), &size, &tiny) == kAudioHardwareBadPropertySizeError, "a buffer too small refused");
        check(get32(dev, kAudioDevicePropertyDeviceIsRunning) == 0, "not running before any IO");
    }
    check(get32(kObjectMicrophone, kAudioDevicePropertyIsHidden) == 0, "the microphone is listed");
    check(get32(kObjectFeed, kAudioDevicePropertyIsHidden) == 1, "the feed is hidden");
    check(get32(kObjectMicrophone, kAudioDevicePropertyDeviceCanBeDefaultDevice) == 1, "the microphone may be the default input");
    check(get32(kObjectFeed, kAudioDevicePropertyDeviceCanBeDefaultDevice) == 0, "the feed is never a default output");
    check(list(kObjectMicrophone, kAudioDevicePropertyStreams, kAudioObjectPropertyScopeInput, ids, 8) == 1 && ids[0] == kObjectMicrophoneStream,
          "the microphone's input stream");
    check(list(kObjectMicrophone, kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput, ids, 8) == 0, "the microphone has no output");
    check(list(kObjectFeed, kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput, ids, 8) == 1 && ids[0] == kObjectFeedStream,
          "the feed's output stream");
    check(list(kObjectFeed, kAudioDevicePropertyStreams, kAudioObjectPropertyScopeInput, ids, 8) == 0, "the feed has no input");
    check(list(kObjectFeed, kAudioDevicePropertyStreams, kAudioObjectPropertyScopeGlobal, ids, 8) == 1, "one stream in the global scope");
    check(list(kObjectMicrophone, kAudioObjectPropertyControlList, kAudioObjectPropertyScopeGlobal, ids, 8) == 0, "no controls");

    // The streams.
    check(get32(kObjectMicrophoneStream, kAudioStreamPropertyDirection) == 1, "the microphone's stream is input");
    check(get32(kObjectFeedStream, kAudioStreamPropertyDirection) == 0, "the feed's stream is output");
    check(get32(kObjectMicrophoneStream, kAudioObjectPropertyOwner) == kObjectMicrophone && get32(kObjectFeedStream, kAudioObjectPropertyOwner) == kObjectFeed,
          "each stream's owner");
    check(get32(kObjectMicrophoneStream, kAudioStreamPropertyTerminalType) == kAudioStreamTerminalTypeMicrophone, "a microphone's terminal");
    check(get32(kObjectFeedStream, kAudioStreamPropertyStartingChannel) == 1, "channel 1");
    for (int s = 0; s < 2; ++s) {
        AudioObjectID stream = s == 0 ? kObjectMicrophoneStream : kObjectFeedStream;
        AudioObjectPropertyAddress a = addr(kAudioStreamPropertyVirtualFormat, kAudioObjectPropertyScopeGlobal);
        AudioStreamBasicDescription f; UInt32 size = 0;
        memset(&f, 0, sizeof(f));
        check((*D)->GetPropertyData(D, stream, 0, &a, 0, NULL, sizeof(f), &size, &f) == 0
              && f.mSampleRate == 48000 && f.mFormatID == kAudioFormatLinearPCM && (f.mFormatFlags & kAudioFormatFlagIsFloat)
              && (f.mFormatFlags & kAudioFormatFlagIsPacked) && !(f.mFormatFlags & kAudioFormatFlagIsNonInterleaved)
              && f.mChannelsPerFrame == 1 && f.mBitsPerChannel == 32 && f.mBytesPerFrame == 4 && f.mBytesPerPacket == 4 && f.mFramesPerPacket == 1,
              "48 kHz mono 32-bit float, packed");
        check((*D)->SetPropertyData(D, stream, 0, &a, 0, NULL, sizeof(f), &f) == 0, "its own format may be set");
        AudioStreamBasicDescription g = f; g.mChannelsPerFrame = 2; g.mBytesPerFrame = g.mBytesPerPacket = 8;
        check((*D)->SetPropertyData(D, stream, 0, &a, 0, NULL, sizeof(g), &g) == kAudioDeviceUnsupportedFormatError, "no other format");
        a = addr(kAudioStreamPropertyAvailablePhysicalFormats, kAudioObjectPropertyScopeGlobal);
        AudioStreamRangedDescription r[2]; size = 0;
        check((*D)->GetPropertyData(D, stream, 0, &a, 0, NULL, sizeof(r), &size, r) == 0 && size == sizeof(AudioStreamRangedDescription)
              && r[0].mFormat.mSampleRate == 48000 && r[0].mSampleRateRange.mMinimum == 48000 && r[0].mSampleRateRange.mMaximum == 48000,
              "one available format");
    }
    check(!(*D)->HasProperty(D, 77, 0, &(AudioObjectPropertyAddress){ kAudioObjectPropertyClass, 0, 0 }), "no object 77");
    check(!(*D)->HasProperty(D, kObjectMicrophone, 0, &(AudioObjectPropertyAddress){ 'zzzz', 0, 0 }), "no unknown property");
    check((*D)->CreateDevice(D, NULL, NULL, NULL) == kAudioHardwareUnsupportedOperationError, "no device made on request");

    // Who may feed it.
    AudioServerPlugInClientInfo other = client(7, "com.example.recorder"), lookalike = client(6, "me.saffer.sill.mac.helper"),
                                sill = client(8, "me.saffer.sill.mac"), nobody = client(5, NULL), listener = client(9, "us.zoom.xos");
    check((*D)->AddDeviceClient(D, kObjectFeed, &other) == 0 && (*D)->AddDeviceClient(D, kObjectFeed, &lookalike) == 0
          && (*D)->AddDeviceClient(D, kObjectFeed, &nobody) == 0 && (*D)->AddDeviceClient(D, kObjectFeed, &sill) == 0
          && (*D)->AddDeviceClient(D, kObjectMicrophone, &listener) == 0, "clients added");
    check((*D)->StartIO(D, kObjectFeed, 7) == kAudioHardwareIllegalOperationError, "another app cannot run the feed");
    check((*D)->StartIO(D, kObjectFeed, 6) == kAudioHardwareIllegalOperationError, "nor one whose bundle ID only starts as Sill's");
    check((*D)->StartIO(D, kObjectFeed, 5) == kAudioHardwareIllegalOperationError, "nor one without a bundle ID");
    check(get32(kObjectFeed, kAudioDevicePropertyDeviceIsRunning) == 0, "the feed not running after refusals");
    uint64_t before = mach_absolute_time();
    check((*D)->StartIO(D, kObjectMicrophone, 9) == 0, "any app may record from the microphone");
    check(get32(kObjectMicrophone, kAudioDevicePropertyDeviceIsRunning) == 1, "the microphone running");
    check((*D)->StartIO(D, kObjectFeed, 8) == 0, "Sill runs the feed");
    check(get32(kObjectFeed, kAudioDevicePropertyDeviceIsRunning) == 1, "the feed running");

    // One clock.
    Float64 s1 = -1, s2 = -1; UInt64 h1 = 0, h2 = 0, seed = 0;
    check((*D)->GetZeroTimeStamp(D, kObjectMicrophone, 9, &s1, &h1, &seed) == 0 && seed == 1, "a zero time stamp");
    check((*D)->GetZeroTimeStamp(D, kObjectFeed, 8, &s2, &h2, &seed) == 0, "the feed's");
    uint64_t after = mach_absolute_time();
    check(s1 == 0 && s2 == 0 && h1 == h2 && h1 >= before && h1 <= after, "both at the anchor, the same instant, not in the future");
    atomic_store(&gAnchorHostTime, after - (uint64_t)(gHostTicksPerFrame * 48000 * 2.5));
    check((*D)->GetZeroTimeStamp(D, kObjectMicrophone, 9, &s1, &h1, &seed) == 0 && s1 == 96000, "2.5 s on: the stamp of 2 periods");
    check(h1 <= mach_absolute_time() && h1 + (uint64_t)(gHostTicksPerFrame * 48000) > after, "its host time the last period's start");
    (*D)->GetZeroTimeStamp(D, kObjectFeed, 8, &s2, &h2, &seed);
    check(s2 == s1 && h2 == h1, "the feed's the same");

    // What each device does in a cycle.
    Boolean will = false, inPlace = false;
    (*D)->WillDoIOOperation(D, kObjectMicrophone, 9, kAudioServerPlugInIOOperationReadInput, &will, &inPlace);
    check(will && inPlace, "the microphone reads input");
    (*D)->WillDoIOOperation(D, kObjectMicrophone, 9, kAudioServerPlugInIOOperationWriteMix, &will, &inPlace);
    check(!will, "the microphone writes nothing");
    (*D)->WillDoIOOperation(D, kObjectFeed, 8, kAudioServerPlugInIOOperationWriteMix, &will, &inPlace);
    check(will, "the feed writes its mix");
    (*D)->WillDoIOOperation(D, kObjectFeed, 8, kAudioServerPlugInIOOperationProcessOutput, &will, &inPlace);
    check(will && inPlace, "the feed sees each client's output");
    (*D)->WillDoIOOperation(D, kObjectFeed, 8, kAudioServerPlugInIOOperationReadInput, &will, &inPlace);
    check(!will, "the feed reads nothing");

    // The loopback.
    Float32 w[48000], r[48000];
    for (int i = 0; i < 480; ++i) w[i] = tone(1000 + i);
    check(feedWrite(8, 1000, w, 480) == 0, "Sill writes 480 frames at 1,000");
    check(micRead(1000, r, 480) == 0, "the microphone reads at 1,000");
    bool same = true; for (int i = 0; i < 480; ++i) same = same && r[i] == tone(1000 + i);
    check(same, "and hears exactly what was written for those sample times");
    // A meeting and a dictation app can read the same interval independently.
    // Neither app needs an identity known to Sill, and neither may write the feed.
    AudioServerPlugInClientInfo dictation = client(10, "com.example.dictation");
    check((*D)->AddDeviceClient(D, kObjectMicrophone, &dictation) == 0 &&
          (*D)->StartIO(D, kObjectMicrophone, 10) == 0, "a second app can start input during a call");
    check((*D)->StartIO(D, kObjectFeed, 10) == kAudioHardwareIllegalOperationError,
          "reading the microphone does not give an app write access");
    AudioServerPlugInIOCycleInfo shared = cycle(1000, 0);
    for (UInt32 id = 9; id <= 10; ++id) {
        for (int i = 0; i < 480; ++i) r[i] = -7;
        check((*D)->DoIOOperation(D, kObjectMicrophone, kObjectMicrophoneStream, id,
              kAudioServerPlugInIOOperationReadInput, 480, &shared, r, NULL) == 0,
              "the app reads its input buffer");
        same = true;
        for (int i = 0; i < 480; ++i) same = same && r[i] == tone(1000 + i);
        check(same, "each app receives all the same samples");
    }
    check((*D)->StopIO(D, kObjectMicrophone, 10) == 0 &&
          (*D)->RemoveDeviceClient(D, kObjectMicrophone, &dictation) == 0, "the dictation app leaves");
    CFRelease(dictation.mBundleID);
    check(get32(kObjectMicrophone, kAudioDevicePropertyDeviceIsRunning) == 1, "the meeting still has input");

    micRead(1240, r, 480);
    same = true; for (int i = 0; i < 240; ++i) same = same && r[i] == tone(1240 + i);
    bool silent = true; for (int i = 240; i < 480; ++i) silent = silent && r[i] == 0;
    check(same && silent, "half written, half silence after it");
    micRead(500, r, 480);
    silent = true; for (int i = 0; i < 480; ++i) silent = silent && r[i] == 0;
    check(silent, "silence before anything was written");
    micRead(-240, r, 480);
    silent = true; for (int i = 0; i < 480; ++i) silent = silent && r[i] == 0;
    check(silent, "a sample time before 0: silence");
    check(micRead(1000 + 48000, r, 480) == 0, "a second later");
    silent = true; for (int i = 0; i < 480; ++i) silent = silent && r[i] == 0;
    check(silent, "the same slots a second later: silence, never the old second");
    for (int i = 0; i < 480; ++i) w[i] = tone(47800 + i);
    feedWrite(8, 47800, w, 480);
    micRead(47800, r, 480);
    same = true; for (int i = 0; i < 480; ++i) same = same && r[i] == tone(47800 + i);
    check(same, "across the ring's end: every frame");
    check(gStamp[0] == 48001 && gStamp[47999] == 48000, "the wrapped frames' stamps");

    // Another app's output reaches nothing.
    for (int i = 0; i < 480; ++i) w[i] = 0.5f;
    AudioServerPlugInIOCycleInfo c = cycle(0, 5000);
    (*D)->DoIOOperation(D, kObjectFeed, kObjectFeedStream, 7, kAudioServerPlugInIOOperationProcessOutput, 480, &c, w, NULL);
    silent = true; for (int i = 0; i < 480; ++i) silent = silent && w[i] == 0;
    check(silent, "another client's output zeroed before the mix");
    for (int i = 0; i < 480; ++i) w[i] = 0.5f;
    (*D)->DoIOOperation(D, kObjectFeed, kObjectFeedStream, 0, kAudioServerPlugInIOOperationProcessOutput, 480, &c, w, NULL);
    check(w[0] == 0, "client 0's zeroed too");
    for (int i = 0; i < 480; ++i) w[i] = 0.5f;
    (*D)->DoIOOperation(D, kObjectFeed, kObjectFeedStream, 8, kAudioServerPlugInIOOperationProcessOutput, 480, &c, w, NULL);
    same = true; for (int i = 0; i < 480; ++i) same = same && w[i] == 0.5f;
    check(same, "Sill's kept");

    // Bounds.
    for (int i = 0; i < 48000; ++i) w[i] = tone(i);
    check(feedWrite(8, 0, w, 48000) == 0, "a buffer of the ring's whole second taken");
    check(feedWrite(8, 0, w, 48001) == kAudioHardwareIllegalOperationError, "one frame more refused");
    for (int i = 0; i < 4; ++i) r[i] = 3;
    AudioServerPlugInIOCycleInfo big = cycle(0, 0);
    check((*D)->DoIOOperation(D, kObjectMicrophone, kObjectMicrophoneStream, 9, kAudioServerPlugInIOOperationReadInput, 48001, &big, r, NULL)
          == kAudioHardwareIllegalOperationError && r[0] == 3, "a read larger than the ring refused, its buffer untouched");
    check((*D)->DoIOOperation(D, kObjectMicrophone, kObjectFeedStream, 9, kAudioServerPlugInIOOperationReadInput, 480, &big, r, NULL)
          == kAudioHardwareBadObjectError, "the feed's stream on the microphone refused");
    check((*D)->DoIOOperation(D, kObjectFeed, kObjectMicrophoneStream, 8, kAudioServerPlugInIOOperationWriteMix, 480, &big, w, NULL)
          == kAudioHardwareBadObjectError, "the microphone's stream on the feed refused");

    // Sill leaves; then nothing feeds; the clock is anchored again only once both have stopped.
    for (int i = 0; i < 480; ++i) w[i] = tone(2000 + i);
    feedWrite(8, 2000, w, 480);
    micRead(2000, r, 480);
    check(r[0] == tone(2000) && r[479] == tone(2479), "written at 2,000 and heard");
    check((*D)->StopIO(D, kObjectFeed, 8) == 0 && (*D)->StartIO(D, kObjectFeed, 8) == 0, "the feed stopped and started while the microphone runs");
    micRead(2000, r, 480);
    check(r[0] == tone(2000), "the clock kept: what was written still heard");
    check((*D)->RemoveDeviceClient(D, kObjectFeed, &sill) == 0, "Sill's client removed");
    for (int i = 0; i < 480; ++i) w[i] = 0.5f;
    (*D)->DoIOOperation(D, kObjectFeed, kObjectFeedStream, 8, kAudioServerPlugInIOOperationProcessOutput, 480, &c, w, NULL);
    check(w[0] == 0, "a removed client's output zeroed");
    check((*D)->StopIO(D, kObjectFeed, 8) == 0, "the feed stopped");
    check((*D)->StartIO(D, kObjectFeed, 8) == kAudioHardwareIllegalOperationError, "a removed client cannot start it again");
    micRead(2000, r, 480);
    check(r[0] == tone(2000), "still the ring's while the microphone runs");
    check((*D)->StopIO(D, kObjectMicrophone, 9) == 0, "the microphone stopped");
    check((*D)->StopIO(D, kObjectMicrophone, 9) == kAudioHardwareNotRunningError, "a stop too many");
    check(get32(kObjectMicrophone, kAudioDevicePropertyDeviceIsRunning) == 0, "not running");
    check((*D)->StartIO(D, kObjectMicrophone, 9) == 0, "started again");
    micRead(2000, r, 480);
    silent = true; for (int i = 0; i < 480; ++i) silent = silent && r[i] == 0;
    check(silent, "a new anchor forgets what was written before it");
    (*D)->StopIO(D, kObjectMicrophone, 9);

    printf("mic-plugin: %d checks, %d failed\n", checks, failures);
    return failures == 0 ? 0 : 1;
}
