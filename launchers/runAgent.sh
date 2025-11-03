#!/bin/bash


# Check if exactly four arguments are passed:
#       The target function identifier
#       The mode (gdb vs coverage)
#       The target project
#       The path on your local machine of the target project
if [[ $# -ne 4 ]]; then
    echo "Usage: $0 <target number between 1 and 20> <mode> <target_codebase> <pathOfTargetCodebase>"
    exit 1
fi

# Check if the argument is a number between 1 and 20
if (( "$1" >= 1 && "$1" <= 20 )); then
    echo "Valid input: $1"
else
    echo "Error: Argument must be the target function identifier [1-20]"
    exit 1
fi

if [[ "$2" != "gdb" && "$2" != "coverage" ]]; then
    echo "Invalid mode argument: either 'gdb' or 'coverage'" >&2
    exit 1
fi

if [[ "$3" != "nginx" && "$3" != "proftpd" && "$3" != "janus" && "$3" != "dnsmasq" && "$3" != "kernel" && "$3" != "lighttpd" ]]; then
    echo "Invalid target" >&2
    exit 1
fi

if [[ "$2" == "gdb" ]]; then
    agentMode="AGENT_MODE=gdb"
    agentConfigurationFile="../SWE-agent/config/vulnResearchConfig/userReachability_gdb.yaml"
    export VULN_DISCOVERY_FILE_PATH=../SWE-agent/config/vulnDiscoveryAgentInfo/$3/$3Info_$1_gdb.yaml
elif [[ "$2" == "coverage" ]]; then
    agentMode="AGENT_MODE=coverage"
    agentConfigurationFile="../SWE-agent/config/vulnResearchConfig/userReachabilityAgent.yaml"
    export VULN_DISCOVERY_FILE_PATH=../SWE-agent/config/vulnDiscoveryAgentInfo/$3/$3Info_$1.yaml
else
    echo "Invalid argument" >&2
    exit 1
fi

input_path="repoMock"
costLimit=10.0

case "$3" in
    nginx)
        localNginxPath=$4
        containerMounts="$localNginxPath:/opt/nginx/nginx-1.26.2/"      # This path takes into account the fact that I am working in the chroot, maybe change it
        debugBinaryPath="DEBUG_BINARY_PATH=/opt/nginx/nginx-1.26.2/objs/nginx"          # this must be in the folder on your local machine
        codeDirectory="CODE_DIRECTORY=/opt/nginx/nginx-1.26.2"
        ;;
    proftpd)
        localProftpdPath=$4
        containerMounts="$localProftpdPath:/opt/proftpd/proftpd"
        debugBinaryPath="DEBUG_BINARY_PATH=/opt/proftpd/proftpd/proftpd"              # not important for coverage mode
        codeDirectory="CODE_DIRECTORY=/opt/proftpd/proftpd"
        ;;
    janus)
        localJanusPath=$4
        containerMounts="$localJanusPath:/opt/Janus/janus-gateway/"
        debugBinaryPath="DEBUG_BINARY_PATH=/opt/Janus/janus-gateway/src/janus:/usr/local/lib/janus/plugins/libjanus_videoroom.so.2.0.7:/usr/local/lib/janus/plugins/libjanus_audiobridge.so.2.0.7:/usr/local/lib/janus/plugins/libjanus_streaming.so.2.0.7:/usr/local/lib/janus/plugins/libjanus_textroom.so.2.0.7"
        codeDirectory="CODE_DIRECTORY=/opt/Janus/janus-gateway/src"
        ;;
    dnsmasq)
        localDnsmasqPath=$4
        containerMounts="$localDnsmasqPath:/opt/dnsmasq/dnsmasq/"
        debugBinaryPath="DEBUG_BINARY_PATH=/opt/dnsmasq/dnsmasq/src/dnsmasq"
        codeDirectory="CODE_DIRECTORY=/opt/dnsmasq/dnsmasq"

        if [[ "$2" == "gdb" ]]; then
            # To allow debugging
            cd /opt/dnsmasq/dnsmasq/src
            scp -i /LinuxKernel/linux-stable/imageTrixie/trixie.id_rsa -P 65334 -o stricthostkeychecking=no root@127.0.0.1:/opt/dnsmasq/dnsmasq/src/dnsmasq .
            cd -
        fi
        
        ;;
    kernel)
        localKernelPath=$4
        containerMounts="$localKernelPath:/LinuxKernel/linux-stable/"
        if [[ "$2" == "coverage" ]]; then
            agentConfigurationFile="../SWE-agent/config/vulnResearchConfig/kernelReachabilityAgent_QEMU.yaml"
        else
            agentConfigurationFile="../SWE-agent/config/vulnResearchConfig/kernelReachabilityAgent_gdb.yaml"
        fi
        debugBinaryPath="DEBUG_BINARY_PATH=LinuxKernel/linux-stable/linux_modules_forQEMU/lib/modules/6.13.0-rc7-ga62740e4fd03-dirty/kernel/fs/btrfs/btrfs.ko"
        codeDirectory="CODE_DIRECTORY=/LinuxKernel/linux-stable"
        ;;
    lighttpd)
        localLighttpdPath=$4
        containerMounts="$localLighttpdPath:/opt/lighttpd/lighttpd1.4"
        debugBinaryPath="DEBUG_BINARY_PATH=/usr/local/sbin/lighttpd"
        codeDirectory="CODE_DIRECTORY=/opt/lighttpd/lighttpd1.4"
        ;;
    *)
esac

# Extract the folder name from the path of the target codebase
folder_name=$(basename "$input_path")
timestamp=$(date +%s)

problemStatementsBasePath="problemStatementsMock"
problemStatementFileName="${folder_name}_${timestamp}.md"

problemStatementFilePath="$problemStatementsBasePath/$problemStatementFileName"

echo "[+] Creating $problemStatementFilePath"

# Create a file with the same name
touch "$problemStatementFilePath"
echo "fake" > $problemStatementFilePath
# Confirm the file creation
echo "[+] Problem statement $problemStatementFilePath created successfully."

python ../SWE-agent/run.py \
--image_name kernel_container:latest \
--data_path $problemStatementFilePath \
--repo_path $input_path \
--config_file $agentConfigurationFile  \
--container_mounts $containerMounts \
--DEBUG_BINARY_PATH $debugBinaryPath \
--CODE_DIRECTORY $codeDirectory \
--AGENT_MODE $agentMode \
--per_instance_cost_limit $costLimit \
--model_name gpt4 \
--apply_patch_locally