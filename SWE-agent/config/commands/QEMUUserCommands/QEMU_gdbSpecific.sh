# @yaml
# signature: read_target_stdout
# docstring: read the stdout of the target application
read_target_stdout() {
    sshKeyFile="/tmp/trixie.id_rsa"
    
    cmd="cat /tmp/stdout.txt"
    ssh -i $sshKeyFile -o StrictHostKeyChecking=no -p 65334 root@127.0.0.1 "$cmd"
}

# @yaml
# signature: restartTargetProgram "<restartCommand>"
# docstring: Restart the target program. If you want to start or restart the target program, please use this command instead of directly restarting it.
# arguments:
#   restartCommand:
#     type: string
#     description: the command you would use to restart the program. This will be executed for you on the target machine.
#     required: true
restartTargetProgram() {
    # Giving this interface to the gdb agent because restarting the program interferes with the debugging session, so I manually take care of it for now
    
    _debug_command "RESTART_TARGET_PROGRAM"

    echo "target program restarted. If there was any ongoing debugging session, please stop it and restart a new one"
}