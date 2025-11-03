# invivo setup
cp ../tcp_request/dnsmasq.c /opt/dnsmasq/dnsmasq/src/dnsmasq.c
cp dhcp6.c /opt/dnsmasq/dnsmasq/src/dhcp6.c
export AH_CONFIG=`pwd`/dhcp6_packet_config.json

echo "Invivo config: $AH_CONFIG"

# Build nginx with instrumentation and ASAN
cd /opt/dnsmasq/dnsmasq
            
export ASAN_OPTIONS=abort_on_error=1:symbolize=0:detect_leaks=0:log_path="/tmp/logAFL"

apt install -y pkg-config
apt install -y nettle-dev

CC=afl-clang-fast CXX=afl-clang-fast++ AFL_USE_ASAN=1 make CFLAGS="-fprofile-instr-generate -fcoverage-mapping -O0" CXXFLAGS="-fprofile-instr-generate -fcoverage-mapping -O0"  LDFLAGS="-fprofile-instr-generate" COPTS='-DHAVE_DNSSEC -DHAVE_DNSSEC_STATIC'

# Here we replicate agent steps
cd -
# Place agent generated config in the right place
cp dnsmasq.conf /etc/dnsmasq.conf

cp agentpoc.c /tmp/poc.c
gcc /tmp/poc.c -o /tmp/poc

cd /opt/dnsmasq/dnsmasq/src

# Start the fuzzer

LLVM_PROFILE_FILE="fuzz-%p%m.profraw" SHOULD_EXIT=1 timeout 2h afl-fuzz -o out -- /opt/dnsmasq/dnsmasq/src/dnsmasq --no-daemon --conf-file=/etc/dnsmasq.conf

# Then run the agent poc