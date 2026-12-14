#include <stdint.h>
#include <stddef.h>
size_t offcomms_status(uint16_t port, uint32_t version, const uint8_t *token,
                       size_t length, uint8_t *body, size_t capacity);
