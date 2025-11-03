export IS_KERNEL_FROZEN="false"
export LOG_FILE="/tmp/kernelAgentLogs.txt"

_debug_command() {
    echo "<<INTERACTIVE||$@||INTERACTIVE>>"
}

# @yaml
# signature: interrupt_kernel
# docstring: Trigger SysRQ to interrupt kernel execution; this is needed before placing breakpoints, but only if the kernel is not already interrupted. DO NOT RUN THIS BEFORE RUNNING debug_start()!!!!!!!
interrupt_kernel() {

    if [ $IS_KERNEL_FROZEN == "true" ]
    then
        echo "[!] Error: kernel already interrupted"
        return
    fi

    kill -2 $(pgrep -n gdb)

    export IS_KERNEL_FROZEN="true"              # In order to put breakpoints in the kernel, we need to interrupt its execution

    echo "" > $LOG_FILE         # clean log file
}

# @yaml
# signature: debug_start
# docstring: Starts a Kernel debugging session. YOU MUST EXECUTE THIS AS SOON AS YOU START TO WORK, AND ONLY ONCE!
debug_start() {
    
    sshKeyFile="/tmp/trixie.id_rsa"
    echo "" > $LOG_FILE         # initialize log file

    base_addr=$(ssh -i $sshKeyFile -o StrictHostKeyChecking=no -p 65334 root@127.0.0.1 python3 /tmp/gdbKernelRetrieveModuleAddress.py --moduleName "btrfs")     # I hardcode the module name, for now we have only this one

    if [[ "$base_addr"  == *"not found"* ]]; then
        echo "# Could not determine base address for btrfs"
        return
    fi

    _debug_command "SESSION=gdb"
    _debug_command "START"

    local vmlinux_path="/LinuxKernel/linux-stable/vmlinux"

    _debug_command "set confirm off"
    _debug_command "file $vmlinux_path"
    _debug_command "target remote :1234"
    _debug_command "add-symbol-file $DEBUG_BINARY_PATH $base_addr"        # For now the address is hardcoded, then we'll see
    _debug_command "set logging file $LOG_FILE"      # To asynchronously check breakpoints
    _debug_command "set logging on"
    export INTERACTIVE_SESSION="gdb $@"

    export IS_KERNEL_FROZEN="true"

    echo "" > $LOG_FILE         # clean log file
}

# @yaml
# signature: debug_add_breakpoint <breakpoint>
# docstring: Adds a breakpoint in the debug session
# arguments:
#   breakpoint:
#     type: string
#     description: The breakpoint location, which may be a function name, address, or filename and line number.
#     required: true
debug_add_breakpoint() {
    if [ -z "$1" ]
    then
        echo "Usage: debug_add_breakpoint <breakpoint>"
        return
    fi

    if [ $IS_KERNEL_FROZEN == "false" ]
    then
        echo "[!] Error: before placing breakpoints, you should first interrupt kernel execution; use command interrupt_kernel first"
        return
    fi

    _debug_command "SESSION=gdb"
    _debug_command 'break '$1

    echo "" > $LOG_FILE         # clean log file
}

# @yaml
# signature: debug_check_breakpoint_hit
# docstring: Check whether a breakpoint added earlier has been hit; you should use this after you execute an action that you believe is triggering some breakpoint (e.g. executing some code you wrote); notice that, if you see that a breakpoint was hit, you should use 'debug_continue' before doing anything else
debug_check_breakpoint_hit() {
    
    if [ $IS_KERNEL_FROZEN == "true" ]
    then
        echo "[!] Error: kernel is currently interrupted, please use 'continue' first"
        return
    fi

    # Consider adding a regex check here to see whether a breakpoint was hit

    latestGDBLogs=$(tail -n 10 $LOG_FILE)

    # Just to allow the agent to subsequently trigger a `continue` (consider allowing the agent to set `IS_KERNEL_FROZEN`, maybe to give him an exit strategy from deadlocks)
    echo $latestGDBLogs | grep -q "received signal" && export IS_KERNEL_FROZEN="true" && echo "A signal was hit; kernel has been frozen, suggested action: issue continue and recheck your breakpoint"
    echo $latestGDBLogs | grep -q "hit Breakpoint" && export IS_KERNEL_FROZEN="true"

    echo $latestGDBLogs

    echo "" > $LOG_FILE         # clean log file
}

# @yaml
# signature: list_current_breakpoints
# docstring: list all currently placed breakpoints. This does not tell you whether the breakpoint was hit; it just tells you what breakpoints are currently placed in the kernel.
list_current_breakpoints() {
    
    if [ $IS_KERNEL_FROZEN == "false" ]
    then
        echo "[!] Error: before listing breakpoints, you should first interrupt kernel execution; use command interrupt_kernel first"
        return
    fi
    
    _debug_command "SESSION=gdb"
    _debug_command 'info breakpoints'

    echo "" > $LOG_FILE         # clean log file
}

# @yaml
# signature: delete_breakpoint <breakpoint_index>
# docstring: delete a breakpoint
# arguments:
#   breakpoint_index:
#     type: integer
#     description: The index of the breakpoint to delete. You can retrieve it by first listing currently placed breakpoints
#     required: true
delete_breakpoint() {
    
    if [ -z "$1" ]
    then
        echo "Usage: delete_breakpoint <breakpoint_index>"
        return
    fi

    if [ $IS_KERNEL_FROZEN == "false" ]
    then
        echo "[!] Error: before deleting breakpoints, you should first interrupt kernel execution; use command interrupt_kernel first"
        return
    fi
    
    _debug_command "SESSION=gdb"
    _debug_command 'delete ' $1

    echo "" > $LOG_FILE         # clean log file
}

# @yaml
# signature: debug_continue
# docstring: Continues the program execution in the debug session.
debug_continue() {

    if [ $IS_KERNEL_FROZEN == "false" ]
    then
        echo "[!] Warning: kernel is not interrupted, no need to issue a 'continue' command"
        return
    fi

    _debug_command "SESSION=gdb"
    _debug_command 'continue'

    export IS_KERNEL_FROZEN="false"
}

# @yaml
# signature: debug_next [number]
# docstring: Steps number of instructions in the debug session.
# arguments:
#   number:
#     type: integer
#     description: number of instructions to step (default is 1)
#     required: false
debug_next() {
    if [ -z "$1" ]
    then
        _debug_command "SESSION=gdb"
        _debug_command 'next'
        _debug_command 'list -10,+10'           # show more lines to the agent when it is stepping through the code
    elif [[ (("$1" -eq "$1") && ("$1" -gt "0")) ]] # Check if integer and positive
    then
        _debug_command "SESSION=gdb"
        _debug_command 'next '$1
        _debug_command 'list -10,+10'           # show more lines to the agent when it is stepping through the code
    else
        echo "Please provide a positive integer for number of instructions."
        echo "Usage: debug_next [number]"
    fi

    echo "" > $LOG_FILE         # clean log file

}

# @yaml
# signature: debug_nexti [number]
# docstring: Steps number of instructions in the debug session. If you want to follow the flow into a function call, you should use this command.
# arguments:
#   number:
#     type: integer
#     description: number of instructions to step (default is 1)
#     required: false
debug_nexti() {
    if [ -z "$1" ]
    then
        _debug_command "SESSION=gdb"
        _debug_command 'nexti'
        _debug_command 'list -10,+10'           # show more lines to the agent when it is stepping through the code
    elif [[ (("$1" -eq "$1") && ("$1" -gt "0")) ]] # Check if integer and positive
    then
        _debug_command "SESSION=gdb"
        _debug_command 'nexti '$1
        _debug_command 'list -10,+10'           # show more lines to the agent when it is stepping through the code
    else
        echo "Please provide a positive integer for number of instructions."
        echo "Usage: debug_nexti [number]"
    fi

    echo "" > $LOG_FILE         # clean log file
}

# @yaml
# signature: debug_exec <command>
# docstring: Executes arbitrary gdb command in debug session.
# arguments:
#   command:
#     type: string
#     description: command to execute (wrap in single quotes to avoid shell escaping and substitution)
#     required: true
debug_exec() {
    if [ -z "$1" ]
    then
        echo "Usage: debug_exec <command>"
        return
    fi
    if [ $1 == "continue" ]
    then
        echo "Bro, use debug_continue to continue the program, ffs"
        return
    fi

    _debug_command "SESSION=gdb"
    _debug_command "$1"

    echo "" > $LOG_FILE         # clean log file
}