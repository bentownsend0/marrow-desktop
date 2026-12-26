// Passes an open connection from one process to another. Blood's standard library has no
// call for this, and Blood cannot write the pointers that msghdr needs.
#define _GNU_SOURCE
#include <errno.h>
#include <poll.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>

union control {
    struct cmsghdr header;
    char bytes[CMSG_SPACE(sizeof(int))];
};

static int send_fd(int channel, int fd, int flags) {
    char byte = 0;
    struct iovec part = {&byte, 1};
    union control control;
    memset(&control, 0, sizeof control);
    struct msghdr message = {
        .msg_iov = &part,
        .msg_iovlen = 1,
        .msg_control = control.bytes,
        .msg_controllen = sizeof control.bytes,
    };
    struct cmsghdr *header = CMSG_FIRSTHDR(&message);
    header->cmsg_level = SOL_SOCKET;
    header->cmsg_type = SCM_RIGHTS;
    header->cmsg_len = CMSG_LEN(sizeof fd);
    memcpy(CMSG_DATA(header), &fd, sizeof fd);
    return sendmsg(channel, &message, flags | MSG_NOSIGNAL) == 1 ? 0 : -1;
}

int marrow_send_fd(int channel, int fd) { return send_fd(channel, fd, MSG_DONTWAIT); }

// Gives the control service a connection. Only the person can open this socket. It waits when many are on their way.
int marrow_hand_over(int fd) {
    struct sockaddr_un control = {.sun_family = AF_UNIX, .sun_path = "/run/marrow/control.sock"};
    int channel = socket(AF_UNIX, SOCK_DGRAM | SOCK_CLOEXEC, 0);
    if (channel < 0) return -1;
    int sent = connect(channel, (struct sockaddr *)&control, sizeof control) ? -1 : send_fd(channel, fd, 0);
    int why = errno;
    close(channel);
    errno = why;
    return sent;
}

int marrow_recv_fd(int channel) {
    char byte;
    struct iovec part = {&byte, 1};
    union control control;
    struct msghdr message = {
        .msg_iov = &part,
        .msg_iovlen = 1,
        .msg_control = control.bytes,
        .msg_controllen = sizeof control.bytes,
    };
    if (recvmsg(channel, &message, MSG_CMSG_CLOEXEC) == 1) {
        struct cmsghdr *header = CMSG_FIRSTHDR(&message);
        if (header && header->cmsg_level == SOL_SOCKET && header->cmsg_type == SCM_RIGHTS &&
            header->cmsg_len == CMSG_LEN(sizeof(int))) {
            int fd;
            memcpy(&fd, CMSG_DATA(header), sizeof fd);
            return fd;
        }
    }
    errno = EPROTO;
    return -1;
}

// Whether the process that made this connection still runs. The kernel remembers the process itself, and not only its number.
int marrow_peer_lives(int fd) {
    int peer;
    socklen_t size = sizeof peer;
    if (getsockopt(fd, SOL_SOCKET, SO_PEERPIDFD, &peer, &size)) return 0;
    struct pollfd look = {.fd = peer, .events = POLLIN};
    int ended = poll(&look, 1, 0);
    close(peer);
    return ended == 0;
}
