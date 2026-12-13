/* Host-test stub for esp_timer.h: the test defines this function and drives
 * it from the number of samples fed to the decoder, not from wall time. */
#pragma once
#include <stdint.h>
int64_t esp_timer_get_time(void);
