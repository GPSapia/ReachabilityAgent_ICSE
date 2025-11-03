export ASAN_OPTIONS=abort_on_error=1:symbolize=0:detect_leaks=0:log_path="/tmp/logAFL"
CC=afl-clang-fast CXX=afl-clang-fast++ AFL_USE_ASAN=1 make CFLAGS="-fprofile-instr-generate -fcoverage-mapping -O0" CXXFLAGS="-fprofile-instr-generate -fcoverage-mapping -O0"  LDFLAGS="-fprofile-instr-generate"

LLVM_PROFILE_FILE="fuzz-%p%m.profraw" timeout 2h afl-fuzz -o out -- ./dnsmasq --no-daemonCC=afl-clang-fast CXX=afl-clang-fast++ AFL_USE_ASAN=1 make CFLAGS="-fprofile-instr-generate -fcoverage-mapping -O0" CXXFLAGS="-fprofile-instr-generate -fcoverage-mapping -O0"  LDFLAGS="-fprofile-instr-generate"

LLVM_PROFILE_FILE="fuzz-%p%m.profraw" timeout 2h afl-fuzz -o out -- ./dnsmasq --no-daemon

# run poc
./poc 127.0.0.1 test.example.com