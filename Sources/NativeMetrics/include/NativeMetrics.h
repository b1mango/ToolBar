#pragma once
#include <stdint.h>
#include <sys/types.h>
typedef struct {
    uint64_t user, sys, idle, nice, mem_used, mem_total, read, written, rx, tx;
    int has_disk;
} TBHost;
typedef struct {
    int pid;
    uint64_t cpu_ns, memory, read, written;
    char name[128];
} TBTask;
typedef struct {
    int pid, port, udp, remote_port;
    char local[64], remote[64];
} TBEndpoint;
int tb_network(TBHost *host);
int tb_uu_helpers(int *out, int capacity);
int tb_host(TBHost *host);
int tb_tasks(TBTask *tasks, int count);
int tb_endpoints(int pid, int all, TBEndpoint *rows, int capacity);
int tb_path(int pid, char *buffer, int bytes);
int tb_tcp_available(uint16_t port);
double tb_dns_rtt(const char *resolver);
