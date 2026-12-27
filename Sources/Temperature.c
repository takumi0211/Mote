#include "Temperature.h"

#include <IOKit/IOKitLib.h>
#include <math.h>
#include <stddef.h>
#include <stdint.h>
#include <string.h>

// AppleSMC's IOKit message layout is shared with the kernel.
typedef struct {
    uint32_t key;
    uint8_t version[6];
    uint16_t padding;
    uint32_t powerLimit[4];
    struct {
        uint32_t size;
        uint32_t type;
        uint8_t attributes;
    } keyInfo;
    uint8_t result;
    uint8_t status;
    uint8_t command;
    uint32_t argument;
    uint8_t bytes[32];
} SMCMessage;

_Static_assert(sizeof(SMCMessage) == 80, "AppleSMC message size");
_Static_assert(offsetof(SMCMessage, command) == 42, "AppleSMC command offset");
_Static_assert(offsetof(SMCMessage, bytes) == 48, "AppleSMC payload offset");

enum {
    SMCUserClientMethod = 2,
    SMCReadValue = 5,
    SMCReadKeyInfo = 9,
    SMCFloat = 0x666c7420, // 'flt '
    SMCFixedPoint = 0x73703738, // 'sp78'
    SMCChipMaximumTemperature = 0x54434d7a, // 'TCMz'
    SMCFanActualSpeed = 0x46304163 // 'F0Ac', first fan
};

_Static_assert(sizeof(float) == 4, "SMC 'flt ' payload size");

// Only encodings with a known type and exact size are ever read or decoded.
static bool isSupportedEncoding(uint32_t type, uint32_t size) {
    return (type == SMCFloat && size == sizeof(float))
        || (type == SMCFixedPoint && size == sizeof(uint16_t));
}

static bool callSMC(io_connect_t connection, const SMCMessage *request, SMCMessage *reply) {
    size_t replySize = sizeof(*reply);
    return IOConnectCallStructMethod(connection, SMCUserClientMethod, request, sizeof(*request),
                                    reply, &replySize) == KERN_SUCCESS
        && replySize == sizeof(*reply) && reply->result == 0;
}

static bool readSensor(io_connect_t connection, uint32_t key, double *result) {
    SMCMessage infoRequest = { .key = key, .command = SMCReadKeyInfo };
    SMCMessage info = { 0 };
    if (!callSMC(connection, &infoRequest, &info)) return false;
    if (!isSupportedEncoding(info.keyInfo.type, info.keyInfo.size)) return false;

    SMCMessage valueRequest = {
        .key = key,
        .keyInfo.size = info.keyInfo.size,
        .command = SMCReadValue
    };
    SMCMessage value = { 0 };
    if (!callSMC(connection, &valueRequest, &value)) return false;

    double reading;
    if (info.keyInfo.type == SMCFloat) {
        float encoded;
        memcpy(&encoded, value.bytes, sizeof(encoded));
        reading = encoded;
    } else {
        // sp78: big-endian signed fixed point with 8 fractional bits.
        uint16_t encoded = (uint16_t)((value.bytes[0] << 8) | value.bytes[1]);
        reading = (int16_t)encoded / 256.0;
    }

    if (!isfinite(reading)) return false;
    *result = reading;
    return true;
}

static bool readSMC(uint32_t key, double *result) {
    io_service_t service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
    if (!service) return false;

    io_connect_t connection = IO_OBJECT_NULL;
    kern_return_t status = IOServiceOpen(service, mach_task_self(), 0, &connection);
    IOObjectRelease(service);
    if (status != KERN_SUCCESS) return false;

    bool available = readSensor(connection, key, result);
    IOServiceClose(connection);
    return available;
}

bool readChipTemperature(double *celsius) {
    double reading;
    if (!celsius || !readSMC(SMCChipMaximumTemperature, &reading)) return false;
    if (reading <= 0 || reading >= 150) return false;
    *celsius = reading;
    return true;
}

bool readFanRPM(double *rpm) {
    double reading;
    if (!rpm || !readSMC(SMCFanActualSpeed, &reading)) return false;
    if (reading < 0 || reading >= 20000) return false;
    *rpm = reading;
    return true;
}
