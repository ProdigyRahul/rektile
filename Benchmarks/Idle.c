// Gate a measurement on two seconds of normal memory pressure and idle CPU.
#include "Usage.h"
#include <stdio.h>
#include <unistd.h>

int main(void) {
    MachineLoad a = machine_load();
    for (int i = 0; i < 45; ++i) {
        sleep(2);
        MachineLoad b = machine_load();
        if (b.ticks > a.ticks && b.idle >= a.idle && a.pressure == 1 && b.pressure == 1) {
            const double idle = (double)(b.idle - a.idle) / (b.ticks - a.ticks);
            if (idle >= 0.75 && idle <= 1.0) {
                printf("%.6f\n", idle);
                return 0;
            }
        }
        a = b;
    }
    fprintf(stderr, "Timed out waiting for normal memory pressure and at least 75%% idle CPU.\n");
    return 1;
}
