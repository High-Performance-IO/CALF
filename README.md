<p align="center">
  <img src="./calf.svg?version=2" alt="CALF - CAPIO Logging Facility" width="720">
</p>

# CALF - CApio Logging Facility

![C++ 17](https://img.shields.io/badge/C%2B%2B-17-blue.svg)
![Python 3.10-3.14](https://img.shields.io/badge/Python-3.10--3.14-blue.svg)

[![C++ tests](https://github.com/High-Performance-IO/CALF/actions/workflows/cpp-tests.yml/badge.svg?branch=main)](https://github.com/High-Performance-IO/CALF/actions/workflows/cpp-tests.yml?query=branch%3Amain)
[![Python tests](https://github.com/High-Performance-IO/CALF/actions/workflows/python-tests.yml/badge.svg?branch=main)](https://github.com/High-Performance-IO/CALF/actions/workflows/python-tests.yml?query=branch%3Amain)

CALF is a structured, header-only C++17 logging library for the
[CAPIO](https://github.com/High-Performance-IO/capio) ecosystem. It records
RAII scopes and events in one of two file formats:

- **Perfetto** is the preferred format. It produces compact, streaming
  `.perfetto-trace` files that open directly in the
  [Perfetto UI](https://ui.perfetto.dev/).
- **JSON** is the dependency-free fallback. It produces readable `.log` files
  containing valid, indented JSON.

CALF provides three logging backends:

- `StlLogger` uses `std::fstream` and is intended for regular C++ processes.
- `SyscallLogger` uses raw Linux syscalls and is intended for syscall
  interceptors or other environments where the STL is unsafe.
- `StdOutLogger` writes human-readable messages to standard output.

`StlLogger` and `SyscallLogger` support both Perfetto and JSON with the same
logging macros. The selected file format is fixed when a target is built.

## Requirements

- C++17 or later
- CMake 3.16 or later
- Linux when using `SyscallLogger`
- Python 3.10 or later when using the Python bindings

## Quick start

Add CALF with `FetchContent`:

```cmake
include(FetchContent)

FetchContent_Declare(
  calf
  GIT_REPOSITORY https://github.com/High-Performance-IO/calf.git
  GIT_TAG <commit-sha> # Pin a commit for reproducible builds.
  GIT_SHALLOW TRUE
)

set(CALF_TESTS OFF CACHE BOOL "" FORCE)
set(CALF_BUILD_PYTHON_BINDINGS OFF CACHE BOOL "" FORCE)
FetchContent_MakeAvailable(calf)

# Enables logging and selects Perfetto when CALF_PROTOBUF=ON.
calf_enable_log(my_server ON)
```

Use the logging macros in C++:

```cpp
#include <calf/StlLogger.h>

void handle_request(int tid, const char *path) {
    START_LOG(tid, "path=%s", path);
    LOG("processing");
} // The scope closes and its end timestamp is recorded here.
```

By default, this writes a Perfetto trace to:

```text
./calf_logs/<hostname>/calf_<pid>.perfetto-trace
```

Open the file in <https://ui.perfetto.dev/>.

## Documentation

- [User guide](https://capio.hpc4ai.it/docs/calf_user.html): formats, logging macros, configuration and Python bindings
- [Developer guide](https://capio.hpc4ai.it/docs/calf_developer.html): tests and source code reference

The pages are in [capio-tools](https://github.com/High-Performance-IO/capio-tools/tree/master/manual/calf).
