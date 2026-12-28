#ifndef REKTILE_USAGE_H
#define REKTILE_USAGE_H
#include <stdint.h>
#include <sys/types.h>

// Only cumulative counters, no process names, arguments or open files.
typedef struct {
    uint64_t resident_bytes;
    uint64_t footprint_bytes;
    uint64_t user_ns;
    uint64_t kernel_ns;
    uint64_t wakeups;
    uint64_t pageins;
    uint64_t read_bytes;
    uint64_t written_bytes;
    uint64_t instructions;
    uint64_t cycles;
    uint64_t energy_nj;
    uint32_t threads;
    uint32_t processes;
    uint32_t unavailable;
} Usage;

Usage measure_usage(pid_t pid, int descendants);
typedef struct {
    uint64_t ticks;
    uint64_t idle;
    int pressure;
} MachineLoad;
MachineLoad machine_load(void);
#endif
