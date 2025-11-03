_debug_command() {
    echo "<<INTERACTIVE||$@||INTERACTIVE>>"
}

# @yaml
# signature: debug_start
# docstring: Starts a debugging session with the target binary.
debug_start() {
    sshKeyFile="/tmp/trixie.id_rsa"
    echo "" > $LOG_FILE         # initialize log file

    # Process the list of debug binaries: the first is supposed to be the main executable, the other, if any, are the libraries the agent may want to debug
    IFS=':' read -ra paths <<< "$DEBUG_BINARY_PATH"
    processName=$(basename ${paths[0]})

    running=$(ssh -i $sshKeyFile -o StrictHostKeyChecking=no -p 65334 root@127.0.0.1 python3 /tmp/gdbRetrieveBaseAddress.py --processName $processName --moduleName ${paths[0]} --checkRunning)
    if [[ "$running" == *"Not running"* ]]; then
        echo "Target process is not running on the system. Please start it with command 'restartTargetProgram'"
        return
    fi

    _debug_command "SESSION=gdb"
    _debug_command "START"

    _debug_command "set confirm off"

    _debug_command "file ${paths[0]}"

    for ((i = 1; i < ${#paths[@]}; i++)); do
        path="${paths[i]}"
        
        # Call your Python script and capture base address
        base_addr=$(ssh -i $sshKeyFile -o StrictHostKeyChecking=no -p 65334 root@127.0.0.1 python3 /tmp/gdbRetrieveBaseAddress.py --processName $processName --moduleName $path)
        
        if [[ "$base_addr"  != *"not found"* ]]; then
            _debug_command "add-symbol-file $path $base_addr"
        else
            echo "# Could not determine base address for $path"
            return
        fi
    done
    _debug_command "target remote localhost:1234"
    _debug_command "set logging file $LOG_FILE"      # To asynchronously check breakpoints
    _debug_command "set logging on"
    _debug_command "directory $CODE_DIRECTORY"
    export INTERACTIVE_SESSION="gdb $@"
    export IS_TARGET_FROZEN="true"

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

    if [ $IS_TARGET_FROZEN == "false" ]
    then
        echo "[!] Warning: before placing a breakpoint, you need to interrupt the target"
        return
    fi

    _debug_command "SESSION=gdb"
    _debug_command 'break '$1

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

    if [ $IS_TARGET_FROZEN == "false" ]
    then
        echo "[!] Error: before deleting breakpoints, you should first interrupt the target; use command "debug_interrupt" first"
        return
    fi
    
    _debug_command "SESSION=gdb"
    _debug_command 'delete ' $1

    echo "" > $LOG_FILE         # clean log file
}

# @yaml
# signature: debug_check_breakpoint_hit
# docstring: Check whether a breakpoint added earlier has been hit; you should use this after you execute an action that you believe is triggering some breakpoint (e.g. executing some code you wrote); notice that, if you see that a breakpoint was hit, you should use 'debug_continue' before doing anything else
debug_check_breakpoint_hit() {

    # Consider adding a regex check here to see whether a breakpoint was hit

    latestGDBLogs=$(tail -n 10 $LOG_FILE)
    hit="false"

    # Just to allow the agent to subsequently trigger a `continue` (consider allowing the agent to set `IS_TARGET_FROZEN`, maybe to give him an exit strategy from deadlocks)
    echo $latestGDBLogs | grep -q "received signal" && export IS_TARGET_FROZEN="true" && echo "A signal was hit; kernel has been frozen, suggested action: issue continue and recheck your breakpoint" && hit="true"
    echo $latestGDBLogs | grep -q "hit Breakpoint" && export IS_TARGET_FROZEN="true" && hit="true"
    echo $latestGDBLogs | grep -qE "Breakpoint [0-9]+," && export IS_TARGET_FROZEN="true" && hit="true"

    if [ $hit == "true" ]
    then
        # echo $latestGDBLogs
        _debug_command "SESSION=gdb"
        _debug_command 'flush_breakpoints_stdout'       # To solve issues with the sequence `debug_check_breakpoint_hit`, `debug_continue`
    else
        echo "not hit"
    fi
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

    # You can step through the code only if you have hit some breakpoint
    if [ $IS_TARGET_FROZEN == "false" ]
    then
        echo "[!] Looks like you didn't hit any breakpoint, so 'next' could not be executed"
        return
    fi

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

    # You can step through the code only if you have hit some breakpoint
    if [ $IS_TARGET_FROZEN == "false" ]
    then
        echo "[!] Looks like you didn't hit any breakpoint, so 'next' could not be executed"
        return
    fi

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
# signature: list_current_breakpoints
# docstring: list all currently placed breakpoints. This does not tell you whether the breakpoint was hit; it just tells you what breakpoints are currently placed in the binary.
list_current_breakpoints() {
    
    if [ $IS_TARGET_FROZEN == "false" ]
    then
        echo "[!] Warning: before listing breakpoints, you need to interrupt the target"
        return
    fi

    _debug_command "SESSION=gdb"
    _debug_command 'info breakpoints'

    echo "" > $LOG_FILE         # clean log file
}

# @yaml
# signature: debug_continue
# docstring: Continues the program execution in the debug session.
debug_continue() {

    if [ $IS_TARGET_FROZEN == "false" ]
    then
        echo "[!] Warning: binary is not interrupted, no need to issue a 'continue' command"
        return
    fi

    echo "" > $LOG_FILE         # clean log file

    _debug_command "SESSION=gdb"
    _debug_command 'continue'

    # In python we handle the case where "continue" results in a new hit to a breakpoint, so the value of this variable might change
    export IS_TARGET_FROZEN="false"
}

# @yaml
# signature: debug_interrupt
# docstring: Send an interrupt to gdb so that you can place breakpoints and do other gdb actions.
debug_interrupt() {

    if [ $IS_TARGET_FROZEN == "true" ]
    then
        echo "[!] Warning: binary is already interrupted, no need to issue a 'interrupt' command"
        return
    fi

    _debug_command "SESSION=gdb"
    _debug_command 'INTERRUPT_PROCESS'

    export IS_TARGET_FROZEN="true"

    echo "" > $LOG_FILE
}

# @yaml
# signature: debug_exec <command>
# docstring: Executes arbitrary gdb command in debug session. Please don't use this to execute gdb actions that you can achieve with other commands available to you.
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
        echo "Use debug_continue to continue the program"
        return
    fi

    _debug_command "SESSION=gdb"
    _debug_command "$1"

    echo "" > $LOG_FILE         # clean log file
}

# @yaml
# signature: debug_stop
# docstring: Stops the current debug session.
debug_stop() {
    _debug_command "SESSION=gdb"
    _debug_command "quit"
    _debug_command "STOP"
    unset INTERACTIVE_SESSION
}