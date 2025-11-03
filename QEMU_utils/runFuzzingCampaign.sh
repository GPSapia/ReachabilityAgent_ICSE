#!/bin/bash


# Check if exactly two arguments are passed:
#       The project
#       The fuzzing campaign identifier
if [[ $# -ne 2 ]]; then
    echo "Usage: $0 <target> <fuzzingCampaignId>"
    exit 1
fi

echo "============= Please execute multiple times /tmp/poc to start invivo fuzzing ============="
echo ""

case "$1" in
    nginx)
        case "$2" in
            1)
                PATH_TO_SETUP="/opt/invivoConfigs/nginx/ngx_http_upstream_ssl_init_connection"
                ;;
            2)
                PATH_TO_SETUP="/opt/invivoConfigs/nginx/ngx_http_v2_state_headers"
                ;;
        esac
    ;;
    dnsmasq)
        case "$2" in
            1)
                PATH_TO_SETUP="/opt/invivoConfigs/dnsmasq/dhcp6_packet"
                ;;
            2)
                PATH_TO_SETUP="/opt/invivoConfigs/dnsmasq/dnssec_validate"
                ;;
            3)
                PATH_TO_SETUP="/opt/invivoConfigs/dnsmasq/tcp_request"
                ;;
        esac
    ;;
    lighttpd)
        case "$2" in
            1)
                PATH_TO_SETUP="/opt/invivoConfigs/lighttpd/http_request_parse"
                ;;
        esac
    ;;
esac

cd $PATH_TO_SETUP
chmod +x prepareCampaign.sh
./prepareCampaign.sh