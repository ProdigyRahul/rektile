#include "Usage.h"
#include <libproc.h>
#include <mach/mach_time.h>
#include <sys/proc_info.h>
#include <sys/resource.h>
#include <stdio.h>
#include <mach/mach.h>
#include <sys/sysctl.h>
#include <string.h>
#include <stdlib.h>

static uint64_t to_ns(uint64_t ticks) {
    mach_timebase_info_data_t t;
    mach_timebase_info(&t);
    return (uint64_t)((__uint128_t)ticks * t.numer / t.denom);
}

static void add_stats(pid_t pid, Usage *out, unsigned depth) {
    struct rusage_info_v6 ru = {0};
    if (pid <= 1 || proc_pid_rusage(pid, RUSAGE_INFO_V6, (rusage_info_t *)&ru) < 0) {
        ++out->unavailable;
        return;
    }
    struct proc_taskinfo info = {0};
    int n = proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &info, sizeof(info));
    if (n == sizeof(info)) out->threads += (uint32_t)info.pti_threadnum;
    out->processes++;
    out->resident_bytes += ru.ri_resident_size;
    out->footprint_bytes += ru.ri_phys_footprint;
    out->user_ns += to_ns(ru.ri_user_time);
    out->kernel_ns += to_ns(ru.ri_system_time);
    out->wakeups += ru.ri_pkg_idle_wkups + ru.ri_interrupt_wkups;
    out->pageins += ru.ri_pageins;
    out->read_bytes += ru.ri_diskio_bytesread;
    out->written_bytes += ru.ri_diskio_byteswritten;
    out->instructions += ru.ri_instructions;
    out->cycles += ru.ri_cycles;
    out->energy_nj += ru.ri_energy_nj;
    if (depth == 0) return;
    pid_t children[256] = {0};
    int count = proc_listchildpids(pid, children, sizeof(children));
    if (count < 0) { ++out->unavailable; return; }
    for (int i = 0; i < count && i < 256; ++i) {
        if (children[i] <= 1 || children[i] == pid) continue;
        // Exclude unrelated applications that a launcher might have started.
        char name[PROC_PIDPATHINFO_MAXSIZE] = {0};
        if (proc_pidpath(children[i], name, sizeof(name)) > 0 &&
            (strstr(name, "/Raycast.app/") || strstr(name, "/Raycast Backend") || strstr(name, "/com.raycast.macos/") ||
             strstr(name, "/Raktile.app/") || strstr(name, "/Raktile Benchmark.app/"))) {
            add_stats(children[i], out, depth - 1);
        }
    }
}

Usage measure_usage(pid_t pid, int descendants) {
    Usage usage = {0};
    add_stats(pid, &usage, descendants ? 8 : 0);
    return usage;
}

#ifdef RAKTILE_VALIDATE_USAGE
int main(int argc, const char *argv[]) {
    if (argc != 2) return 2;
    const pid_t pid = (pid_t)atoi(argv[1]);
    for (int tree = 0; tree <= 1; ++tree) {
        Usage ru = measure_usage(pid, tree);
        printf("processes=%u unavailable=%u rss=%llu footprint=%llu cpu=%.3f threads=%u energy=%llu\n",
               ru.processes, ru.unavailable, ru.resident_bytes, ru.footprint_bytes,
               (double)(ru.user_ns + ru.kernel_ns) / 1e9, ru.threads, ru.energy_nj);
    }
}
#endif

MachineLoad machine_load(void) {
    MachineLoad stats = {0};
    host_cpu_load_info_data_t data;
    mach_msg_type_number_t count = HOST_CPU_LOAD_INFO_COUNT;
    mach_port_t host = mach_host_self();
    if (host_statistics(host, HOST_CPU_LOAD_INFO, (host_info_t)&data, &count) == KERN_SUCCESS) {
        for (int i = 0; i < CPU_STATE_MAX; ++i) stats.ticks += data.cpu_ticks[i];
        stats.idle = data.cpu_ticks[CPU_STATE_IDLE];
    }
    mach_port_deallocate(mach_task_self(), host);
    size_t size = sizeof(stats.pressure);
    if (sysctlbyname("kern.memorystatus_vm_pressure_level", &stats.pressure, &size, NULL, 0) != 0) stats.pressure = -1;
    return stats;
}
