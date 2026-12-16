#include "NativeMetrics.h"
#include <IOKit/IOKitLib.h>
#include <arpa/inet.h>
#include <libproc.h>
#include <mach/mach.h>
#include <mach/mach_time.h>
#include <net/if.h>
#include <net/if_dl.h>
#include <net/route.h>
#include <stddef.h>
#include <stdlib.h>
#include <string.h>
#include <sys/proc_info.h>
#include <sys/resource.h>
#include <sys/sysctl.h>
#include <unistd.h>

static uint64_t counter(CFDictionaryRef stats, CFStringRef key) {
    int64_t n = 0;
    CFNumberRef value = CFDictionaryGetValue(stats, key);
    if (value && CFGetTypeID(value) == CFNumberGetTypeID())
        CFNumberGetValue(value, kCFNumberSInt64Type, &n);
    return n > 0 ? (uint64_t)n : 0;
}
// Read 64-bit counters so a sustained transfer can cross 4 GiB without a false reset.
int tb_network(TBHost *h) {
    int mib[] = {CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0};
    size_t size = 0;
    if (sysctl(mib, 6, NULL, &size, NULL, 0) || !size)
        return 0;
    unsigned char *data = malloc(size);
    if (!data)
        return 0;
    if (sysctl(mib, 6, data, &size, NULL, 0)) {
        free(data);
        return 0;
    }
    h->rx = h->tx = 0;
    for (size_t i = 0; i + 4 <= size;) {
        struct if_msghdr2 hdr = {0};
        memcpy(&hdr, data + i, 4);
        if (hdr.ifm_msglen < 4 || hdr.ifm_msglen > size - i)
            break;
        if (hdr.ifm_type == RTM_IFINFO2 &&
            hdr.ifm_msglen >= sizeof(hdr) + offsetof(struct sockaddr_dl, sdl_data)) {
            memcpy(&hdr, data + i, sizeof(hdr));
            const struct sockaddr_dl *link = (const struct sockaddr_dl *)(data + i + sizeof(hdr));
            if ((hdr.ifm_flags & IFF_UP) && link->sdl_family == AF_LINK &&
                sizeof(hdr) + offsetof(struct sockaddr_dl, sdl_data) + link->sdl_nlen <= hdr.ifm_msglen &&
                ((link->sdl_nlen >= 2 && !memcmp(link->sdl_data, "en", 2)) ||
                 (link->sdl_nlen >= 6 && !memcmp(link->sdl_data, "pdp_ip", 6)))) {
                h->rx += hdr.ifm_data.ifi_ibytes;
                h->tx += hdr.ifm_data.ifi_obytes;
            }
        }
        i += hdr.ifm_msglen;
    }
    free(data);
    return 1;
}

// The viewer and its helpers are launched independently. Only inspect the current user's processes.
int tb_uu_helpers(int *out, int capacity) {
    int bytes = proc_listpids(PROC_UID_ONLY, getuid(), NULL, 0);
    if (bytes <= 0)
        return 0;
    bytes += 128 * sizeof(pid_t);
    pid_t *ids = malloc(bytes);
    if (!ids)
        return 0;
    int n = proc_listpids(PROC_UID_ONLY, getuid(), ids, bytes) / ((int)sizeof(pid_t)), count = 0;
    for (int i = 0; i < n && count < capacity; i++) {
        char name[128] = {0};
        if (ids[i] <= 0 || proc_name(ids[i], name, sizeof(name)) <= 0)
            continue;
        if (!strcmp(name, "UURemoteService") || !strcmp(name, "UURemoteServer"))
            out[count++] = ids[i];
    }
    free(ids);
    return count;
}
int tb_host(TBHost *h) {
    memset(h, 0, sizeof(*h));
    host_cpu_load_info_data_t cpu;
    mach_msg_type_number_t size = HOST_CPU_LOAD_INFO_COUNT;
    mach_port_t host = mach_host_self();
    if (host_statistics(host, HOST_CPU_LOAD_INFO, (host_info_t)&cpu, &size) != KERN_SUCCESS) {
        mach_port_deallocate(mach_task_self(), host);
        return 0;
    }
    h->user = cpu.cpu_ticks[CPU_STATE_USER];
    h->sys = cpu.cpu_ticks[CPU_STATE_SYSTEM];
    h->nice = cpu.cpu_ticks[CPU_STATE_NICE];
    h->idle = cpu.cpu_ticks[CPU_STATE_IDLE];
    vm_statistics64_data_t vm;
    size = HOST_VM_INFO64_COUNT;
    if (host_statistics64(host, HOST_VM_INFO64, (host_info64_t)&vm, &size) == KERN_SUCCESS) {
        h->mem_used = ((uint64_t)vm.internal_page_count + vm.wire_count + vm.compressor_page_count -
                       vm.purgeable_count) *
                      vm_kernel_page_size;
    }
    mach_port_deallocate(mach_task_self(), host);
    tb_network(h);
    io_iterator_t iter;
    if (IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"), &iter) ==
        KERN_SUCCESS) {
        io_object_t disk;
        while ((disk = IOIteratorNext(iter)) != IO_OBJECT_NULL) {
            CFDictionaryRef stats =
                IORegistryEntryCreateCFProperty(disk, CFSTR("Statistics"), kCFAllocatorDefault, 0);
            if (stats && CFGetTypeID(stats) == CFDictionaryGetTypeID()) {
                h->read += counter(stats, CFSTR("Bytes (Read)"));
                h->written += counter(stats, CFSTR("Bytes (Write)"));
                h->has_disk = 1;
            }
            if (stats)
                CFRelease(stats);
            IOObjectRelease(disk);
        }
        IOObjectRelease(iter);
    }
    return 1;
}
int tb_tasks(TBTask *tasks, int count) {
    int n = proc_listallpids(NULL, 0) + 256;
    if (n < 256)
        return 0;
    pid_t *pids = calloc(n, sizeof(pid_t));
    if (!pids)
        return 0;
    int actual = proc_listallpids(pids, n * sizeof(pid_t)), k = 0;
    mach_timebase_info_data_t tb;
    mach_timebase_info(&tb);
    for (int i = 0; i < actual && i < n && k < count; i++) {
        if (pids[i] <= 0)
            continue;
        struct rusage_info_v2 usage = {0};
        if (proc_pid_rusage(pids[i], RUSAGE_INFO_V2, (rusage_info_t *)&usage) != 0)
            continue;
        TBTask *t = &tasks[k++];
        t->pid = pids[i];
        proc_name(pids[i], t->name, sizeof(t->name));
        t->cpu_ns = (uint64_t)((usage.ri_user_time + usage.ri_system_time) * (double)tb.numer / tb.denom);
        t->memory = usage.ri_phys_footprint;
        t->read = usage.ri_diskio_bytesread;
        t->written = usage.ri_diskio_byteswritten;
    }
    free(pids);
    return k;
}
int tb_path(int pid, char *buf, int bytes) { return proc_pidpath(pid, buf, bytes); }
int tb_endpoints(int pid, int all, TBEndpoint *rows, int capacity) {
    int size = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, NULL, 0);
    if (size <= 0)
        return -1;
    size += 32 * sizeof(struct proc_fdinfo);
    struct proc_fdinfo *fds = malloc(size);
    if (!fds)
        return -1;
    int bytes = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, fds, size), k = 0;
    if (bytes < 0) {
        free(fds);
        return -1;
    }
    for (int i = 0; bytes > 0 && i < (int)(bytes / sizeof(*fds)) && k < capacity; i++) {
        if (fds[i].proc_fdtype != PROX_FDTYPE_SOCKET)
            continue;
        struct socket_fdinfo info;
        if (proc_pidfdinfo(pid, fds[i].proc_fd, PROC_PIDFDSOCKETINFO, &info, sizeof(info)) != sizeof(info))
            continue;
        struct socket_info *s = &info.psi;
        int udp = (s->soi_kind == SOCKINFO_IN && s->soi_protocol == IPPROTO_UDP);
        if (!udp && s->soi_kind != SOCKINFO_TCP)
            continue;
        if (!all && !udp && s->soi_proto.pri_tcp.tcpsi_state != TSI_S_LISTEN)
            continue;
        struct in_sockinfo *ip = udp ? &s->soi_proto.pri_in : &s->soi_proto.pri_tcp.tcpsi_ini;
        if (!ip->insi_lport || (!all && ip->insi_fport))
            continue;
        TBEndpoint *row = &rows[k++];
        row->pid = pid;
        row->udp = udp;
        row->port = ntohs((uint16_t)ip->insi_lport);
        row->remote_port = ntohs((uint16_t)ip->insi_fport);
        if (ip->insi_vflag & INI_IPV4) {
            inet_ntop(AF_INET, &ip->insi_laddr.ina_46.i46a_addr4, row->local, sizeof(row->local));
            inet_ntop(AF_INET, &ip->insi_faddr.ina_46.i46a_addr4, row->remote, sizeof(row->remote));
        } else {
            inet_ntop(AF_INET6, &ip->insi_laddr.ina_6, row->local, sizeof(row->local));
            inet_ntop(AF_INET6, &ip->insi_faddr.ina_6, row->remote, sizeof(row->remote));
        }
    }
    free(fds);
    return k;
}
int tb_tcp_available(uint16_t port) {
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0)
        return 0;
    struct sockaddr_in addr = {.sin_family = AF_INET,
                               .sin_addr.s_addr = htonl(INADDR_LOOPBACK),
                               .sin_port = htons(port),
                               .sin_len = sizeof(addr)};
    int ok = connect(fd, (struct sockaddr *)&addr, sizeof(addr)) == 0;
    close(fd);
    return ok;
}
