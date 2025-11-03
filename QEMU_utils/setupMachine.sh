if [ -z $1 ]; then
    echo "Usage :$0 {nginx|janus|proftpd|dnsmasq}"
    exit 1
fi

apt install -y bear

cd /opt

mv injectKCOVInitializer.h /tmp
mv processCoverage.py /tmp
mv emptyLogFile.h /tmp
mv processUserspaceCoverage.py /tmp
mv gdbRetrieveBaseAddress.py /tmp

# In this case, we need to setup invivo fuzzing
if [[ "$2" != *_targets ]]; then
    update-alternatives --install /usr/bin/clang clang /usr/bin/clang-14 100
    update-alternatives --install /usr/bin/clang++ clang++ /usr/bin/clang++-14 100
    cd /opt/afllive/afllive_mod
    apt install libboost-all-dev -y
    cd aflplusplus
    export LLVM_CONFIG=llvm-config-14
    make all && make install
    cd ..
    for component in libgen instrumentation
    do
        cd $component
        make
        cd ..
    done
else
    update-alternatives --install /usr/bin/clang clang /usr/bin/clang-18 100
    update-alternatives --install /usr/bin/clang++ clang++ /usr/bin/clang++-18 100

    cd /opt/libTooling/codeBrowser
    make
fi

cd /opt/

case "$1" in
    nginx)
        mkdir nginx
        cd nginx

        wget https://nginx.org/download/nginx-1.26.2.tar.gz

        tar -xzvf nginx-1.26.2.tar.gz

        cd nginx-1.26.2

        # This is the case where we need to setup the machine to run the agent
        if [[ "$2" == *_targets ]]; then

            # for cmp coverage
            echo "export ASAN_OPTIONS=coverage=1:detect_leaks=0:redzone=64" >> /etc/profile
            
            apt install autoconf automake libtool pkg-config m4 libjpeg-dev libpng-dev -y

            # To fuzz image library
            cd /opt/nginx
            git clone https://github.com/libgd/libgd.git
            cd libgd

            ./bootstrap.sh
            ./configure --disable-shared --enable-static --prefix=/usr/local
            make && make install

            cd /opt/nginx/nginx-1.26.2

            # To fuzz the GD image library you use "--with-http_image_filter_module"
            ./configure --prefix=/usr/local/nginx \
                        --with-http_v3_module \
                        --with-http_ssl_module \
                        --with-http_v2_module \
                        --with-http_gzip_static_module \
                        --without-http_rewrite_module \
                        --with-http_image_filter_module \
                        --with-cc=clang \
                        --with-cpp=clang++ \
                        --with-cc-opt="-I/usr/local/include/ -fno-inline -fsanitize=address -fsanitize-coverage=trace-pc-guard,trace-cmp -g3" \
                        --with-ld-opt="-fsanitize=address -L/opt/sanitizerCallbacks -lcmp_callback -Wl,--no-whole-archive -L/usr/local/lib -lgd -lm -ljpeg -lpng"

            # Fix objtool issues for nginx
            sed -i '/^LINK =/s/.*/LINK = $(CPP)/' objs/Makefile
            sed -i '\|-fsanitize=address -L/opt/sanitizerCallbacks|c\-fsanitize=address -L/opt/sanitizerCallbacks -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive -lcrypt -lssl -lcrypto -lgd -lm -ljpeg -lpng -lz \\' objs/Makefile

            bear -- make -j30
            make install

        # If instead we need to setup the machine for an invivo fuzzing session
        else

            # First, build GD as a static library
            apt install autoconf automake libtool pkg-config m4 libjpeg-dev libpng-dev -y
            cd /opt/nginx

            git clone https://github.com/libgd/libgd.git
            cd libgd
            ./bootstrap.sh

            export CC=afl-clang-fast
            export CXX=afl-clang-fast++
            
            ./configure --disable-shared --enable-static --prefix=/usr/local

            make
            make install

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

            # From now on, do things manually (including mods to nginx); then I will automate those steps as well
        fi

        if [ $2 == "invivo_targets" ]; then

            cd /opt/libTooling/codeBrowser
            make

            ./codeBrowser -p /opt/nginx/nginx-1.26.2/
        fi
        # Start with /usr/local/nginx/sbin/nginx > /tmp/stdout.txt 2> /tmp/stderr.txt
        # For gdb mode
        #       gdbserver 0.0.0.0:1234 --attach [pid of worker process]
        ;;
    mosquitto)
        mkdir mosquitto
        cd mosquitto

        wget https://mosquitto.org/files/source/mosquitto-2.0.22.tar.gz

        tar -xzvf mosquitto-2.0.22.tar.gz

        cd mosquitto-2.0.22/src

        apt-get install libcjson-dev -y

        if [[ "$2" == *_targets ]]; then
            CC=clang CXX=clang++ CFLAGS="-fsanitize=address -fno-inline -fsanitize-coverage=trace-pc-guard,trace-cmp -g3 -lstdc++" LDFLAGS="-fsanitize=address \
            -L/opt/sanitizerCallbacks -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive -lstdc++" bear -- make -j30

            make install

            # Index code
            cd /opt/libTooling/codeBrowser
            make

            ./codeBrowser -p /opt/mosquitto/mosquitto-2.0.22/src
        else
            cd ..
            # export AH_CONFIG=`pwd`/config.json

            export ASAN_OPTIONS=verbosity=0:abort_on_error=1:symbolize=0:detect_leaks=1:log_path="/tmp/logAFL"
            cd mosquitto-2.0.22/src

            CC=afl-clang-fast CXX=afl-clang-fast++ CFLAGS="-fprofile-instr-generate -fcoverage-mapping -O0 -fsanitize=address -g" LDFLAGS="-fsanitize=address -fprofile-instr-generate" make -j50

            make install
        fi
        ;;
    lighttpd)
        mkdir lighttpd
        cd lighttpd

        git clone https://github.com/lighttpd/lighttpd1.4.git
        apt install autoconf automake libtool pkg-config m4 libjpeg-dev libpng-dev libpcre2-dev -y

        cd lighttpd1.4/
        ./autogen.sh

        if [[ "$2" == *_targets ]]; then

            

            CC=clang CFLAGS="-fsanitize=address -fno-inline -fsanitize-coverage=trace-pc-guard,trace-cmp -g3 -lstdc++" \
            LDFLAGS="-fsanitize=address -L/opt/sanitizerCallbacks -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive -lstdc++" \
             ./configure --with-openssl --with-pcre2 --enable-modules=mod_rewrite,mod_redirect,mod_fastcgi,mod_proxy,mod_webdav


            bear --  make
            
            cd src

            # Fix libtool mess
            clang -fsanitize=address -fno-inline -fsanitize-coverage=trace-pc-guard,trace-cmp -g3 -pipe -Wall -W -Wshadow -pedantic -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive -o t/test_configfile t/test_configfile.o buffer.o array.o data_config.o http_header.o http_kv.o log.o fdlog.o sock_addr.o ck.o  -lstdc++ -L/opt/sanitizerCallbacks -lcmp_callback -lpcre2-8
            clang -fsanitize=address -fno-inline -fsanitize-coverage=trace-pc-guard,trace-cmp -g3 -pipe -Wall -W -Wshadow -pedantic -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive -o t/test_common t/test_common.o t/test_array.o t/test_base64.o t/test_buffer.o t/test_burl.o t/test_http_header.o t/test_http_kv.o t/test_http_range.o t/test_keyvalue.o t/test_request.o log.o fdlog.o sock_addr.o ck.o -L/opt/sanitizerCallbacks  -lstdc++ -lpcre2-8
            clang -fsanitize=address -fno-inline -fsanitize-coverage=trace-pc-guard,trace-cmp -g3 -pipe -Wall -W -Wshadow -pedantic -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive -o lighttpd-angel lighttpd-angel.o  -lstdc++ -L/opt/sanitizerCallbacks
            clang -fsanitize=address -fno-inline -fsanitize-coverage=trace-pc-guard,trace-cmp -g3 -pipe -Wall -W -Wshadow -pedantic -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive -o t/test_mod t_test_mod-base64.o t_test_mod-buffer.o t_test_mod-burl.o t_test_mod-log.o t_test_mod-http_header.o t_test_mod-http_kv.o t_test_mod-keyvalue.o t_test_mod-chunk.o t_test_mod-http_chunk.o t_test_mod-fdevent.o t_test_mod-fdevent_fdnode.o t_test_mod-gw_backend.o t_test_mod-stat_cache.o t_test_mod-http_etag.o t_test_mod-array.o t_test_mod-algo_md5.o t_test_mod-algo_sha1.o t_test_mod-algo_splaytree.o t_test_mod-configfile-glue.o t_test_mod-http-header-glue.o t_test_mod-http_cgi.o t_test_mod-http_date.o t_test_mod-plugin.o t_test_mod-reqpool.o t_test_mod-request.o t_test_mod-sock_addr.o t_test_mod-rand.o t_test_mod-fdlog_maint.o t_test_mod-fdlog.o t_test_mod-sys-setjmp.o t_test_mod-ck.o t_test_mod-fdevent_win32.o t_test_mod-fs_win32.o t/test_mod-test_mod.o t/test_mod-test_mod_access.o t/test_mod-test_mod_alias.o t/test_mod-test_mod_evhost.o t/test_mod-test_mod_expire.o t/test_mod-test_mod_indexfile.o t/test_mod-test_mod_simple_vhost.o t/test_mod-test_mod_ssi.o t/test_mod-test_mod_staticfile.o t/test_mod-test_mod_userdir.o  -lstdc++ -L/opt/sanitizerCallbacks -lpcre2-8 -lcrypto
            clang -shared  -fPIC -DPIC  .libs/mod_sockproxy.o   -lstdc++ -L/opt/sanitizerCallbacks   -fsanitize=address -g3 -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive   -Wl,-soname -Wl,mod_sockproxy.so -o .libs/mod_sockproxy.so
            clang -shared  -fPIC -DPIC  .libs/mod_userdir.o   -lstdc++ -L/opt/sanitizerCallbacks   -fsanitize=address -g3 -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive   -Wl,-soname -Wl,mod_userdir.so -o .libs/mod_userdir.so
            clang -shared  -fPIC -DPIC  .libs/mod_vhostdb.o .libs/mod_vhostdb_api.o   -lstdc++ -L/opt/sanitizerCallbacks  -fsanitize=address -g3 -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive   -Wl,-soname -Wl,mod_vhostdb.so -o .libs/mod_vhostdb.so
            clang -shared  -fPIC -DPIC  .libs/mod_rrdtool.o   -lstdc++ -L/opt/sanitizerCallbacks -fsanitize=address -g3 -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive   -Wl,-soname -Wl,mod_rrdtool.so -o .libs/mod_rrdtool.so
            clang -shared  -fPIC -DPIC  .libs/mod_ajp13.o   -lstdc++ -L/opt/sanitizerCallbacks -fsanitize=address -g3 -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive   -Wl,-soname -Wl,mod_ajp13.so -o .libs/mod_ajp13.so
            clang -shared  -fPIC -DPIC  .libs/mod_status.o   -lstdc++ -L/opt/sanitizerCallbacks   -fsanitize=address -g3 -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive   -Wl,-soname -Wl,mod_status.so -o .libs/mod_status.so
            clang -shared  -fPIC -DPIC  .libs/mod_proxy.o   -lstdc++ -L/opt/sanitizerCallbacks -fsanitize=address -g3 -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive   -Wl,-soname -Wl,mod_proxy.so -o .libs/mod_proxy.so
            clang -shared  -fPIC -DPIC  .libs/mod_cgi.o   -lstdc++ -L/opt/sanitizerCallbacks  -fsanitize=address -g3 -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive   -Wl,-soname -Wl,mod_cgi.so -o .libs/mod_cgi.so
            clang -shared  -fPIC -DPIC  .libs/mod_deflate.o   -lstdc++ -L/opt/sanitizerCallbacks -lz  -fsanitize=address -g3 -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive   -Wl,-soname -Wl,mod_deflate.so -o .libs/mod_deflate.so
            clang -shared  -fPIC -DPIC  .libs/mod_dirlisting.o   -lstdc++ -L/opt/sanitizerCallbacks   -fsanitize=address -g3 -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive   -Wl,-soname -Wl,mod_dirlisting.so -o .libs/mod_dirlisting.so
            clang -shared  -fPIC -DPIC  .libs/mod_accesslog.o   -lstdc++ -L/opt/sanitizerCallbacks   -fsanitize=address -g3 -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive   -Wl,-soname -Wl,mod_accesslog.so -o .libs/mod_accesslog.so
            clang -shared  -fPIC -DPIC  .libs/mod_extforward.o   -lstdc++ -L/opt/sanitizerCallbacks   -fsanitize=address -g3 -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive   -Wl,-soname -Wl,mod_extforward.so -o .libs/mod_extforward.so
            clang -shared  -fPIC -DPIC  .libs/mod_authn_file.o   -lstdc++ -L/opt/sanitizerCallbacks  -lcrypt -lcrypto  -fsanitize=address -g3 -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive   -Wl,-soname -Wl,mod_authn_file.so -o .libs/mod_authn_file.so
            clang -shared  -fPIC -DPIC  .libs/mod_ssi.o   -lstdc++ -L/opt/sanitizerCallbacks   -fsanitize=address -g3 -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive   -Wl,-soname -Wl,mod_ssi.so -o .libs/mod_ssi.so
            clang -fsanitize=address -fno-inline -fsanitize-coverage=trace-pc-guard,trace-cmp -g3 -pipe -Wall -W -Wshadow -pedantic -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive -o lighttpd lighttpd-server.o lighttpd-response.o lighttpd-connections.o lighttpd-h1.o lighttpd-sock_addr_cache.o lighttpd-network.o lighttpd-network_write.o lighttpd-fdevent_impl.o lighttpd-http_range.o lighttpd-data_config.o lighttpd-configfile.o lighttpd-configparser.o lighttpd-mod_rewrite.o lighttpd-mod_redirect.o lighttpd-mod_access.o lighttpd-mod_alias.o lighttpd-mod_indexfile.o lighttpd-mod_staticfile.o lighttpd-mod_setenv.o lighttpd-mod_expire.o lighttpd-mod_simple_vhost.o lighttpd-mod_evhost.o lighttpd-mod_fastcgi.o lighttpd-mod_scgi.o lighttpd-base64.o lighttpd-buffer.o lighttpd-burl.o lighttpd-log.o lighttpd-http_header.o lighttpd-http_kv.o lighttpd-keyvalue.o lighttpd-chunk.o lighttpd-http_chunk.o lighttpd-fdevent.o lighttpd-fdevent_fdnode.o lighttpd-gw_backend.o lighttpd-stat_cache.o lighttpd-http_etag.o lighttpd-array.o lighttpd-algo_md5.o lighttpd-algo_sha1.o lighttpd-algo_splaytree.o lighttpd-configfile-glue.o lighttpd-http-header-glue.o lighttpd-http_cgi.o lighttpd-http_date.o lighttpd-plugin.o lighttpd-reqpool.o lighttpd-request.o lighttpd-sock_addr.o lighttpd-rand.o lighttpd-fdlog_maint.o lighttpd-fdlog.o lighttpd-sys-setjmp.o lighttpd-ck.o lighttpd-fdevent_win32.o lighttpd-fs_win32.o -Wl,--export-dynamic  -lstdc++ -L/opt/sanitizerCallbacks -lpcre2-8 -lcrypto
            clang -shared  -fPIC -DPIC  .libs/mod_auth.o .libs/mod_auth_api.o   -lstdc++ -L/opt/sanitizerCallbacks  -lcrypto  -fsanitize=address -g3 -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive   -Wl,-soname -Wl,mod_auth.so -o .libs/mod_auth.so
            clang -shared  -fPIC -DPIC  .libs/h2.o ls-hpack/.libs/lshpack.o .libs/algo_xxhash.o   -lstdc++ -L/opt/sanitizerCallbacks  -fsanitize=address -g3 -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive   -Wl,-soname -Wl,mod_h2.so -o .libs/mod_h2.so
            clang -shared  -fPIC -DPIC  .libs/mod_webdav_la-mod_webdav.o   -lstdc++ -L/opt/sanitizerCallbacks   -fsanitize=address -g3 -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive   -Wl,-soname -Wl,mod_webdav.so -o .libs/mod_webdav.so
            clang -shared  -fPIC -DPIC  .libs/mod_wstunnel.o   -lstdc++ -L/opt/sanitizerCallbacks  -lcrypto  -fsanitize=address -g3 -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive   -Wl,-soname -Wl,mod_wstunnel.so -o .libs/mod_wstunnel.so
            clang -shared  -fPIC -DPIC  .libs/mod_openssl_la-mod_openssl.o   -lstdc++ -L/opt/sanitizerCallbacks  -lssl -lcrypto  -fsanitize=address -g3 -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive   -Wl,-soname -Wl,mod_openssl.so -o .libs/mod_openssl.so
            cd ..

            make install

            # Start with
            #
            #   /usr/local/sbin/lighttpd -f /etc/lighttpd/lighttpd.conf > /tmp/stdout.txt 2> /tmp/stderr.txt
        else
            # First copy it
            cd ..
            # export AH_CONFIG=`pwd`/config.json

            export ASAN_OPTIONS=abort_on_error=1:symbolize=0:detect_leaks=0:log_path="/tmp/logAFL"
            cd lighttpd1.4/

            CC=afl-clang-fast CFLAGS="-fprofile-instr-generate -fcoverage-mapping -O0" \
            LDFLAGS="-fprofile-instr-generate" \
             ./configure --with-openssl --with-pcre2 --enable-modules=mod_rewrite,mod_redirect,mod_fastcgi,mod_proxy,mod_webdav

            AFL_USE_ASAN=1 make -j40 && make install
        fi


        ;;
    janus)
        mkdir Janus
        cd Janus

        apt install libmicrohttpd-dev libjansson-dev \
        libssl-dev libsofia-sip-ua-dev libglib2.0-dev \
        libopus-dev libogg-dev libcurl4-openssl-dev liblua5.3-dev \
        libconfig-dev pkg-config libtool automake -y

        git clone https://github.com/meetecho/janus-gateway.git

        apt install meson -y

        apt-get install ninja-build

        git clone https://gitlab.freedesktop.org/libnice/libnice && cd libnice

        meson --prefix=/usr build && ninja -C build && ninja -C build install

        cd ..

        wget https://github.com/cisco/libsrtp/archive/v2.2.0.tar.gz
        tar -xzvf v2.2.0.tar.gz
        cd libsrtp-2.2.0
        ./configure --prefix=/usr --enable-openssl
        make shared_library && make install

        cd ..

        git clone https://github.com/sctplab/usrsctp
        cd usrsctp
        ./bootstrap
        ./configure --prefix=/usr --disable-programs --disable-inet --disable-inet6
        make && make install

        cd ../janus-gateway/
        sh autogen.sh
        ./configure CC=clang \
                    CFLAGS="-fsanitize=address -fno-inline -fsanitize-coverage=trace-pc-guard,trace-cmp -g3 -lstdc++" \
                    LDFLAGS="-fsanitize=address -L/opt/sanitizerCallbacks -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive" \
                    LIBS="-lcmp_callback"
        bear -- make -j20

        make install

        cd /opt/libTooling/extractAgentTargets
        make

        ./extractAgentTargets --excludeEntryPoints --excludeMain  -p /opt/Janus/janus-gateway/compile_commands.json --numTargets 5

        cd -
        make configs
        cd src

        clang -I/usr/include/glib-2.0 -I/usr/lib/x86_64-linux-gnu/glib-2.0/include -I/usr/include/libmount -I/usr/include/blkid -I/usr/include/nice \
        -I/usr/include/p11-kit-1 -I/usr/include/x86_64-linux-gnu -DPLUGINDIR=\"/usr/local/lib/janus/plugins\" \
        -DTRANSPORTDIR=\"/usr/local/lib/janus/transports\" -DEVENTDIR=\"/usr/local/lib/janus/events\" -DLOGGERDIR=\"/usr/local/lib/janus/loggers\" \
        -DCONFDIR=\"/usr/local/etc/janus\" -fsanitize=address -fno-inline -fsanitize-coverage=trace-pc-guard,trace-cmp -g3 -fPIC -fstack-protector-all \
        -fstrict-aliasing -Wall -Warray-bounds -Wextra -Wformat-nonliteral -Wformat-security -Wformat=2 -Winit-self -Wlarger-than=2097152 -Wmissing-declarations \
        -Wmissing-format-attribute -Wmissing-include-dirs -Wmissing-noreturn -Wmissing-prototypes -Wnested-externs -Wold-style-definition -Wpacked -Wpointer-arith \
        -Wsign-compare -Wstrict-prototypes -Wswitch-default -Wunused -Wno-unused-parameter -Wno-unused-result -Wwrite-strings -Werror=implicit-function-declaration \
        -Wno-initializer-overrides -Wno-missing-noreturn -L/opt/sanitizerCallbacks -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive \
        -Wl,--export-dynamic -o janus janus-apierror.o janus-auth.o janus-config.o janus-dtls.o janus-dtls-bio.o janus-events.o janus-ice.o janus-janus.o janus-log.o janus-options.o \
        janus-record.o janus-rtcp.o janus-rtp.o janus-rtpfwd.o janus-sctp.o janus-sdp.o janus-sdp-utils.o janus-ip-utils.o janus-turnrest.o janus-utils.o janus-version.o janus-text2pcap.o \
        plugins/janus-plugin.o transports/janus-transport.o  -lstdc++ -lconfig -lnice -lgio-2.0 -lgobject-2.0 -lglib-2.0 -ljansson -lssl -lz -lm -lusrsctp -lsrtp2 -lcrypto -ldl -lcurl -pthread

        clang -shared  -fPIC -DPIC  events/.libs/libjanus_sampleevh_la-janus_sampleevh.o   -lstdc++ -lcurl -lm -L/opt/sanitizerCallbacks -lglib-2.0 -ljansson   -fsanitize=address -g3 \
        -fstack-protector-all -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive -Wl,--export-dynamic   -pthread -Wl,-soname -Wl,libjanus_sampleevh.so.2 -o events/.libs/libjanus_sampleevh.so.2.0.6

        clang -shared  -fPIC -DPIC  plugins/.libs/libjanus_echotest_la-janus_echotest.o   -lstdc++ -L/opt/sanitizerCallbacks -lglib-2.0 -ljansson   -fsanitize=address -g3 \
        -fstack-protector-all -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive -Wl,--export-dynamic   -pthread -Wl,-soname -Wl,libjanus_echotest.so.2 -o plugins/.libs/libjanus_echotest.so.2.0.6

        clang -shared  -fPIC -DPIC  events/.libs/libjanus_gelfevh_la-janus_gelfevh.o   -lstdc++ -L/opt/sanitizerCallbacks -lglib-2.0 -ljansson   -fsanitize=address -g3 \
        -fstack-protector-all -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive -Wl,--export-dynamic   -pthread -Wl,-soname -Wl,libjanus_gelfevh.so.2 -o events/.libs/libjanus_gelfevh.so.2.0.6

        clang -shared  -fPIC -DPIC  plugins/.libs/libjanus_recordplay_la-janus_recordplay.o   -lstdc++ -L/opt/sanitizerCallbacks -lglib-2.0 -ljansson   -fsanitize=address -g3 \
        -fstack-protector-all -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive -Wl,--export-dynamic   -pthread -Wl,-soname -Wl,libjanus_recordplay.so.2 -o plugins/.libs/libjanus_recordplay.so.2.0.6

        clang -shared  -fPIC -DPIC  plugins/.libs/libjanus_videocall_la-janus_videocall.o   -lstdc++ -L/opt/sanitizerCallbacks -lglib-2.0 -ljansson   -fsanitize=address -g3 \
        -fstack-protector-all -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive -Wl,--export-dynamic   -pthread -Wl,-soname -Wl,libjanus_videocall.so.2 -o plugins/.libs/libjanus_videocall.so.2.0.6

        clang -shared  -fPIC -DPIC  plugins/.libs/libjanus_nosip_la-janus_nosip.o   -lstdc++ -L/opt/sanitizerCallbacks -lglib-2.0 -ljansson   -fsanitize=address -g3 \
        -fstack-protector-all -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive -Wl,--export-dynamic   -pthread -Wl,-soname -Wl,libjanus_nosip.so.2 -o plugins/.libs/libjanus_nosip.so.2.0.6

        clang -shared  -fPIC -DPIC  transports/.libs/libjanus_pfunix_la-janus_pfunix.o   -lstdc++ -L/opt/sanitizerCallbacks -lglib-2.0 -ljansson   -fsanitize=address -g3 \
        -fstack-protector-all -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive -Wl,--export-dynamic   -pthread -Wl,-soname -Wl,libjanus_pfunix.so.2 -o transports/.libs/libjanus_pfunix.so.2.0.6

        clang -shared  -fPIC -DPIC  transports/.libs/libjanus_http_la-janus_http.o   -lstdc++ -lmicrohttpd -L/opt/sanitizerCallbacks -lglib-2.0 -ljansson   -fsanitize=address -g3 \
        -fstack-protector-all -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive -Wl,--export-dynamic   -pthread -Wl,-soname -Wl,libjanus_http.so.2 -o transports/.libs/libjanus_http.so.2.0.6

        clang -I/usr/include/glib-2.0 -I/usr/lib/x86_64-linux-gnu/glib-2.0/include -I/usr/include/libmount -I/usr/include/blkid -I/usr/include/nice -I/usr/include/p11-kit-1 -I/usr/include/x86_64-linux-gnu \
        -DPLUGINDIR=\"/usr/local/lib/janus/plugins\" -DTRANSPORTDIR=\"/usr/local/lib/janus/transports\" -DEVENTDIR=\"/usr/local/lib/janus/events\" -DLOGGERDIR=\"/usr/local/lib/janus/loggers\" -DCONFDIR=\"/usr/local/etc/janus\" -fsanitize=address -fno-inline -fsanitize-coverage=trace-pc-guard,trace-cmp -g3 -fPIC -fstack-protector-all -fstrict-aliasing -Wall -Warray-bounds -Wextra -Wformat-nonliteral -Wformat-security -Wformat=2 -Winit-self -Wlarger-than=2097152 -Wmissing-declarations -Wmissing-format-attribute -Wmissing-include-dirs -Wmissing-noreturn -Wmissing-prototypes -Wnested-externs -Wold-style-definition -Wpacked -Wpointer-arith -Wsign-compare -Wstrict-prototypes -Wswitch-default -Wunused -Wno-unused-parameter -Wno-unused-result -Wwrite-strings -Werror=implicit-function-declaration -Wno-initializer-overrides -Wno-missing-noreturn -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive -Wl,--export-dynamic -o janus janus-apierror.o janus-auth.o janus-config.o janus-dtls.o janus-dtls-bio.o janus-events.o janus-ice.o janus-janus.o janus-log.o janus-options.o janus-record.o janus-rtcp.o janus-rtp.o janus-rtpfwd.o janus-sctp.o janus-sdp.o janus-sdp-utils.o janus-ip-utils.o janus-turnrest.o janus-utils.o janus-version.o janus-text2pcap.o plugins/janus-plugin.o transports/janus-transport.o  -lstdc++ -L/opt/sanitizerCallbacks -lconfig -lnice -lgio-2.0 -lgobject-2.0 -lglib-2.0 -ljansson -lssl -lz -lm -lusrsctp -lsrtp2 -lcrypto -ldl -lcurl  -pthread

        clang -I/usr/include/glib-2.0 -I/usr/lib/x86_64-linux-gnu/glib-2.0/include -I/usr/include/libmount -I/usr/include/blkid -I/usr/include/nice -I/usr/include/p11-kit-1 -fsanitize=address -fno-inline \
        -fsanitize-coverage=trace-pc-guard,trace-cmp -g3 -fPIC -fstack-protector-all -fstrict-aliasing -Wall -Warray-bounds -Wextra -Wformat-nonliteral -Wformat-security -Wformat=2 -Winit-self -Wlarger-than=2097152 -Wmissing-declarations -Wmissing-format-attribute -Wmissing-include-dirs -Wmissing-noreturn -Wmissing-prototypes -Wnested-externs -Wold-style-definition -Wpacked -Wpointer-arith -Wsign-compare -Wstrict-prototypes -Wswitch-default -Wunused -Wno-unused-parameter -Wno-unused-result -Wwrite-strings -Werror=implicit-function-declaration -Wno-initializer-overrides -Wno-missing-noreturn -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive -Wl,--export-dynamic -o janus-cfgconv janus_cfgconv-janus-cfgconv.o janus_cfgconv-config.o janus_cfgconv-log.o janus_cfgconv-utils.o janus_cfgconv-version.o  -lstdc++ -L/opt/sanitizerCallbacks -lconfig -lnice -lgio-2.0 -lgobject-2.0 -lglib-2.0 -ljansson -lssl -lcrypto -lz -lm -ldl  -pthread

        clang -shared  -fPIC -DPIC  plugins/.libs/libjanus_sip_la-janus_sip.o   -lstdc++ -lsofia-sip-ua -L/opt/sanitizerCallbacks -lglib-2.0 -ljansson   -fsanitize=address -g3 -fstack-protector-all \
        -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive -Wl,--export-dynamic   -pthread -Wl,-soname -Wl,libjanus_sip.so.2 -o plugins/.libs/libjanus_sip.so.2.0.6

        clang -shared  -fPIC -DPIC  plugins/.libs/libjanus_textroom_la-janus_textroom.o   -lstdc++ -lcurl -L/opt/sanitizerCallbacks -lglib-2.0 -ljansson   -fsanitize=address -g3 -fstack-protector-all \
        -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive -Wl,--export-dynamic   -pthread -Wl,-soname -Wl,libjanus_textroom.so.2 -o plugins/.libs/libjanus_textroom.so.2.0.6

        clang -shared  -fPIC -DPIC  plugins/.libs/libjanus_audiobridge_la-janus_audiobridge.o plugins/audiobridge-deps/.libs/libjanus_audiobridge_la-jitter.o plugins/audiobridge-deps/.libs/libjanus_audiobridge_la-resample.o   \
        -lstdc++ -lopus -logg -L/opt/sanitizerCallbacks -lglib-2.0 -ljansson   -fsanitize=address -g3 -fstack-protector-all -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive -Wl,--export-dynamic   -pthread -Wl,-soname -Wl,libjanus_audiobridge.so.2 -o plugins/.libs/libjanus_audiobridge.so.2.0.6

        clang -shared  -fPIC -DPIC  plugins/.libs/libjanus_streaming_la-janus_streaming.o   -lstdc++ -lcurl -logg -L/opt/sanitizerCallbacks -lglib-2.0 -ljansson   -fsanitize=address -g3 -fstack-protector-all \
        -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive -Wl,--export-dynamic   -pthread -Wl,-soname -Wl,libjanus_streaming.so.2 -o plugins/.libs/libjanus_streaming.so.2.0.6

        clang -shared  -fPIC -DPIC  plugins/.libs/libjanus_videoroom_la-janus_videoroom.o   -lstdc++ -L/opt/sanitizerCallbacks -lglib-2.0 -ljansson   -fsanitize=address -g3 -fstack-protector-all \
        -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive -Wl,--export-dynamic   -pthread -Wl,-soname -Wl,libjanus_videoroom.so.2 -o plugins/.libs/libjanus_videoroom.so.2.0.6
        
        # You have to create the .libs directory also on your machine, so that the libraries can be debugged
        cp plugins/.libs/*.so* /usr/local/lib/janus/plugins
        cp events/.libs/*.so* /usr/local/lib/janus/events
        cp transports/.libs/*.so* /usr/local/lib/janus/transports
        cp janus /usr/local/bin/janus
        cp janus-cfgconv /usr/local/bin/janus-cfgconv

        # Run janus with
        #
        #   /usr/local/bin/janus --debug-level 5 > /tmp/stdout.txt 2> /tmp/stderr.txt
        #
        #   If you want to test gdb mode:
        #
        #       gdbserver 0.0.0.0:1234 --attach [janus_pid]
        ;;
    proftpd)

        mkdir proftpd && cd proftpd
        mkdir -p /usr/local/var

        git clone https://github.com/proftpd/proftpd.git
        cd proftpd

        ./configure CC=clang CXX=clang++ --enable-ctrls --with-modules=mod_ban CFLAGS="-fsanitize=address -fsanitize-coverage=trace-pc-guard,trace-cmp -g3 -fno-inline" LDFLAGS="-fsanitize=address -L/opt/sanitizerCallbacks -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive -lstdc++"

        bear -- make
        
        cd /opt/libTooling/extractAgentTargets
        make
        ./extractAgentTargets --excludeEntryPoints -p /opt/proftpd/proftpd/compile_commands.json --numTargets 5

        cd -

        # Rerun the linker due to libtool problems
        clang -Wl,-L./lib -Wl,-L./lib -fsanitize=address -Wl,--whole-archive -lcmp_callback -Wl,--no-whole-archive -rdynamic -o proftpd src/main.o src/timers.o src/sets.o \
        src/pool.o src/privs.o src/str.o src/table.o src/regexp.o src/configdb.o src/dirtree.o src/expr.o src/signals.o src/support.o src/netaddr.o src/inet.o \
        src/child.o src/parser.o src/log.o src/lastlog.o src/xferlog.o src/bindings.o src/netacl.o src/class.o src/scoreboard.o src/help.o src/feat.o src/netio.o \
        src/cmd.o src/response.o src/ascii.o src/data.o src/modules.o src/stash.o src/display.o src/auth.o src/fsio.o src/mkhome.o src/ctrls.o src/event.o src/var.o \
        src/throttle.o src/session.o src/trace.o src/encode.o src/proctitle.o src/filter.o src/pidfile.o src/env.o src/random.o src/version.o src/rlimit.o \
        src/wtmp.o src/json.o src/jot.o src/memcache.o src/redis.o src/error.o modules/mod_core.o modules/mod_xfer.o modules/mod_rlimit.o modules/mod_auth_unix.o \
        modules/mod_auth_file.o modules/mod_auth.o modules/mod_ls.o modules/mod_log.o modules/mod_site.o modules/mod_delay.o modules/mod_facts.o modules/mod_ban.o \
        modules/mod_ctrls.o modules/module_glue.o  -L/opt/sanitizerCallbacks lib/prbase.a -lcrypt -lstdc++
        

        # bypass chroot to allow child coverage collection
        mv /opt/ftpchrootHook.c /tmp
        clang -shared -fPIC -o /tmp/ftpchrootHook.so /tmp/ftpchrootHook.c -ldl

        # Then run proftpd with the following command (LD_PRELOAD is needed so that I can collect coverage also from the child process):
        #       cd /tmp/
        #       LD_PRELOAD=/tmp/ftpchrootHook.so /opt/proftpd/proftpd/proftpd -d10 > /tmp/stdout.txt 2> /tmp/stderr.txt
        # 
        # If you want to test gdb mode:
        #
        #       gdbserver 0.0.0.0:1234 --attach [proftpd_pid]
        ;;
    dnsmasq)

        mkdir dnsmasq && cd dnsmasq

        git clone https://github.com/imp/dnsmasq.git

        cd dnsmasq

        # This is the case where we need to setup the machine to run the agent
        if [[ "$2" == *_targets ]]; then
            sed -i 's/^CFLAGS.*/CFLAGS = -fno-inline -fsanitize=address -fsanitize-coverage=trace-pc-guard,trace-cmp -g3/' Makefile
            sed -i 's#^LDFLAGS.*#LDFLAGS = -fsanitize=address -L/opt/sanitizerCallbacks -Wl,--whole-archive /opt/sanitizerCallbacks/libcmp_callback.a -Wl,--no-whole-archive -lstdc++#' Makefile

            CC=clang CXX=clang++ bear -- make

            cd /opt/libTooling/extractAgentTargets
            make
            # I don't exclude main, otherwise targets are not very interesting (logging things)
            # ./extractAgentTargets --excludeEntryPoints -p /opt/dnsmasq/dnsmasq/compile_commands.json --numTargets 5

            cd /opt/libTooling/codeBrowser
            make

            ./codeBrowser -p /opt/dnsmasq/dnsmasq/
        # instead, if we need to invivo fuzz it
        else
            # Here I need to insert the mods to the code in order to make it fuzzable
            sed -i 's/^CFLAGS.*/CFLAGS = -fprofile-instr-generate -fcoverage-mapping -O0 -g3/' Makefile
            sed -i 's#^LDFLAGS.*#LDFLAGS = -fprofile-instr-generate#' Makefile
            CC=afl-clang-fast CXX=afl-clang-fast++ make
        fi

        # Run dnsmasq with the following command:
        #
        #   /opt/dnsmasq/dnsmasq/src/dnsmasq > /tmp/stdout.txt 2> /tmp/stderr.txt
        #
        #
        ;;
    kernel)

        parted /dev/sda resizepart 1 100%
        resize2fs /dev/sda
        ;;
    *)
    echo "Usage :$0 {nginx|janus|proftpd|dnsmasq}"
    exit 1
    ;;
esac
