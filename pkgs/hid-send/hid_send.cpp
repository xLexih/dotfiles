#include <linux/hidraw.h>
#include <sys/ioctl.h>
#include <charconv>
#include <fcntl.h>
#include <unistd.h>
#include <stdio.h>
#include <string.h>

#ifndef HIDIOCSFEATURE
#define HIDIOCSFEATURE(len) _IOC(_IOC_WRITE|_IOC_READ, 'H', 0x06, len)
#endif

int main(int argc, char *argv[]) {
    if (argc != 3) {
        fprintf(stderr, "Usage: %s <device_path> <hex_bytes> (e.g. 00:01:ff)\n", argv[0]);
        return 1;
    }

    unsigned char report[256];
    size_t length = 0;
    const char *field = argv[2];
    const char *end = field + strlen(field);
    for (;;) {
        if (length == sizeof(report)) {
            fprintf(stderr, "Report exceeds %zu bytes.\n", sizeof(report));
            return 1;
        }

        const auto [next, error] = std::from_chars(field, end, report[length], 16);
        if (error != std::errc{} || next - field > 2 || (next != end && *next != ':')) {
            fprintf(stderr, "Invalid byte %zu: expected one or two hex digits.\n", length + 1);
            return 1;
        }
        ++length;
        if (next == end) break;
        field = next + 1;
    }

    const char *device_path = argv[1];
    int fd = open(device_path, O_RDWR);
    if (fd < 0) {
        perror("Unable to open device");
        return 1;
    }

    if (ioctl(fd, HIDIOCSFEATURE(length), report) < 0) {
        perror("ioctl HIDIOCSFEATURE");
        close(fd);
        return 1;
    }

    close(fd);
    printf("Success! Sent %zu bytes to %s\n", length, device_path);
    return 0;
}
