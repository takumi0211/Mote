#pragma once

#include <stdbool.h>

// Both return false and leave the output untouched when no valid reading is available.
bool readChipTemperature(double *celsius);
bool readFanRPM(double *rpm);
