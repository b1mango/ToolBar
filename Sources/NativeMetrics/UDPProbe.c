#include "NativeMetrics.h"
#include <arpa/inet.h>
#include <poll.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

// Query a fixed public name without going through the system DNS cache or falling back to TCP.
// Only a matching reply from the connected resolver counts. -1 is a timeout, -2 a local error.
double tb_dns_rtt(const char *resolver) {
    struct sockaddr_in addr = {.sin_len = sizeof(addr), .sin_family = AF_INET, .sin_port = htons(53)};
    if (inet_pton(AF_INET, resolver, &addr.sin_addr) != 1)
        return -2;
    int fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
    if (fd < 0)
        return -2;
    double result = -2;
    uint8_t request[] = {0,   0,   1,   0,   0,   1, 0,   0,   0,   0, 0, 0, 7, 'e', 'x',
                         'a', 'm', 'p', 'l', 'e', 3, 'c', 'o', 'm', 0, 0, 1, 0, 1};
    arc4random_buf(request, 2);
    if (!connect(fd, (struct sockaddr *)&addr, sizeof(addr))) {
        struct pollfd event = {.fd = fd, .events = POLLIN};
        uint64_t start = clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW);
        if (send(fd, request, sizeof(request), 0) == sizeof(request)) {
            uint8_t response[512];
            int n = poll(&event, 1, 750);
            if (n == 0)
                result = -1;
            else if (n > 0 && recv(fd, response, sizeof(response), 0) >= 12 && (response[2] & 0x80) &&
                     !memcmp(request, response, 2)) {
                result = (clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW) - start) / 1e6;
            }
        }
    }
    close(fd);
    return result;
}
