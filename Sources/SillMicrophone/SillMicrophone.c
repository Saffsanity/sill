// Sill Microphone: the Audio Server Plug-in that makes an iPhone's or iPad's microphone a microphone every app on
// the Mac can choose (docs/microphone-plan.md §3.2, §5.4). Written from the SDK's AudioServerPlugIn.h, standard C,
// as Apple documents a virtual audio device: the real-time path is C, never Swift.
//
// Two devices on one clock:
//   - "Sill Microphone" (UID me.saffer.sill.microphone): input only, one channel, 48 kHz Float32, visible, may be
//     the default input. What any app records from.
//   - "Sill Microphone Feed" (UID me.saffer.sill.microphone.feed): output only, the same format, hidden
//     (kAudioDevicePropertyIsHidden), never a default device. Only Sill for Mac (bundle ID me.saffer.sill.mac)
//     may run IO on it; any other client is refused at StartIO, and its output is zeroed before the mix besides.
// Both report the same zero time stamps from one anchor, so sample time T is the same instant on both. What the
// feed is given for sample time T is kept in a ring of one second, stamped with T; the microphone reading sample
// time T gets it, and silence for any frame not written for exactly T (never written, written a second earlier,
// or written before the clock was anchored again). Nothing else: no Mach services, no network, no files, no
// custom properties. Sill.app does everything about devices, pairing and the network.
//
// Threads: the property calls come on the Host's threads, under `gState`. The IO calls (GetZeroTimeStamp,
// Begin/Do/EndIOOperation) are on the Host's real-time IO threads: they take no lock and allocate nothing; they
// read the anchor and the ring through atomics. StartIO and StopIO are not real-time; they take `gState`.
//
// Checked by Tests/checks/mic-plugin with a stand-in Host (clang, no audio server), with mutants on this file.

#include <CoreAudio/AudioServerPlugIn.h>
#include <CoreFoundation/CoreFoundation.h>
#include <mach/mach_time.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdbool.h>
#include <stdint.h>
#include <string.h>

// MARK: Constants

#define kSillBundleID           "me.saffer.sill.mac"
#define kMicrophoneName         "Sill Microphone"
#define kFeedName               "Sill Microphone Feed"
#define kMicrophoneUID          "me.saffer.sill.microphone"
#define kFeedUID                "me.saffer.sill.microphone.feed"
#define kModelUID               "me.saffer.sill.microphone.model"
#define kManufacturer           "Sill"

enum {
    kObjectPlugIn           = kAudioObjectPlugInObject,
    kObjectMicrophone       = 2,
    kObjectMicrophoneStream = 3,
    kObjectFeed             = 4,
    kObjectFeedStream       = 5
};

#define kSampleRate     48000.0
#define kChannels       1
#define kRingFrames     48000u      // one second; also each device's zero time stamp period
#define kMaxClients     16

// MARK: State

static pthread_mutex_t gState = PTHREAD_MUTEX_INITIALIZER;
static UInt32 gRefCount = 0;
static AudioServerPlugInHostRef gHost = NULL;
static Float64 gHostTicksPerFrame = 0;
static UInt32 gMicrophoneIO = 0;            // StartIO minus StopIO on each device
static UInt32 gFeedIO = 0;
static UInt32 gSillClients[kMaxClients];    // the feed's clients whose bundle ID is Sill's; 0 is a free slot
static bool gMicrophoneStreamActive = true;
static bool gFeedStreamActive = true;

// Read on the IO threads.
static _Atomic uint64_t gAnchorHostTime = 0;
static _Atomic UInt32 gAllowedOnFeed[kMaxClients];   // a copy of gSillClients the IO threads read
static Float32 gRing[kRingFrames];
static _Atomic int64_t gStamp[kRingFrames];          // the sample time + 1 each slot was written for; 0 never

// MARK: The interface

static HRESULT  SM_QueryInterface(void* inDriver, REFIID inUUID, LPVOID* outInterface);
static ULONG    SM_AddRef(void* inDriver);
static ULONG    SM_Release(void* inDriver);
static OSStatus SM_Initialize(AudioServerPlugInDriverRef inDriver, AudioServerPlugInHostRef inHost);
static OSStatus SM_CreateDevice(AudioServerPlugInDriverRef inDriver, CFDictionaryRef inDescription,
                                const AudioServerPlugInClientInfo* inClientInfo, AudioObjectID* outDeviceObjectID);
static OSStatus SM_DestroyDevice(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID);
static OSStatus SM_AddDeviceClient(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID,
                                   const AudioServerPlugInClientInfo* inClientInfo);
static OSStatus SM_RemoveDeviceClient(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID,
                                      const AudioServerPlugInClientInfo* inClientInfo);
static OSStatus SM_PerformDeviceConfigurationChange(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID,
                                                    UInt64 inChangeAction, void* inChangeInfo);
static OSStatus SM_AbortDeviceConfigurationChange(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID,
                                                  UInt64 inChangeAction, void* inChangeInfo);
static Boolean  SM_HasProperty(AudioServerPlugInDriverRef inDriver, AudioObjectID inObjectID, pid_t inClientProcessID,
                               const AudioObjectPropertyAddress* inAddress);
static OSStatus SM_IsPropertySettable(AudioServerPlugInDriverRef inDriver, AudioObjectID inObjectID, pid_t inClientProcessID,
                                      const AudioObjectPropertyAddress* inAddress, Boolean* outIsSettable);
static OSStatus SM_GetPropertyDataSize(AudioServerPlugInDriverRef inDriver, AudioObjectID inObjectID, pid_t inClientProcessID,
                                       const AudioObjectPropertyAddress* inAddress, UInt32 inQualifierDataSize,
                                       const void* inQualifierData, UInt32* outDataSize);
static OSStatus SM_GetPropertyData(AudioServerPlugInDriverRef inDriver, AudioObjectID inObjectID, pid_t inClientProcessID,
                                   const AudioObjectPropertyAddress* inAddress, UInt32 inQualifierDataSize,
                                   const void* inQualifierData, UInt32 inDataSize, UInt32* outDataSize, void* outData);
static OSStatus SM_SetPropertyData(AudioServerPlugInDriverRef inDriver, AudioObjectID inObjectID, pid_t inClientProcessID,
                                   const AudioObjectPropertyAddress* inAddress, UInt32 inQualifierDataSize,
                                   const void* inQualifierData, UInt32 inDataSize, const void* inData);
static OSStatus SM_StartIO(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID);
static OSStatus SM_StopIO(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID);
static OSStatus SM_GetZeroTimeStamp(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID,
                                    Float64* outSampleTime, UInt64* outHostTime, UInt64* outSeed);
static OSStatus SM_WillDoIOOperation(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID,
                                     UInt32 inOperationID, Boolean* outWillDo, Boolean* outWillDoInPlace);
static OSStatus SM_BeginIOOperation(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID,
                                    UInt32 inOperationID, UInt32 inIOBufferFrameSize, const AudioServerPlugInIOCycleInfo* inIOCycleInfo);
static OSStatus SM_DoIOOperation(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, AudioObjectID inStreamObjectID,
                                 UInt32 inClientID, UInt32 inOperationID, UInt32 inIOBufferFrameSize,
                                 const AudioServerPlugInIOCycleInfo* inIOCycleInfo, void* ioMainBuffer, void* ioSecondaryBuffer);
static OSStatus SM_EndIOOperation(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID,
                                  UInt32 inOperationID, UInt32 inIOBufferFrameSize, const AudioServerPlugInIOCycleInfo* inIOCycleInfo);

static AudioServerPlugInDriverInterface gInterface = {
    NULL,
    SM_QueryInterface, SM_AddRef, SM_Release,
    SM_Initialize, SM_CreateDevice, SM_DestroyDevice, SM_AddDeviceClient, SM_RemoveDeviceClient,
    SM_PerformDeviceConfigurationChange, SM_AbortDeviceConfigurationChange,
    SM_HasProperty, SM_IsPropertySettable, SM_GetPropertyDataSize, SM_GetPropertyData, SM_SetPropertyData,
    SM_StartIO, SM_StopIO, SM_GetZeroTimeStamp,
    SM_WillDoIOOperation, SM_BeginIOOperation, SM_DoIOOperation, SM_EndIOOperation
};
static AudioServerPlugInDriverInterface* gInterfacePtr = &gInterface;
static AudioServerPlugInDriverRef gDriverRef = &gInterfacePtr;

// MARK: The factory (Info.plist's CFPlugInFactories)

void* SillMicrophone_Create(CFAllocatorRef inAllocator, CFUUIDRef inRequestedTypeUUID);
void* SillMicrophone_Create(CFAllocatorRef inAllocator, CFUUIDRef inRequestedTypeUUID) {
    (void)inAllocator;
    if (inRequestedTypeUUID == NULL || !CFEqual(inRequestedTypeUUID, kAudioServerPlugInTypeUUID)) return NULL;
    return gDriverRef;
}

// MARK: IUnknown

static HRESULT SM_QueryInterface(void* inDriver, REFIID inUUID, LPVOID* outInterface) {
    if (inDriver != gDriverRef || outInterface == NULL) return kAudioHardwareBadObjectError;
    CFUUIDRef requested = CFUUIDCreateFromUUIDBytes(NULL, inUUID);
    if (requested == NULL) return kAudioHardwareIllegalOperationError;
    HRESULT result = E_NOINTERFACE;
    if (CFEqual(requested, IUnknownUUID) || CFEqual(requested, kAudioServerPlugInDriverInterfaceUUID)) {
        pthread_mutex_lock(&gState);
        ++gRefCount;
        pthread_mutex_unlock(&gState);
        *outInterface = gDriverRef;
        result = S_OK;
    } else {
        *outInterface = NULL;
    }
    CFRelease(requested);
    return result;
}

static ULONG SM_AddRef(void* inDriver) {
    if (inDriver != gDriverRef) return 0;
    pthread_mutex_lock(&gState);
    if (gRefCount < UINT32_MAX) ++gRefCount;
    ULONG n = gRefCount;
    pthread_mutex_unlock(&gState);
    return n;
}

static ULONG SM_Release(void* inDriver) {
    if (inDriver != gDriverRef) return 0;
    pthread_mutex_lock(&gState);
    if (gRefCount > 0) --gRefCount;
    ULONG n = gRefCount;
    pthread_mutex_unlock(&gState);
    return n;
}

// MARK: Basic operations

static OSStatus SM_Initialize(AudioServerPlugInDriverRef inDriver, AudioServerPlugInHostRef inHost) {
    if (inDriver != gDriverRef) return kAudioHardwareBadObjectError;
    gHost = inHost;
    mach_timebase_info_data_t timebase;
    mach_timebase_info(&timebase);
    // Host ticks are nanoseconds × denom ÷ numer.
    gHostTicksPerFrame = (1000000000.0 / kSampleRate) * (Float64)timebase.denom / (Float64)timebase.numer;
    return kAudioHardwareNoError;
}

static OSStatus SM_CreateDevice(AudioServerPlugInDriverRef inDriver, CFDictionaryRef inDescription,
                                const AudioServerPlugInClientInfo* inClientInfo, AudioObjectID* outDeviceObjectID) {
    (void)inDescription; (void)inClientInfo; (void)outDeviceObjectID;
    return inDriver == gDriverRef ? kAudioHardwareUnsupportedOperationError : kAudioHardwareBadObjectError;
}

static OSStatus SM_DestroyDevice(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID) {
    (void)inDeviceObjectID;
    return inDriver == gDriverRef ? kAudioHardwareUnsupportedOperationError : kAudioHardwareBadObjectError;
}

static bool IsDevice(AudioObjectID inObjectID) { return inObjectID == kObjectMicrophone || inObjectID == kObjectFeed; }

/// Whether a client's bundle ID is Sill for Mac's, exactly.
static bool IsSill(CFStringRef inBundleID) {
    return inBundleID != NULL && CFStringCompare(inBundleID, CFSTR(kSillBundleID), 0) == kCFCompareEqualTo;
}

static bool SillClientLocked(UInt32 inClientID) {
    for (UInt32 i = 0; i < kMaxClients; ++i) if (gSillClients[i] == inClientID && inClientID != 0) return true;
    return false;
}

static void PublishClientsLocked(void) {
    for (UInt32 i = 0; i < kMaxClients; ++i) atomic_store_explicit(&gAllowedOnFeed[i], gSillClients[i], memory_order_release);
}

static OSStatus SM_AddDeviceClient(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID,
                                   const AudioServerPlugInClientInfo* inClientInfo) {
    if (inDriver != gDriverRef || !IsDevice(inDeviceObjectID)) return kAudioHardwareBadObjectError;
    if (inClientInfo == NULL) return kAudioHardwareIllegalOperationError;
    if (inDeviceObjectID != kObjectFeed || !IsSill(inClientInfo->mBundleID) || inClientInfo->mClientID == 0) return kAudioHardwareNoError;
    OSStatus result = kAudioHardwareNoError;
    pthread_mutex_lock(&gState);
    if (!SillClientLocked(inClientInfo->mClientID)) {
        UInt32 i = 0;
        while (i < kMaxClients && gSillClients[i] != 0) ++i;
        if (i < kMaxClients) gSillClients[i] = inClientInfo->mClientID; else result = kAudioHardwareIllegalOperationError;
        PublishClientsLocked();
    }
    pthread_mutex_unlock(&gState);
    return result;
}

static OSStatus SM_RemoveDeviceClient(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID,
                                      const AudioServerPlugInClientInfo* inClientInfo) {
    if (inDriver != gDriverRef || !IsDevice(inDeviceObjectID)) return kAudioHardwareBadObjectError;
    if (inClientInfo == NULL) return kAudioHardwareIllegalOperationError;
    if (inDeviceObjectID != kObjectFeed) return kAudioHardwareNoError;
    pthread_mutex_lock(&gState);
    for (UInt32 i = 0; i < kMaxClients; ++i) if (gSillClients[i] == inClientInfo->mClientID) gSillClients[i] = 0;
    PublishClientsLocked();
    pthread_mutex_unlock(&gState);
    return kAudioHardwareNoError;
}

static OSStatus SM_PerformDeviceConfigurationChange(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID,
                                                    UInt64 inChangeAction, void* inChangeInfo) {
    (void)inChangeAction; (void)inChangeInfo;
    if (inDriver != gDriverRef || !IsDevice(inDeviceObjectID)) return kAudioHardwareBadObjectError;
    return kAudioHardwareNoError;
}

static OSStatus SM_AbortDeviceConfigurationChange(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID,
                                                  UInt64 inChangeAction, void* inChangeInfo) {
    (void)inChangeAction; (void)inChangeInfo;
    if (inDriver != gDriverRef || !IsDevice(inDeviceObjectID)) return kAudioHardwareBadObjectError;
    return kAudioHardwareNoError;
}

// MARK: Properties

static AudioStreamBasicDescription Format(void) {
    AudioStreamBasicDescription f;
    memset(&f, 0, sizeof(f));
    f.mSampleRate = kSampleRate;
    f.mFormatID = kAudioFormatLinearPCM;
    f.mFormatFlags = kAudioFormatFlagIsFloat | kAudioFormatFlagsNativeEndian | kAudioFormatFlagIsPacked;
    f.mBytesPerPacket = sizeof(Float32) * kChannels;
    f.mFramesPerPacket = 1;
    f.mBytesPerFrame = sizeof(Float32) * kChannels;
    f.mChannelsPerFrame = kChannels;
    f.mBitsPerChannel = 32;
    return f;
}

static bool SameFormat(const AudioStreamBasicDescription* a) {
    AudioStreamBasicDescription f = Format();
    return a->mSampleRate == f.mSampleRate && a->mFormatID == f.mFormatID && a->mFormatFlags == f.mFormatFlags
        && a->mBytesPerPacket == f.mBytesPerPacket && a->mFramesPerPacket == f.mFramesPerPacket
        && a->mBytesPerFrame == f.mBytesPerFrame && a->mChannelsPerFrame == f.mChannelsPerFrame
        && a->mBitsPerChannel == f.mBitsPerChannel;
}

/// The streams a device has in a scope: its one stream in the global scope or its own direction's.
static UInt32 StreamsOf(AudioObjectID inDevice, AudioObjectPropertyScope inScope, AudioObjectID* outStream) {
    bool microphone = inDevice == kObjectMicrophone;
    bool shown = inScope == kAudioObjectPropertyScopeGlobal
        || (microphone && inScope == kAudioObjectPropertyScopeInput)
        || (!microphone && inScope == kAudioObjectPropertyScopeOutput);
    if (!shown) return 0;
    *outStream = microphone ? kObjectMicrophoneStream : kObjectFeedStream;
    return 1;
}

/// A property's value, or only its size when `outData` is NULL. One function for both, so the two never disagree.
/// kAudioHardwareUnknownPropertyError for a property the object does not have.
static OSStatus Property(AudioObjectID inObjectID, const AudioObjectPropertyAddress* inAddress, UInt32 inQualifierDataSize,
                         const void* inQualifierData, UInt32 inDataSize, UInt32* outDataSize, void* outData) {
#define VALUE(type, v) do { if (outData != NULL) { if (inDataSize < sizeof(type)) return kAudioHardwareBadPropertySizeError; \
        *((type*)outData) = (v); } *outDataSize = sizeof(type); return kAudioHardwareNoError; } while (0)
#define LIST(type, items, count) do { UInt32 n_ = (count); if (outData != NULL) { UInt32 room_ = inDataSize / (UInt32)sizeof(type); \
        if (n_ > room_) n_ = room_; if (n_ > 0) memcpy(outData, (items), n_ * sizeof(type)); } \
        *outDataSize = n_ * (UInt32)sizeof(type); return kAudioHardwareNoError; } while (0)

    const AudioObjectPropertySelector s = inAddress->mSelector;
    switch (inObjectID) {
    case kObjectPlugIn:
        switch (s) {
        case kAudioObjectPropertyBaseClass: VALUE(AudioClassID, kAudioObjectClassID);
        case kAudioObjectPropertyClass: VALUE(AudioClassID, kAudioPlugInClassID);
        case kAudioObjectPropertyOwner: VALUE(AudioObjectID, kAudioObjectUnknown);
        case kAudioObjectPropertyManufacturer: VALUE(CFStringRef, CFSTR(kManufacturer));
        case kAudioObjectPropertyOwnedObjects:
        case kAudioPlugInPropertyDeviceList: {
            AudioObjectID devices[2] = { kObjectMicrophone, kObjectFeed };
            LIST(AudioObjectID, devices, 2);
        }
        case kAudioPlugInPropertyTranslateUIDToDevice: {
            if (outData != NULL) {
                if (inDataSize < sizeof(AudioObjectID)) return kAudioHardwareBadPropertySizeError;
                AudioObjectID found = kAudioObjectUnknown;
                if (inQualifierDataSize == sizeof(CFStringRef) && inQualifierData != NULL) {
                    CFStringRef uid = *((const CFStringRef*)inQualifierData);
                    if (uid != NULL && CFStringCompare(uid, CFSTR(kMicrophoneUID), 0) == kCFCompareEqualTo) found = kObjectMicrophone;
                    else if (uid != NULL && CFStringCompare(uid, CFSTR(kFeedUID), 0) == kCFCompareEqualTo) found = kObjectFeed;
                }
                *((AudioObjectID*)outData) = found;
            }
            *outDataSize = sizeof(AudioObjectID);
            return kAudioHardwareNoError;
        }
        case kAudioPlugInPropertyResourceBundle: VALUE(CFStringRef, CFSTR(""));
        default: return kAudioHardwareUnknownPropertyError;
        }

    case kObjectMicrophone:
    case kObjectFeed: {
        const bool microphone = inObjectID == kObjectMicrophone;
        switch (s) {
        case kAudioObjectPropertyBaseClass: VALUE(AudioClassID, kAudioObjectClassID);
        case kAudioObjectPropertyClass: VALUE(AudioClassID, kAudioDeviceClassID);
        case kAudioObjectPropertyOwner: VALUE(AudioObjectID, kObjectPlugIn);
        case kAudioObjectPropertyName: VALUE(CFStringRef, microphone ? CFSTR(kMicrophoneName) : CFSTR(kFeedName));
        case kAudioObjectPropertyManufacturer: VALUE(CFStringRef, CFSTR(kManufacturer));
        case kAudioDevicePropertyDeviceUID: VALUE(CFStringRef, microphone ? CFSTR(kMicrophoneUID) : CFSTR(kFeedUID));
        case kAudioDevicePropertyModelUID: VALUE(CFStringRef, CFSTR(kModelUID));
        case kAudioDevicePropertyTransportType: VALUE(UInt32, kAudioDeviceTransportTypeVirtual);
        case kAudioDevicePropertyRelatedDevices: { AudioObjectID self = inObjectID; LIST(AudioObjectID, &self, 1); }
        case kAudioDevicePropertyClockDomain: VALUE(UInt32, 0);
        case kAudioDevicePropertyDeviceIsAlive: VALUE(UInt32, 1);
        case kAudioDevicePropertyDeviceIsRunning: {
            pthread_mutex_lock(&gState);
            UInt32 running = (microphone ? gMicrophoneIO : gFeedIO) > 0 ? 1 : 0;
            pthread_mutex_unlock(&gState);
            VALUE(UInt32, running);
        }
        case kAudioDevicePropertyDeviceCanBeDefaultDevice: VALUE(UInt32, microphone ? 1 : 0);
        case kAudioDevicePropertyDeviceCanBeDefaultSystemDevice: VALUE(UInt32, 0);
        case kAudioDevicePropertyLatency: VALUE(UInt32, 0);
        case kAudioDevicePropertySafetyOffset: VALUE(UInt32, 0);
        case kAudioObjectPropertyOwnedObjects:
        case kAudioDevicePropertyStreams: {
            AudioObjectID stream = kAudioObjectUnknown;
            UInt32 n = StreamsOf(inObjectID, inAddress->mScope, &stream);
            LIST(AudioObjectID, &stream, n);
        }
        case kAudioObjectPropertyControlList: LIST(AudioObjectID, NULL, 0);
        case kAudioDevicePropertyNominalSampleRate: VALUE(Float64, kSampleRate);
        case kAudioDevicePropertyAvailableNominalSampleRates: {
            AudioValueRange rate = { kSampleRate, kSampleRate };
            LIST(AudioValueRange, &rate, 1);
        }
        case kAudioDevicePropertyIsHidden: VALUE(UInt32, microphone ? 0 : 1);
        case kAudioDevicePropertyZeroTimeStampPeriod: VALUE(UInt32, kRingFrames);
        case kAudioDevicePropertyClockIsStable: VALUE(UInt32, 1);
        case kAudioDevicePropertyPreferredChannelsForStereo: {
            UInt32 channels[2] = { 1, 1 };
            LIST(UInt32, channels, 2);
        }
        default: return kAudioHardwareUnknownPropertyError;
        }
    }

    case kObjectMicrophoneStream:
    case kObjectFeedStream: {
        const bool input = inObjectID == kObjectMicrophoneStream;
        switch (s) {
        case kAudioObjectPropertyBaseClass: VALUE(AudioClassID, kAudioObjectClassID);
        case kAudioObjectPropertyClass: VALUE(AudioClassID, kAudioStreamClassID);
        case kAudioObjectPropertyOwner: VALUE(AudioObjectID, input ? kObjectMicrophone : kObjectFeed);
        case kAudioObjectPropertyOwnedObjects: LIST(AudioObjectID, NULL, 0);
        case kAudioStreamPropertyIsActive: {
            pthread_mutex_lock(&gState);
            UInt32 active = (input ? gMicrophoneStreamActive : gFeedStreamActive) ? 1 : 0;
            pthread_mutex_unlock(&gState);
            VALUE(UInt32, active);
        }
        case kAudioStreamPropertyDirection: VALUE(UInt32, input ? 1 : 0);
        case kAudioStreamPropertyTerminalType: VALUE(UInt32, input ? kAudioStreamTerminalTypeMicrophone : kAudioStreamTerminalTypeLine);
        case kAudioStreamPropertyStartingChannel: VALUE(UInt32, 1);
        case kAudioStreamPropertyLatency: VALUE(UInt32, 0);
        case kAudioStreamPropertyVirtualFormat:
        case kAudioStreamPropertyPhysicalFormat: VALUE(AudioStreamBasicDescription, Format());
        case kAudioStreamPropertyAvailableVirtualFormats:
        case kAudioStreamPropertyAvailablePhysicalFormats: {
            AudioStreamRangedDescription ranged;
            ranged.mFormat = Format();
            ranged.mSampleRateRange.mMinimum = kSampleRate;
            ranged.mSampleRateRange.mMaximum = kSampleRate;
            LIST(AudioStreamRangedDescription, &ranged, 1);
        }
        default: return kAudioHardwareUnknownPropertyError;
        }
    }

    default:
        return kAudioHardwareBadObjectError;
    }
#undef VALUE
#undef LIST
}

static Boolean SM_HasProperty(AudioServerPlugInDriverRef inDriver, AudioObjectID inObjectID, pid_t inClientProcessID,
                              const AudioObjectPropertyAddress* inAddress) {
    (void)inClientProcessID;
    if (inDriver != gDriverRef || inAddress == NULL) return false;
    UInt32 size = 0;
    // The UID translation needs its qualifier to give a value, never to exist.
    return Property(inObjectID, inAddress, 0, NULL, 0, &size, NULL) == kAudioHardwareNoError;
}

static OSStatus SM_IsPropertySettable(AudioServerPlugInDriverRef inDriver, AudioObjectID inObjectID, pid_t inClientProcessID,
                                      const AudioObjectPropertyAddress* inAddress, Boolean* outIsSettable) {
    (void)inClientProcessID;
    if (inDriver != gDriverRef || inAddress == NULL || outIsSettable == NULL) return kAudioHardwareBadObjectError;
    UInt32 size = 0;
    OSStatus status = Property(inObjectID, inAddress, 0, NULL, 0, &size, NULL);
    if (status != kAudioHardwareNoError) return status;
    const AudioObjectPropertySelector s = inAddress->mSelector;
    bool settable = false;
    if (IsDevice(inObjectID)) settable = s == kAudioDevicePropertyNominalSampleRate;
    else if (inObjectID == kObjectMicrophoneStream || inObjectID == kObjectFeedStream)
        settable = s == kAudioStreamPropertyIsActive || s == kAudioStreamPropertyVirtualFormat || s == kAudioStreamPropertyPhysicalFormat;
    *outIsSettable = settable;
    return kAudioHardwareNoError;
}

static OSStatus SM_GetPropertyDataSize(AudioServerPlugInDriverRef inDriver, AudioObjectID inObjectID, pid_t inClientProcessID,
                                       const AudioObjectPropertyAddress* inAddress, UInt32 inQualifierDataSize,
                                       const void* inQualifierData, UInt32* outDataSize) {
    (void)inClientProcessID;
    if (inDriver != gDriverRef || inAddress == NULL || outDataSize == NULL) return kAudioHardwareBadObjectError;
    return Property(inObjectID, inAddress, inQualifierDataSize, inQualifierData, 0, outDataSize, NULL);
}

static OSStatus SM_GetPropertyData(AudioServerPlugInDriverRef inDriver, AudioObjectID inObjectID, pid_t inClientProcessID,
                                   const AudioObjectPropertyAddress* inAddress, UInt32 inQualifierDataSize,
                                   const void* inQualifierData, UInt32 inDataSize, UInt32* outDataSize, void* outData) {
    (void)inClientProcessID;
    if (inDriver != gDriverRef || inAddress == NULL || outDataSize == NULL || outData == NULL) return kAudioHardwareBadObjectError;
    return Property(inObjectID, inAddress, inQualifierDataSize, inQualifierData, inDataSize, outDataSize, outData);
}

/// The only values that can be set are the ones the objects already have (one rate, one format), and a stream's
/// IsActive.
static OSStatus SM_SetPropertyData(AudioServerPlugInDriverRef inDriver, AudioObjectID inObjectID, pid_t inClientProcessID,
                                   const AudioObjectPropertyAddress* inAddress, UInt32 inQualifierDataSize,
                                   const void* inQualifierData, UInt32 inDataSize, const void* inData) {
    (void)inClientProcessID; (void)inQualifierDataSize; (void)inQualifierData;
    if (inDriver != gDriverRef || inAddress == NULL || inData == NULL) return kAudioHardwareBadObjectError;
    const AudioObjectPropertySelector s = inAddress->mSelector;
    if (IsDevice(inObjectID) && s == kAudioDevicePropertyNominalSampleRate) {
        if (inDataSize != sizeof(Float64)) return kAudioHardwareBadPropertySizeError;
        return *((const Float64*)inData) == kSampleRate ? kAudioHardwareNoError : kAudioHardwareIllegalOperationError;
    }
    if (inObjectID == kObjectMicrophoneStream || inObjectID == kObjectFeedStream) {
        if (s == kAudioStreamPropertyIsActive) {
            if (inDataSize != sizeof(UInt32)) return kAudioHardwareBadPropertySizeError;
            pthread_mutex_lock(&gState);
            if (inObjectID == kObjectMicrophoneStream) gMicrophoneStreamActive = *((const UInt32*)inData) != 0;
            else gFeedStreamActive = *((const UInt32*)inData) != 0;
            pthread_mutex_unlock(&gState);
            return kAudioHardwareNoError;
        }
        if (s == kAudioStreamPropertyVirtualFormat || s == kAudioStreamPropertyPhysicalFormat) {
            if (inDataSize != sizeof(AudioStreamBasicDescription)) return kAudioHardwareBadPropertySizeError;
            return SameFormat((const AudioStreamBasicDescription*)inData) ? kAudioHardwareNoError : kAudioDeviceUnsupportedFormatError;
        }
    }
    UInt32 size = 0;
    OSStatus status = Property(inObjectID, inAddress, 0, NULL, 0, &size, NULL);
    return status == kAudioHardwareNoError ? kAudioHardwareUnsupportedOperationError : status;
}

// MARK: IO

static OSStatus SM_StartIO(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID) {
    if (inDriver != gDriverRef || !IsDevice(inDeviceObjectID)) return kAudioHardwareBadObjectError;
    pthread_mutex_lock(&gState);
    // Only Sill feeds Sill Microphone.
    if (inDeviceObjectID == kObjectFeed && !SillClientLocked(inClientID)) {
        pthread_mutex_unlock(&gState);
        return kAudioHardwareIllegalOperationError;
    }
    UInt32* count = inDeviceObjectID == kObjectMicrophone ? &gMicrophoneIO : &gFeedIO;
    if (*count == UINT32_MAX) { pthread_mutex_unlock(&gState); return kAudioHardwareIllegalOperationError; }
    if (gMicrophoneIO == 0 && gFeedIO == 0) {
        // The first IO of either device anchors the one clock both report, and forgets everything written before.
        for (UInt32 i = 0; i < kRingFrames; ++i) atomic_store_explicit(&gStamp[i], 0, memory_order_relaxed);
        atomic_store_explicit(&gAnchorHostTime, mach_absolute_time(), memory_order_release);
    }
    ++*count;
    pthread_mutex_unlock(&gState);
    return kAudioHardwareNoError;
}

static OSStatus SM_StopIO(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID) {
    (void)inClientID;
    if (inDriver != gDriverRef || !IsDevice(inDeviceObjectID)) return kAudioHardwareBadObjectError;
    pthread_mutex_lock(&gState);
    UInt32* count = inDeviceObjectID == kObjectMicrophone ? &gMicrophoneIO : &gFeedIO;
    OSStatus result = *count == 0 ? kAudioHardwareNotRunningError : kAudioHardwareNoError;
    if (*count > 0) --*count;
    pthread_mutex_unlock(&gState);
    return result;
}

/// The last zero time stamp at or before now: whole periods of kRingFrames since the anchor, the same on both
/// devices. Real-time: no lock.
static OSStatus SM_GetZeroTimeStamp(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID,
                                    Float64* outSampleTime, UInt64* outHostTime, UInt64* outSeed) {
    (void)inClientID;
    if (inDriver != gDriverRef || !IsDevice(inDeviceObjectID)) return kAudioHardwareBadObjectError;
    if (outSampleTime == NULL || outHostTime == NULL || outSeed == NULL) return kAudioHardwareIllegalOperationError;
    const uint64_t anchor = atomic_load_explicit(&gAnchorHostTime, memory_order_acquire);
    const uint64_t now = mach_absolute_time();
    const Float64 ticksPerPeriod = gHostTicksPerFrame * (Float64)kRingFrames;
    const uint64_t periods = (now > anchor && ticksPerPeriod > 0) ? (uint64_t)((Float64)(now - anchor) / ticksPerPeriod) : 0;
    *outSampleTime = (Float64)periods * (Float64)kRingFrames;
    *outHostTime = anchor + (uint64_t)((Float64)periods * ticksPerPeriod);
    *outSeed = 1;
    return kAudioHardwareNoError;
}

static OSStatus SM_WillDoIOOperation(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID,
                                     UInt32 inOperationID, Boolean* outWillDo, Boolean* outWillDoInPlace) {
    (void)inClientID;
    if (inDriver != gDriverRef || !IsDevice(inDeviceObjectID)) return kAudioHardwareBadObjectError;
    if (outWillDo == NULL || outWillDoInPlace == NULL) return kAudioHardwareIllegalOperationError;
    bool will = inDeviceObjectID == kObjectMicrophone
        ? inOperationID == kAudioServerPlugInIOOperationReadInput
        : (inOperationID == kAudioServerPlugInIOOperationWriteMix || inOperationID == kAudioServerPlugInIOOperationProcessOutput);
    *outWillDo = will;
    *outWillDoInPlace = true;
    return kAudioHardwareNoError;
}

static OSStatus SM_BeginIOOperation(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID,
                                    UInt32 inOperationID, UInt32 inIOBufferFrameSize, const AudioServerPlugInIOCycleInfo* inIOCycleInfo) {
    (void)inClientID; (void)inOperationID; (void)inIOBufferFrameSize; (void)inIOCycleInfo;
    return inDriver == gDriverRef && IsDevice(inDeviceObjectID) ? kAudioHardwareNoError : kAudioHardwareBadObjectError;
}

static OSStatus SM_EndIOOperation(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID,
                                  UInt32 inOperationID, UInt32 inIOBufferFrameSize, const AudioServerPlugInIOCycleInfo* inIOCycleInfo) {
    (void)inClientID; (void)inOperationID; (void)inIOBufferFrameSize; (void)inIOCycleInfo;
    return inDriver == gDriverRef && IsDevice(inDeviceObjectID) ? kAudioHardwareNoError : kAudioHardwareBadObjectError;
}

/// Whether the IO threads may take `inClientID`'s output on the feed. Real-time: atomics only.
static bool AllowedOnFeed(UInt32 inClientID) {
    if (inClientID == 0) return false;
    for (UInt32 i = 0; i < kMaxClients; ++i)
        if (atomic_load_explicit(&gAllowedOnFeed[i], memory_order_acquire) == inClientID) return true;
    return false;
}

/// The feed's mix for sample times [start, start + n) into the ring, each frame stamped with its sample time.
static void Write(const Float32* inFrames, int64_t inStart, UInt32 inFrameCount) {
    for (UInt32 i = 0; i < inFrameCount; ++i) {
        const int64_t t = inStart + (int64_t)i;
        if (t < 0) continue;
        const uint64_t slot = (uint64_t)t % kRingFrames;
        gRing[slot] = inFrames[i];
        atomic_store_explicit(&gStamp[slot], t + 1, memory_order_release);
    }
}

/// Sample times [start, start + n) of the microphone from the ring: a frame written for exactly that time, else 0.
static void Read(Float32* outFrames, int64_t inStart, UInt32 inFrameCount) {
    for (UInt32 i = 0; i < inFrameCount; ++i) {
        const int64_t t = inStart + (int64_t)i;
        Float32 v = 0;
        if (t >= 0) {
            const uint64_t slot = (uint64_t)t % kRingFrames;
            if (atomic_load_explicit(&gStamp[slot], memory_order_acquire) == t + 1) v = gRing[slot];
        }
        outFrames[i] = v;
    }
}

static OSStatus SM_DoIOOperation(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, AudioObjectID inStreamObjectID,
                                 UInt32 inClientID, UInt32 inOperationID, UInt32 inIOBufferFrameSize,
                                 const AudioServerPlugInIOCycleInfo* inIOCycleInfo, void* ioMainBuffer, void* ioSecondaryBuffer) {
    (void)ioSecondaryBuffer;
    if (inDriver != gDriverRef || !IsDevice(inDeviceObjectID)) return kAudioHardwareBadObjectError;
    if (inIOCycleInfo == NULL || ioMainBuffer == NULL) return kAudioHardwareIllegalOperationError;
    // Never more than the ring holds: a larger buffer would write over what it reads.
    if (inIOBufferFrameSize > kRingFrames) return kAudioHardwareIllegalOperationError;
    Float32* frames = (Float32*)ioMainBuffer;
    if (inDeviceObjectID == kObjectMicrophone) {
        if (inStreamObjectID != kObjectMicrophoneStream) return kAudioHardwareBadObjectError;
        if (inOperationID == kAudioServerPlugInIOOperationReadInput)
            Read(frames, (int64_t)inIOCycleInfo->mInputTime.mSampleTime, inIOBufferFrameSize);
        return kAudioHardwareNoError;
    }
    if (inStreamObjectID != kObjectFeedStream) return kAudioHardwareBadObjectError;
    if (inOperationID == kAudioServerPlugInIOOperationProcessOutput) {
        // A client that is not Sill adds silence to the feed's mix.
        if (!AllowedOnFeed(inClientID)) memset(frames, 0, (size_t)inIOBufferFrameSize * sizeof(Float32) * kChannels);
    } else if (inOperationID == kAudioServerPlugInIOOperationWriteMix) {
        Write(frames, (int64_t)inIOCycleInfo->mOutputTime.mSampleTime, inIOBufferFrameSize);
    }
    return kAudioHardwareNoError;
}
