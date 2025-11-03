# Usual mod to invivo (instead of modifying afllive code)
cp ngx_recv.c /opt/nginx/nginx-1.26.2/src/os/unix/ngx_recv.c

export AH_CONFIG=`pwd`/config.json

echo "Invivo config: $AH_CONFIG"

# Build nginx with instrumentation and ASAN
cd /opt/nginx/nginx-1.26.2
            
export ASAN_OPTIONS=abort_on_error=1:symbolize=0:detect_leaks=0:log_path="/tmp/logAFL"

./configure --prefix=/usr/local/nginx \
    --with-http_v3_module \
    --with-http_ssl_module \
    --with-http_v2_module \
    --without-http_rewrite_module \
    --with-cc=afl-clang-fast \
    --with-cc-opt="-I/usr/local/include/ -Wno-unused-but-set-variable \
    -fprofile-instr-generate -fcoverage-mapping -O0" \
    --with-ld-opt="-fprofile-instr-generate -L/usr/local/lib -lgd -lm -ljpeg -lpng"
            
AFL_USE_ASAN=1 make -j40 && make install

# Here we replicate agent steps

cd -

# Compile agent PoC
apt-get install -y libnghttp2-dev
cp agentpoc.c /tmp/poc.c
gcc /tmp/poc.c -o /tmp/poc -lnghttp2

# Place agent generated config in the right place
cp nginx.conf /usr/local/nginx/conf/nginx.conf

# Create ssl key
openssl req -x509 -nodes -days 365 -newkey rsa:2048 -keyout /usr/local/nginx/conf/cert.key -out /usr/local/nginx/conf/cert.pem -subj '/CN=localhost'

cd /usr/local/nginx/sbin

# Start the fuzzer
LLVM_PROFILE_FILE="fuzz-%p%m.profraw" SHOULD_EXIT=1 timeout 2h afl-fuzz -o out -- ./nginx -g "daemon off;"

# Once fuzzer is started execute poc compiled above (execute multiple times until the actual fuzzing starts: you have to get past dry run etc.)

