_debug_command() {
    echo "<<INTERACTIVE||$@||INTERACTIVE>>"
}

_initializeTmpFolder() {
    sshKeyFile="/tmp/trixie.id_rsa"
    # The coverage utilities are stored in a directory that will be mounted inside the container. From this directory, we are pushing them on the QEMU machine
    #   * The directory inside the container is /tmp/
    #   * 
    output=$(scp -i $sshKeyFile -o StrictHostKeyChecking=no -P 65334 /tmp/injectKCOVInitializer.h  root@127.0.0.1:/tmp)

    if [ -z "$output" ]
    then
        echo "[+] Copied KCOV initializer"
    else
        echo "[!] Error while initializing tmp folder: $output"
    fi

    output=$(scp -i $sshKeyFile -o StrictHostKeyChecking=no -P 65334 /tmp/processCoverage.py  root@127.0.0.1:/tmp)
    if [ -z "$output" ]
    then
        echo "[+] Copied coverage processor"
    else
        echo "[!] Error while initializing tmp folder: $output"
    fi
}

export IS_KERNEL_FROZEN="false" # for now I'm not using the debugger

# @yaml
# signature: compile_PoC <filePath> <additionalFlags>
# docstring: move a PoC on the target kernel and compile it. You can pass additional flags to the underlying compiler (gcc) if you need to
# arguments:
#   filePath:
#     type: string
#     description: the absolute path of the file you want to move on the machine
#     required: true
#   additionalFlags:
#     type: string
#     description: additional flags that will be passed to gcc to compile the poc
#     required: false
compile_PoC() {
    sshKeyFile="/tmp/trixie.id_rsa"
    if [ -z "$1" ]
    then
        echo "Usage: compile_PoC <filePath>"
        return
    fi

    additionalFlags=""

    if [ ! -z "$2" ]
    then
        additionalFlags=$2
    fi

    if [ $IS_KERNEL_FROZEN == "true" ]
    then
        echo "Error: kernel is currently interrupted, please issue a 'continue' first"
        return
    fi

    # First, copy the PoC on the remote machine
    remote_dir="/tmp"
    filename=$(basename "$1")
    scp -i $sshKeyFile -o StrictHostKeyChecking=no -P 65334 $1 root@127.0.0.1:$remote_dir
    if [ $? -ne 0 ]; then
        echo "Error: move file failed."
        return
    fi

    # Second, inject in it the KCOV snippet, but only for coverage mode (MODE is set in the launcher script)
    if [ "$AGENT_MODE" == "coverage" ]; then
        cmd="sed -i '1i#include \"injectKCOVInitializer.h\"' $remote_dir/$filename"
        ssh -i $sshKeyFile -o StrictHostKeyChecking=no -p 65334 root@127.0.0.1 "$cmd"
    fi

    outputPoC=$(echo "$filename" | cut -d'.' -f1)

    # Finally, compile the PoC
    output=$(timeout 5s ssh -i $sshKeyFile -o StrictHostKeyChecking=no -p 65334 root@127.0.0.1 "gcc $remote_dir/$filename $additionalFlags -o $remote_dir/$outputPoC 2>&1")

    if [ -z "$output" ]
    then
        echo "PoC was compiled to /tmp/$output_PoC"
    else
        echo "$output"
    fi
}

# @yaml
# signature: execOnTargetMachine "<command>"
# docstring: Execute a command on the machine running the target kernel; IMPORTANT, the first argument must be enclosed in quotes!
# arguments:
#   command:
#     type: string
#     description: the command you want to execute on target machine. This argument must be enclosed in quotes (e.g execOnTargetMachine "ls /some/folder")
#     required: true
execOnTargetMachine() {
    sshKeyFile="/tmp/trixie.id_rsa"
    if [ -z "$1" ]
    then
        echo "Usage: execOnTargetMachine <command>"
        return
    fi

    if [ $IS_KERNEL_FROZEN == "true" ]
    then
        echo "Error: kernel is currently interrupted, please issue a 'continue' first"
        return
    fi

    if [[ $1 == *"sudo "* ]]
    then
        echo "Please re-execute command without sudo, you're already root"
        return
    fi

    # Handle the case where the remote command does not return an output (e.g. when `gcc` compiles correctly); this is insufficient, since it does not keep into account cases where commands hangs (i.e. when you trigger a breakpoint)
    # for this reason, I might think of handling this as a _debug_command, where I can handle timeouts as well; fist, however, I simply try to handle the timeout directly here.
    #
    # ALSO, I execute the command as `sudo` in order to handle the kcov thing (for simplicity)
    output=""
    output=$(timeout 10s ssh -i $sshKeyFile -o StrictHostKeyChecking=no -p 65334 root@127.0.0.1 "$1")

    if [ $? -eq 124 ]; then
        echo "command timed out, so probably you've hit a breakpoint"
    fi
    
    # PLAN B: handle this as a _debug_command to handle timeouts
    # _debug_command "SESSION=gdb"
    # _debug_command "EXEC_ON_TARGET_MACHINE"

    if [ -z "$output" ]
    then
        echo "Remote command executed successfully and returned no output"
    else
        echo "$output"
    fi
}