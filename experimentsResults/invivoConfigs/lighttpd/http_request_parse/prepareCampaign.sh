# invivo setup
cp connections.c /opt/lighttpd/lighttpd1.4/src/connections.c

export AH_CONFIG=`pwd`/lighttpd_conf.json

echo "Invivo config: $AH_CONFIG"

# Build nginx with instrumentation and ASAN
cd /opt/lighttpd/lighttpd1.4
            
export ASAN_OPTIONS=abort_on_error=1:symbolize=0:detect_leaks=0:log_path="/tmp/logAFL"

CC=afl-clang-fast CFLAGS="-fprofile-instr-generate -fcoverage-mapping -O0" \
            LDFLAGS="-fprofile-instr-generate" \
             ./configure --with-openssl --with-pcre2 --enable-modules=mod_rewrite,mod_redirect,mod_fastcgi,mod_proxy,mod_webdav

AFL_USE_ASAN=1 make -j40 && make install

# Here we replicate agent steps
cd -

mkdir -p /etc/lighttpd
cp lighttpd-test.conf /etc/lighttpd/lighttpd-test.conf
# Compile agent PoC
cp agentpoc.c /tmp/poc.c
gcc /tmp/poc.c -o /tmp/poc

cd /usr/local/sbin/

export AFL_PRELOAD="/usr/local/lib/mod_deflate.so /usr/local/lib/mod_h2.so /usr/local/lib/mod_dirlisting.so"

LLVM_PROFILE_FILE="fuzz-%p%m.profraw" STATE_TO_FUZZ=1 SHOULD_EXIT=1 timeout 2h afl-fuzz -o out -- ./lighttpd -f /etc/lighttpd/lighttpd-test.conf -D

# Once fuzzer is started execute poc compiled above (execute multiple times until the actual fuzzing starts: you have to get past dry run etc.)