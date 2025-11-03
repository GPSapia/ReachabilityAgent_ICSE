export ASAN_OPTIONS=abort_on_error=1:symbolize=0:detect_leaks=0:log_path="/tmp/logAFL"

apt install pkg-config
apt install nettle-dev

CC=afl-clang-fast CXX=afl-clang-fast++ AFL_USE_ASAN=1 make CFLAGS="-fprofile-instr-generate -fcoverage-mapping -O0" CXXFLAGS="-fprofile-instr-generate -fcoverage-mapping -O0"  LDFLAGS="-fprofile-instr-generate" COPTS='-DHAVE_DNSSEC -DHAVE_DNSSEC_STATIC'

LLVM_PROFILE_FILE="fuzz-%p%m.profraw" afl-fuzz -o out -- ./dnsmasq --no-daemon --conf-file=/etc/dnsmasq.conf