#include <iostream>
#include <fstream>
#include <mutex>
#include <sys/stat.h>
#include <cstring>

std::mutex log_mutex;

class LibraryInitializer {
public:
    LibraryInitializer() {
        chmod("/tmp/cmp_coverage.log", S_IRUSR | S_IWUSR | S_IRGRP | S_IWGRP | S_IROTH | S_IWOTH);
    }
};

LibraryInitializer libraryInitializer;


/*
    To build this:

        clang++ -c -o cmp_callback.o cmp_callback.cpp -O2 -fPIC
        ar cr libcmp_callback.a cmp_callback.o

*/

//extern "C" void __sanitizer_cov_trace_pc() {}
//extern "C" void __sanitizer_cov_trace_div4(uint32_t Val) {}
//extern "C" void __sanitizer_cov_trace_div8(uint64_t Val) {}
//extern "C" void __sanitizer_cov_trace_gep(uintptr_t Idx) {}
//
//extern "C" void __sanitizer_cov_load1(uint8_t *addr) {}
//extern "C" void __sanitizer_cov_load2(uint16_t *addr) {}
//extern "C" void __sanitizer_cov_load4(uint32_t *addr) {}
//extern "C" void __sanitizer_cov_load8(uint64_t *addr) {}
//extern "C" void __sanitizer_cov_load16(__int128 *addr) {}
//
//extern "C" void __sanitizer_cov_store1(uint8_t *addr) {}
//extern "C" void __sanitizer_cov_store2(uint16_t *addr) {}
//extern "C" void __sanitizer_cov_store4(uint32_t *addr) {}
//extern "C" void __sanitizer_cov_store8(uint64_t *addr) {}
//extern "C" void __sanitizer_cov_store16(__int128 *addr) {}



// Hook for 64-bit comparisons
extern "C" void __sanitizer_cov_trace_cmp8(uint64_t Arg1, uint64_t Arg2) {
    std::lock_guard<std::mutex> guard(log_mutex);
    
    std::ofstream cmp_log("/tmp/cmp_coverage.log", std::ios::out | std::ios::app);

    if (!cmp_log.is_open())
    {
        // std::cerr << "Error opening file " << std::strerror(errno) << "\n";
        return;
    }
    
    cmp_log << "CMP8: " << Arg1 << " vs " << Arg2 << "\t" << __builtin_return_address(0) << std::endl << std::flush;
}

// Hook for 32-bit comparisons
extern "C" void __sanitizer_cov_trace_cmp4(uint32_t Arg1, uint32_t Arg2) {
    std::lock_guard<std::mutex> guard(log_mutex);

    std::ofstream cmp_log("/tmp/cmp_coverage.log", std::ios::out | std::ios::app);

    if (!cmp_log.is_open())
    {
        // std::cerr << "Error opening file " << std::strerror(errno) << "\n";
        return;
    }

    cmp_log << "CMP4: " << Arg1 << " vs " << Arg2 << "\t" << __builtin_return_address(0) << std::endl << std::flush;
}

// Hook for 16-bit comparisons
extern "C" void __sanitizer_cov_trace_cmp2(uint16_t Arg1, uint16_t Arg2) {
    std::lock_guard<std::mutex> guard(log_mutex);

    std::ofstream cmp_log("/tmp/cmp_coverage.log", std::ios::out | std::ios::app);

    if (!cmp_log.is_open())
    {
        // std::cerr << "Error opening file " << std::strerror(errno) << "\n";
        return;
    }

    cmp_log << "CMP2: " << Arg1 << " vs " << Arg2 << "\t" << __builtin_return_address(0) << std::endl << std::flush;
}

// Hook for 8-bit comparisons
extern "C" void __sanitizer_cov_trace_cmp1(uint8_t Arg1, uint8_t Arg2) {
    std::lock_guard<std::mutex> guard(log_mutex);

    std::ofstream cmp_log("/tmp/cmp_coverage.log", std::ios::out | std::ios::app);

    if (!cmp_log.is_open())
    {
        // std::cerr << "Error opening file " << std::strerror(errno) << "\n";
        return;
    }

    cmp_log << "CMP1: " << (int)Arg1 << " vs " << (int)Arg2 << std::endl << std::flush;
}

// Hook for 64-bit comparisons
extern "C" void __sanitizer_cov_trace_const_cmp8(uint64_t Arg1, uint64_t Arg2) {
    std::lock_guard<std::mutex> guard(log_mutex);

    std::ofstream cmp_log("/tmp/cmp_coverage.log", std::ios::out | std::ios::app);

    if (!cmp_log.is_open())
    {
        // std::cerr << "Error opening file " << std::strerror(errno) << "\n";
        return;
    }

    cmp_log << "CMP8: " << Arg1 << " vs " << Arg2 << "\t" << __builtin_return_address(0) << std::endl << std::flush;
}

// Hook for 32-bit comparisons
extern "C" void __sanitizer_cov_trace_const_cmp4(uint32_t Arg1, uint32_t Arg2) {
    std::lock_guard<std::mutex> guard(log_mutex);

    std::ofstream cmp_log("/tmp/cmp_coverage.log", std::ios::out | std::ios::app);

    if (!cmp_log.is_open())
    {
        // std::cerr << "Error opening file " << std::strerror(errno) << "\n";
        return;
    }

    cmp_log << "CMP4: " << Arg1 << " vs " << Arg2 << "\t" << __builtin_return_address(0) << std::endl << std::flush;
}

// Hook for 16-bit comparisons
extern "C" void __sanitizer_cov_trace_const_cmp2(uint16_t Arg1, uint16_t Arg2) {
    std::lock_guard<std::mutex> guard(log_mutex);

    std::ofstream cmp_log("/tmp/cmp_coverage.log", std::ios::out | std::ios::app);

    if (!cmp_log.is_open())
    {
        // std::cerr << "Error opening file " << std::strerror(errno) << "\n";
        return;
    }

    cmp_log << "CMP2: " << Arg1 << " vs " << Arg2 << "\t" << __builtin_return_address(0) << std::endl << std::flush;
}

// Hook for 8-bit comparisons
extern "C" void __sanitizer_cov_trace_const_cmp1(uint8_t Arg1, uint8_t Arg2) {
    std::lock_guard<std::mutex> guard(log_mutex);

    std::ofstream cmp_log("/tmp/cmp_coverage.log", std::ios::out | std::ios::app);

    if (!cmp_log.is_open())
    {
        // std::cerr << "Error opening file " << std::strerror(errno) << "\n";
        return;
    }

    cmp_log << "CMP1: " << (int)Arg1 << " vs " << (int)Arg2 << "\t" << __builtin_return_address(0) << std::endl << std::flush;
}

extern "C" void __sanitizer_cov_trace_switch(uint64_t Val, uint64_t *Cases) {
    return;
}

// Flush log at program exit
__attribute__((destructor))
void cleanup() {
    // cmp_log.close();
}
