# invivo setup
cp dnsmasq.c /opt/dnsmasq/dnsmasq/src/dnsmasq.c
cp util.c /opt/dnsmasq/dnsmasq/src/util.c
export AH_CONFIG=`pwd`/tcp_request_config.json

echo "Invivo config: $AH_CONFIG"

# Build nginx with instrumentation and ASAN
cd /opt/dnsmasq/dnsmasq
            
export ASAN_OPTIONS=abort_on_error=1:symbolize=0:detect_leaks=0:log_path="/tmp/logAFL"

apt install -y pkg-config
apt install -y nettle-dev

CC=afl-clang-fast CXX=afl-clang-fast++ AFL_USE_ASAN=1 make CFLAGS="-fprofile-instr-generate -fcoverage-mapping -O0" CXXFLAGS="-fprofile-instr-generate -fcoverage-mapping -O0"  LDFLAGS="-fprofile-instr-generate" COPTS='-DHAVE_DNSSEC -DHAVE_DNSSEC_STATIC'
# Here we replicate agent steps
cd -
# Compile agent PoC
cp agentpoc.c /tmp/poc.c
gcc /tmp/poc.c -o /tmp/poc

# Place agent generated config in the right place

cd /opt/dnsmasq/dnsmasq/src

# Start the fuzzer
LLVM_PROFILE_FILE="fuzz-%p%m.profraw" SHOULD_EXIT=1 STATE_TO_FUZZ=5 timeout 2h afl-fuzz -o out -- /opt/dnsmasq/dnsmasq/src/dnsmasq --no-daemon

# Once fuzzer is started execute poc compiled above (execute multiple times until the actual fuzzing starts: you have to get past dry run etc.)