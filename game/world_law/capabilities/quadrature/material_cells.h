#pragma once
#include <cstddef>
#include <cstdint>
#include <vector>

namespace matter {
using Bytes = std::vector<uint8_t>;
// Stateless numerical operations on a single owned lot. Record sizes and
// input counts are checked before access. No engine handles or global state.
Bytes evaluate(const uint8_t *old_state, size_t length,
               const uint8_t *command, size_t command_bytes);
}
