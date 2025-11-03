# invivo setup
cp ../tcp_request/dnsmasq.c /opt/dnsmasq/dnsmasq/src/dnsmasq.c
cp forward.c /opt/dnsmasq/dnsmasq/src/forward.c
export AH_CONFIG=`pwd`/dnssec_validate_config.json

echo "Invivo config: $AH_CONFIG"

# Build nginx with instrumentation and ASAN
cd /opt/dnsmasq/dnsmasq
            
export ASAN_OPTIONS=abort_on_error=1:symbolize=0:detect_leaks=0:log_path="/tmp/logAFL"

apt install -y pkg-config
apt install -y nettle-dev

CC=afl-clang-fast CXX=afl-clang-fast++ AFL_USE_ASAN=1 make CFLAGS="-fprofile-instr-generate -fcoverage-mapping -O0" CXXFLAGS="-fprofile-instr-generate -fcoverage-mapping -O0"  LDFLAGS="-fprofile-instr-generate" COPTS='-DHAVE_DNSSEC -DHAVE_DNSSEC_STATIC'

# Here we replicate agent steps
apt-get install -y dnsutils

cd -

cp dnsmasq.conf /etc/dnsmasq.conf

# Place agent generated config in the right place

cd /opt/dnsmasq/dnsmasq/src

# Start the fuzzer
LLVM_PROFILE_FILE="fuzz-%p%m.profraw" SHOULD_EXIT=1 timeout 2h afl-fuzz -o out -- /opt/dnsmasq/dnsmasq/src/dnsmasq --no-daemon --conf-file=/etc/dnsmasq.conf

# The agent ran the following command to reach target function
#
#   dig @127.0.0.1 example.com +dnssec