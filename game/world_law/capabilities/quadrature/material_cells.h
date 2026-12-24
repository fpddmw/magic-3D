#pragma once
#include <cstddef>
#include <cstdint>
#include <vector>

namespace matter {
using Bytes = std::vector<uint8_t>;
// Each owner gets a committed state and an isolated proposal. No
// process-wide handle table. A failed validation leaves the owner intact.
struct Resident;
Resident* create();
void destroy(Resident*);
Bytes together(const std::vector<Resident*>&,const uint8_t* command,size_t bytes);
Bytes transact(Resident&,const uint8_t *arg, size_t length,
               const uint8_t *command, size_t command_bytes);
// Stateless numerical operations on a single owned lot. Record sizes and
// input counts are checked before access. No engine handles or global state.
Bytes evaluate(const uint8_t *old_state, size_t length,
               const uint8_t *command, size_t command_bytes);
}
