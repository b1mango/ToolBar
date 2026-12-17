#include "NativeMetrics.h"
#include <Security/Security.h>
#include <bsm/audit.h>
#include <errno.h>
#include <fcntl.h>
#include <libproc.h>
#include <poll.h>
#include <stdlib.h>
#include <string.h>
#include <sys/file.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/un.h>
#include <unistd.h>

static const struct sockaddr_un addr = {.sun_len = sizeof(struct sockaddr_un),
                                        .sun_family = AF_UNIX,
                                        .sun_path = "/var/run/cc.b1mango.toolbar.sock"};

int tb_uu_pids(int *out, int capacity) {
    int size = proc_listallpids(NULL, 0) + 256, n = 0;
    if (size <= 256)
        return -1;
    pid_t *ids = calloc(size, sizeof(pid_t));
    if (!ids)
        return -1;
    int count = proc_listallpids(ids, size * sizeof(pid_t));
    if (count <= 0 || count >= size) {
        free(ids);
        return -1;
    }
    const char *paths[] = {"/Contents/MacOS/UURemote", "/Contents/MacOS/UURemoteService",
                           "/Contents/MacOS/UURemoteDaemon", "/Contents/Helpers/UURemoteServer",
                           "/Contents/XPCServices/UURemoteHelper.xpc/Contents/MacOS/UURemoteHelper"};
    for (int i = 0; i < count; i++) {
        char name[128] = {0}, path[PROC_PIDPATHINFO_MAXSIZE] = {0};
        if (ids[i] <= 0 || proc_name(ids[i], name, sizeof(name)) <= 0 || strncmp(name, "UURemote", 8))
            continue;
        if (proc_pidpath(ids[i], path, sizeof(path)) <= 0) {
            free(ids);
            return -1;
        }
        char *base = strstr(path, "/UURemote.app/");
        if (!base)
            continue;
        base += strlen("/UURemote.app");
        for (size_t j = 0; j < sizeof(paths) / sizeof(paths[0]); j++)
            if (!strcmp(base, paths[j])) {
                if (n == capacity) {
                    free(ids);
                    return -1;
                }
                out[n++] = ids[i];
                break;
            }
    }
    free(ids);
    return n;
}
static void options(int fd, int ms) {
    int one = 1;
    struct timeval tv = {.tv_sec = ms / 1000, .tv_usec = (ms % 1000) * 1000};
    fcntl(fd, F_SETFD, FD_CLOEXEC);
    setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof(one));
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
    setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof(tv));
}
int tb_control_listen(uid_t owner) {
    // Retain the lock for the entire daemon lifetime, including socket and lease cleanup.
    int lockfd = open("/var/run/cc.b1mango.toolbar.lock", O_CREAT | O_RDWR | O_NOFOLLOW | O_CLOEXEC, 0600);
    if (lockfd < 0 || flock(lockfd, LOCK_EX | LOCK_NB) < 0) {
        if (lockfd >= 0)
            close(lockfd);
        return -1;
    }
    int fd = socket(AF_UNIX, SOCK_STREAM, 0);
    if (fd < 0)
        return -1;
    fcntl(fd, F_SETFD, FD_CLOEXEC);
    umask(0077);
    struct stat st;
    if (lstat(addr.sun_path, &st) == 0) {
        if (!S_ISSOCK(st.st_mode) || unlink(addr.sun_path)) {
            close(fd);
            return -1;
        }
    }
    if (bind(fd, (const struct sockaddr *)&addr, sizeof(addr)) || chmod(addr.sun_path, 0600) ||
        chown(addr.sun_path, owner, 0) || listen(fd, 8)) {
        close(fd);
        return -1;
    }
    return fd;
}
// The install pins the ad-hoc signature of the client. Use its audit token to avoid PID reuse.
static int authentic(int fd, uid_t owner, const char *hash) {
    uid_t uid;
    gid_t group;
    audit_token_t token;
    socklen_t len = sizeof(token);
    if (getpeereid(fd, &uid, &group) || uid != owner ||
        getsockopt(fd, SOL_LOCAL, LOCAL_PEERTOKEN, &token, &len) || len != sizeof(token))
        return 0;
    CFDataRef data = CFDataCreate(NULL, (UInt8 *)&token, sizeof(token));
    const void *keys[] = {kSecGuestAttributeAudit}, *values[] = {data};
    CFDictionaryRef info = CFDictionaryCreate(NULL, keys, values, 1, &kCFTypeDictionaryKeyCallBacks,
                                              &kCFTypeDictionaryValueCallBacks);
    SecCodeRef code = NULL;
    SecRequirementRef req = NULL;
    CFStringRef formula = CFStringCreateWithFormat(NULL, NULL, CFSTR("cdhash H\"%s\""), hash);
    int ok = SecCodeCopyGuestWithAttributes(NULL, info, kSecCSDefaultFlags, &code) == errSecSuccess &&
             SecRequirementCreateWithString(formula, kSecCSDefaultFlags, &req) == errSecSuccess &&
             SecCodeCheckValidity(code, kSecCSDefaultFlags, req) == errSecSuccess;
    if (req)
        CFRelease(req);
    if (code)
        CFRelease(code);
    CFRelease(formula);
    CFRelease(info);
    CFRelease(data);
    return ok;
}
void tb_control_reply(int fd, const char *reply) {
    send(fd, reply, strlen(reply), 0);
    close(fd);
}
int tb_control_read(int server, uid_t owner, const char *hash, int *client) {
    *client = -1;
    int fd = accept(server, NULL, NULL);
    if (fd < 0)
        return -1;
    options(fd, 150);
    int32_t rate = 0;
    if (recv(fd, &rate, sizeof(rate), MSG_WAITALL) != sizeof(rate)) {
        close(fd);
        return -1;
    }
    if (!authentic(fd, owner, hash)) {
        tb_control_reply(fd, "update");
        return -1;
    }
    *client = fd;
    return rate;
}
int tb_exchange(int rate, char *reply, int count) {
    int fd = socket(AF_UNIX, SOCK_STREAM, 0);
    if (fd < 0)
        return 0;
    options(fd, 2700);
    uid_t uid;
    gid_t group;
    int n = 0;
    if (connect(fd, (const struct sockaddr *)&addr, sizeof(addr)) == 0 && getpeereid(fd, &uid, &group) == 0 &&
        uid == 0 && send(fd, &rate, sizeof(rate), 0) == sizeof(rate)) {
        n = (int)recv(fd, reply, count - 1, 0);
        if (n > 0)
            reply[n] = 0;
    }
    close(fd);
    return n > 0;
}
