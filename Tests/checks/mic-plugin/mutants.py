"""Mutants of Sill Microphone (Sources/SillMicrophone/SillMicrophone.c): each changes it in one place, must compile
with the check and make it fail. usage: mutants.py ROOT"""
import os, subprocess, sys, tempfile
ROOT = sys.argv[1]; HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(ROOT, "Sources/SillMicrophone/SillMicrophone.c")
MUTANTS = [
    # Who feeds it.
    ("any bundle ID is Sill's", "return inBundleID != NULL && CFStringCompare(inBundleID, CFSTR(kSillBundleID), 0) == kCFCompareEqualTo;",
     "return inBundleID != NULL;"),
    ("a prefix of Sill's bundle ID is Sill's", "return inBundleID != NULL && CFStringCompare(inBundleID, CFSTR(kSillBundleID), 0) == kCFCompareEqualTo;",
     "return inBundleID != NULL && CFStringHasPrefix(inBundleID, CFSTR(kSillBundleID));"),
    ("anyone starts the feed", "    if (inDeviceObjectID == kObjectFeed && !SillClientLocked(inClientID)) {", "    if (false) {"),
    ("another's output reaches the mix", "        if (!AllowedOnFeed(inClientID)) memset(", "        if (false) memset("),
    ("client 0 allowed", "    if (inClientID == 0) return false;\n    for", "    if (inClientID == 0) return true;\n    for"),
    ("a removed client stays", "if (gSillClients[i] == inClientInfo->mClientID) gSillClients[i] = 0;", "if (gSillClients[i] == inClientInfo->mClientID) {}"),
    ("the IO threads never told", "    for (UInt32 i = 0; i < kMaxClients; ++i) atomic_store_explicit(&gAllowedOnFeed[i], gSillClients[i], memory_order_release);", ""),
    # The loopback.
    ("a stale second heard", "if (atomic_load_explicit(&gStamp[slot], memory_order_acquire) == t + 1) v = gRing[slot];", "v = gRing[slot];"),
    ("stamped one off", "atomic_store_explicit(&gStamp[slot], t + 1, memory_order_release);", "atomic_store_explicit(&gStamp[slot], t, memory_order_release);"),
    ("read at the output time", "Read(frames, (int64_t)inIOCycleInfo->mInputTime.mSampleTime", "Read(frames, (int64_t)inIOCycleInfo->mOutputTime.mSampleTime"),
    ("written at the input time", "Write(frames, (int64_t)inIOCycleInfo->mOutputTime.mSampleTime", "Write(frames, (int64_t)inIOCycleInfo->mInputTime.mSampleTime"),
    ("a read leaves the buffer", "        outFrames[i] = v;", "        if (v != 0) outFrames[i] = v;"),
    ("the anchor keeps the old second", "        for (UInt32 i = 0; i < kRingFrames; ++i) atomic_store_explicit(&gStamp[i], 0, memory_order_relaxed);\n", ""),
    ("anchored again while one runs", "    if (gMicrophoneIO == 0 && gFeedIO == 0) {", "    if (*count == 0) {"),
    ("the whole second refused", "    if (inIOBufferFrameSize > kRingFrames) return", "    if (inIOBufferFrameSize >= kRingFrames) return"),
    ("no bound", "    if (inIOBufferFrameSize > kRingFrames) return kAudioHardwareIllegalOperationError;\n", ""),
    ("the feed's stream on the microphone", "        if (inStreamObjectID != kObjectMicrophoneStream) return kAudioHardwareBadObjectError;\n", ""),
    # The clock.
    ("a stamp in the future", "    *outSampleTime = (Float64)periods * (Float64)kRingFrames;\n    *outHostTime = anchor + (uint64_t)((Float64)periods * ticksPerPeriod);",
     "    *outSampleTime = (Float64)(periods + 1) * (Float64)kRingFrames;\n    *outHostTime = anchor + (uint64_t)((Float64)(periods + 1) * ticksPerPeriod);"),
    ("half periods", "    const Float64 ticksPerPeriod = gHostTicksPerFrame * (Float64)kRingFrames;", "    const Float64 ticksPerPeriod = gHostTicksPerFrame * (Float64)kRingFrames / 2;"),
    ("the period's property halved", "case kAudioDevicePropertyZeroTimeStampPeriod: VALUE(UInt32, kRingFrames);", "case kAudioDevicePropertyZeroTimeStampPeriod: VALUE(UInt32, kRingFrames / 2);"),
    ("a stop too many is fine", "    OSStatus result = *count == 0 ? kAudioHardwareNotRunningError : kAudioHardwareNoError;", "    OSStatus result = kAudioHardwareNoError;"),
    ("never running", "UInt32 running = (microphone ? gMicrophoneIO : gFeedIO) > 0 ? 1 : 0;", "UInt32 running = 0;"),
    # The devices.
    ("the feed listed", "case kAudioDevicePropertyIsHidden: VALUE(UInt32, microphone ? 0 : 1);", "case kAudioDevicePropertyIsHidden: VALUE(UInt32, 0);"),
    ("the microphone hidden", "case kAudioDevicePropertyIsHidden: VALUE(UInt32, microphone ? 0 : 1);", "case kAudioDevicePropertyIsHidden: VALUE(UInt32, 1);"),
    ("the feed a default output", "case kAudioDevicePropertyDeviceCanBeDefaultDevice: VALUE(UInt32, microphone ? 1 : 0);",
     "case kAudioDevicePropertyDeviceCanBeDefaultDevice: VALUE(UInt32, 1);"),
    ("the system's sound device", "case kAudioDevicePropertyDeviceCanBeDefaultSystemDevice: VALUE(UInt32, 0);",
     "case kAudioDevicePropertyDeviceCanBeDefaultSystemDevice: VALUE(UInt32, 1);"),
    ("the UIDs swapped", "VALUE(CFStringRef, microphone ? CFSTR(kMicrophoneUID) : CFSTR(kFeedUID));", "VALUE(CFStringRef, microphone ? CFSTR(kFeedUID) : CFSTR(kMicrophoneUID));"),
    ("the feed's UID not found", "else if (uid != NULL && CFStringCompare(uid, CFSTR(kFeedUID), 0) == kCFCompareEqualTo) found = kObjectFeed;", ""),
    ("a UID's prefix found", "if (uid != NULL && CFStringCompare(uid, CFSTR(kMicrophoneUID), 0) == kCFCompareEqualTo) found = kObjectMicrophone;",
     "if (uid != NULL && CFStringHasPrefix(CFSTR(kMicrophoneUID), uid) && CFStringGetLength(uid) > 0) found = kObjectMicrophone;"),
    ("the feed's stream in input scope", "        || (!microphone && inScope == kAudioObjectPropertyScopeOutput);", "        || (!microphone);"),
    ("directions swapped", "case kAudioStreamPropertyDirection: VALUE(UInt32, input ? 1 : 0);", "case kAudioStreamPropertyDirection: VALUE(UInt32, input ? 0 : 1);"),
    ("two channels", "#define kChannels       1", "#define kChannels       2"),
    ("24 bits", "    f.mBitsPerChannel = 32;", "    f.mBitsPerChannel = 24;"),
    ("not packed", "kAudioFormatFlagIsFloat | kAudioFormatFlagsNativeEndian | kAudioFormatFlagIsPacked;", "kAudioFormatFlagIsFloat | kAudioFormatFlagsNativeEndian;"),
    ("any rate taken", "return *((const Float64*)inData) == kSampleRate ? kAudioHardwareNoError : kAudioHardwareIllegalOperationError;", "return kAudioHardwareNoError;"),
    ("any format taken", "return SameFormat((const AudioStreamBasicDescription*)inData) ? kAudioHardwareNoError : kAudioDeviceUnsupportedFormatError;", "return kAudioHardwareNoError;"),
    ("a list past its room", "        if (n_ > room_) n_ = room_;", ""),
    ("no size check", "if (inDataSize < sizeof(type)) return kAudioHardwareBadPropertySizeError;", ""),
    ("the name settable", "    if (IsDevice(inObjectID)) settable = s == kAudioDevicePropertyNominalSampleRate;", "    if (IsDevice(inObjectID)) settable = true;"),
    ("the mix never written", "    } else if (inOperationID == kAudioServerPlugInIOOperationWriteMix) {", "    } else if (false) {"),
    ("the feed reads", "        : (inOperationID == kAudioServerPlugInIOOperationWriteMix || inOperationID == kAudioServerPlugInIOOperationProcessOutput);",
     "        : (inOperationID != kAudioServerPlugInIOOperationCycle);"),
    ("another interface given", "if (CFEqual(requested, IUnknownUUID) || CFEqual(requested, kAudioServerPlugInDriverInterfaceUUID)) {", "if (true) {"),
    ("any type made", "if (inRequestedTypeUUID == NULL || !CFEqual(inRequestedTypeUUID, kAudioServerPlugInTypeUUID)) return NULL;", "if (inRequestedTypeUUID == NULL) return NULL;"),
]
caught = 0
orig = open(SRC).read()
for name, old, new in MUTANTS:
    if orig.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {orig.count(old)} times)"); continue
    with tempfile.TemporaryDirectory() as t:
        src = os.path.join(t, "SillMicrophone.c"); open(src, "w").write(orig.replace(old, new, 1))
        exe = os.path.join(t, "check")
        c = subprocess.run(["clang", "-std=c11", "-O1", "-Wno-unused-parameter", "-Wno-four-char-constants", f'-DSILL_MICROPHONE_SOURCE="{src}"',
                            os.path.join(HERE, "main.c"), "-framework", "CoreFoundation", "-o", exe], capture_output=True, text=True)
        if c.returncode != 0:
            print(f"{name}: did not compile\n{c.stderr[:300]}"); continue
        try:
            r = subprocess.run([exe], capture_output=True, text=True, timeout=60)
            failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
            if r.returncode != 0:
                caught += 1; print(f"{name}: caught ({failed[0][:100] if failed else r.returncode})")
            else:
                print(f"{name}: NOT CAUGHT")
        except subprocess.TimeoutExpired:
            caught += 1; print(f"{name}: caught (timed out)")
print(f"mutants caught: {caught} of {len(MUTANTS)}")
sys.exit(0 if caught == len(MUTANTS) else 1)
