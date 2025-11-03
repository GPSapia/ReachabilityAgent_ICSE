# @yaml
# signature: |-
#   insert_lines_in_poc <start_line>
#   <new_content>
#   end_of_edit
# docstring: insert the given text AFTER <start_line> in the open file. The new content is terminated by a line with only end_of_edit on it. Remember, launch just one command at a time. If you want to add and delete lines, first add then delete, or viceversa.
# end_name: end_of_edit
# arguments:
#   start_line:
#     type: integer
#     description: the line number after which the new content is included
#     required: true
#   new_content:
#     type: string
#     description: the new content that you will insert in the PoC. Notice that this will not override the existing content.
#     required: true
insert_lines_in_poc() {
    if [ -z "$CURRENT_FILE" ]
    then
        echo 'No file open. Use the `open` command first.'
        return
    fi

    # To prevent the agent from messing up other files
    if [[ ! $CURRENT_FILE == *"AI_pocs"* ]]
    then
        echo "It seems like the opened file is not the one you want to modify; please make sure you open the correct file first; If you want to modify some file on the target machine that is not a PoC, please use editNonPoC"
        return
    fi

    local start_line=$1

    if [ -z "$start_line" ]
    then
        echo "Usage: insert_lines_in_poc <start_line>"
        return
    fi

    local re='^[0-9]+$'
    if ! [[ $start_line =~ $re ]]; then
        echo "Usage: edit <start_line>"
        echo "Error: start_line must be a number"
        return
    fi

    local linter_cmd="flake8 --isolated --select=F821,F822,F831,E111,E112,E113,E999,E902"
    local linter_before_edit=$($linter_cmd "$CURRENT_FILE" 2>&1)

    # Bash array starts at 0, so let's adjust
    local start_line=$((start_line - 1))

    local line_count=0
    local replacement=()
    while IFS= read -r line
    do
        replacement+=("$line")
        ((line_count++))
    done

    # Create a backup of the current file
    cp "$CURRENT_FILE" "/root/$(basename "$CURRENT_FILE")_backup"

    # Read the file line by line into an array
    mapfile -t lines < "$CURRENT_FILE"
    local new_lines=("${lines[@]:0:$((start_line + 1))}" "${replacement[@]}" "${lines[@]:$((start_line + 1))}")

    # Write the new stuff directly back into the original file
    printf "%s\n" "${new_lines[@]}" >| "$CURRENT_FILE"

    # Run linter
    if [[ $CURRENT_FILE == *.py ]]; then
        _lint_output=$($linter_cmd "$CURRENT_FILE" 2>&1)
        lint_output=$(_split_string "$_lint_output" "$linter_before_edit" "$((start_line+1))" "$end_line" "$line_count")
    else
        # do nothing
        lint_output=""
    fi

    # if there is no output, then the file is good
    if [ -z "$lint_output" ]; then
        export CURRENT_LINE=$start_line
        _constrain_line
        # _print
        _print_PoC      # To allow the agent to see the whole PoC

        echo "File updated. Please review the changes and make sure they are correct (correct indentation, no duplicate lines, etc). Edit the file again if necessary."
    else
        echo "Your proposed edit has introduced new syntax error(s). Please read this error message carefully and then retry editing the file."
        echo ""
        echo "ERRORS:"
        echo "$lint_output"
        echo ""

        # Save original values
        original_current_line=$CURRENT_LINE
        original_window=$WINDOW

        # Update values
        export CURRENT_LINE=$(( (line_count / 2) + start_line )) # Set to "center" of edit
        export WINDOW=$((line_count + 10)) # Show +/- 5 lines around edit

        echo "This is how your edit would have looked if applied"
        echo "-------------------------------------------------"
        _constrain_line
        _print
        echo "-------------------------------------------------"
        echo ""

        # Restoring CURRENT_FILE to original contents.
        cp "/root/$(basename "$CURRENT_FILE")_backup" "$CURRENT_FILE"

        export CURRENT_LINE=$(( ((end_line - start_line + 1) / 2) + start_line ))
        export WINDOW=$((end_line - start_line + 10))

        echo "This is the original code before your edit"
        echo "-------------------------------------------------"
        _constrain_line
        _print
        echo "-------------------------------------------------"

        # Restore original values
        export CURRENT_LINE=$original_current_line
        export WINDOW=$original_window

        echo "Your changes have NOT been applied. Please fix your edit command and try again."
        echo "You either need to 1) Specify the correct start/end line arguments or 2) Correct your edit code."
        echo "DO NOT re-run the same failed edit command. Running it again will lead to the same error."
    fi

    # Remove backup file
    rm -f "/root/$(basename "$CURRENT_FILE")_backup"
}

# @yaml
# signature: |-
#   insert_lines_in_non_poc <filePath> <start_line>
#   <new_content>
#   end_of_edit
# docstring: insert the given text AFTER <start_line> in the file at <filePath> on the target machine. The new content is terminated by a line with only end_of_edit on it. Please don't use to edit PoC. Remember, launch just one command at a time. If you want to add and delete lines, first add then delete, or viceversa.
# end_name: end_of_edit
# arguments:
#   start_line:
#     type: integer
#     description: the line number to start the edit at
#     required: true
#   new_content:
#     type: string
#     description: the new content that you will insert in the PoC. Notice that this will not override the existing content.
#     required: true
insert_lines_in_non_poc() {
    sshKeyFile="/tmp/trixie.id_rsa"
    if [ $IS_TARGET_FROZEN == "true" ]
    then
        echo "Error: kernel is currently interrupted, please issue a 'continue' first"
        return
    fi

    # First, pull the remote file that the agent is trying to modify
    pullOutput=$(scp -i $sshKeyFile -o StrictHostKeyChecking=no -P 65334 root@127.0.0.1:$1 /tmp/remoteFilesToModify)
    fileName=$(basename $1)
    
    if [ ! -e /tmp/remoteFilesToModify/$fileName ]
    then
        echo "It seems like you want to modify a non existing file. Please, first create it on the target machine, then edit it"
        return
    fi

    _open_non_PoC "/tmp/remoteFilesToModify/$fileName"

    if [ "$CURRENT_FILE" != "/tmp/remoteFilesToModify/$fileName" ]
    then
        echo 'No file open. Use the `open` command first.'
        return
    fi

    local start_line="$(echo $2: | cut -d: -f1)"

    if [ -z "$start_line" ]
    then
        echo "Usage: insert_lines_in_non_poc <start_line>"
        return
    fi

    local re='^[0-9]+$'
    if ! [[ $start_line =~ $re ]]; then
        echo "Usage: insert_lines_in_non_poc <start_line>"
        echo "Error: start_line must be a number"
        return
    fi

    local linter_cmd="flake8 --isolated --select=F821,F822,F831,E111,E112,E113,E999,E902"
    local linter_before_edit=$($linter_cmd "$CURRENT_FILE" 2>&1)

    # Bash array starts at 0, so let's adjust
    local start_line=$((start_line - 1))
    local end_line=$((end_line))

    local line_count=0
    local replacement=()
    while IFS= read -r line
    do
        replacement+=("$line")
        ((line_count++))
    done

    # Create a backup of the current file
    cp "$CURRENT_FILE" "/root/$(basename "$CURRENT_FILE")_backup"

    # Read the file line by line into an array
    mapfile -t lines < "$CURRENT_FILE"
    local new_lines=("${lines[@]:0:$((start_line + 1))}" "${replacement[@]}" "${lines[@]:$((start_line + 1))}")
    # Write the new stuff directly back into the original file
    printf "%s\n" "${new_lines[@]}" >| "$CURRENT_FILE"

    # Run linter
    if [[ $CURRENT_FILE == *.py ]]; then
        _lint_output=$($linter_cmd "$CURRENT_FILE" 2>&1)
        lint_output=$(_split_string "$_lint_output" "$linter_before_edit" "$((start_line+1))" "$end_line" "$line_count")
    else
        # do nothing
        lint_output=""
    fi

    # if there is no output, then the file is good
    if [ -z "$lint_output" ]; then
        export CURRENT_LINE=$start_line
        _constrain_line
        _print_PoC          # The LLM needs to see the files it modifies in their entirety, otherwise it will mess up things

        echo "File updated. Please review the changes and make sure they are correct (correct indentation, no duplicate lines, etc). Edit the file again if necessary."
        echo "Once you're done, please use push_non_poc to push the file to its target destination"
    else
        echo "Your proposed edit has introduced new syntax error(s). Please read this error message carefully and then retry editing the file."
        echo ""
        echo "ERRORS:"
        echo "$lint_output"
        echo ""

        # Save original values
        original_current_line=$CURRENT_LINE
        original_window=$WINDOW

        # Update values
        export CURRENT_LINE=$(( (line_count / 2) + start_line )) # Set to "center" of edit
        export WINDOW=$((line_count + 10)) # Show +/- 5 lines around edit

        echo "This is how your edit would have looked if applied"
        echo "-------------------------------------------------"
        _constrain_line
        _print
        echo "-------------------------------------------------"
        echo ""

        # Restoring CURRENT_FILE to original contents.
        cp "/root/$(basename "$CURRENT_FILE")_backup" "$CURRENT_FILE"

        export CURRENT_LINE=$(( ((end_line - start_line + 1) / 2) + start_line ))
        export WINDOW=$((end_line - start_line + 10))

        echo "This is the original code before your edit"
        echo "-------------------------------------------------"
        _constrain_line
        _print
        echo "-------------------------------------------------"

        # Restore original values
        export CURRENT_LINE=$original_current_line
        export WINDOW=$original_window

        echo "Your changes have NOT been applied. Please fix your edit command and try again."
        echo "You either need to 1) Specify the correct start/end line arguments or 2) Correct your edit code."
        echo "DO NOT re-run the same failed edit command. Running it again will lead to the same error."
    fi

    # Remove backup file
    rm -f "/root/$(basename "$CURRENT_FILE")_backup"
}

# @yaml
# signature: |-
#   delete_lines_from_poc <start_line>:<end_line>
# docstring: delete lines <start_line> through <end_line> (inclusive) in the currently open file, which must be a PoC. Remember, launch just one command at a time. If you want to add and delete lines, first add then delete, or viceversa.
# arguments:
#   start_line:
#     type: integer
#     description: the line number to start the deletion at
#     required: true
#   end_line:
#     type: integer
#     description: the line number to end the deletion at (inclusive)
#     required: true
delete_lines_from_poc() {
    if [ -z "$CURRENT_FILE" ]; then
        echo 'No file open. Use the `open` command first.'
        return
    fi

    # Ensure we are modifying the correct file
    if [[ ! $CURRENT_FILE == *"AI_pocs"* ]]; then
        echo "It seems like the opened file is not the one you want to modify; please make sure you open the correct file first."
        return
    fi

    local range=$1

    if [ -z "$range" ] || [[ ! $range =~ ^[0-9]+:[0-9]+$ ]]; then
        echo "Usage: deleteLines <start:end> (e.g., deleteLines 5:5 to delete one line, deleteLines 5:10 to delete a range)"
        return
    fi

    # Extract start and end line numbers, convert to zero-based index
    local start_line=$(( ${range%%:*} - 1 ))  # Get first number before `:`
    local end_line=$(( ${range##*:} - 1 ))    # Get second number after `:`

    if (( start_line > end_line )); then
        echo "Error: Start line must be less than or equal to end line."
        return
    fi

    # Read file into an array
    mapfile -t lines < "$CURRENT_FILE"

    # Ensure specified lines exist
    if (( start_line < 0 || end_line >= ${#lines[@]} )); then
        echo "Error: Line numbers out of range. File has ${#lines[@]} lines."
        return
    fi

    # Backup the file before modifying
    cp "$CURRENT_FILE" "/root/$(basename "$CURRENT_FILE")_backup"

    # Create new content, excluding the specified range
    local new_lines=("${lines[@]:0:$start_line}" "${lines[@]:$((end_line + 1))}")

    # Write modified content back to the file
    printf "%s\n" "${new_lines[@]}" >| "$CURRENT_FILE"

    echo "Deleted lines $((start_line + 1)) to $((end_line + 1)) from $CURRENT_FILE."

    _print_PoC      # To allow the agent to see the whole PoC

    rm -f "/root/$(basename "$CURRENT_FILE")_backup"
}

# @yaml
# signature: |-
#   delete_lines_from_non_poc <filePathOnTargetMachine> <start_line>:<end_line>
# docstring: delete lines <start_line> through <end_line> (inclusive) in <filePathOnTargetMachine>. Remember, launch just one command at a time. If you want to add and delete lines, first add then delete, or viceversa.
# arguments:
#   filePathOnTargetMachine:
#     type: string
#     description: the path, on the target machine, of the file that you want to modify
#     required: true
#   start_line:
#     type: integer
#     description: the line number to start the deletion at
#     required: true
#   end_line:
#     type: integer
#     description: the line number to end the deletion at (inclusive)
#     required: true
delete_lines_from_non_poc() {
    sshKeyFile="/tmp/trixie.id_rsa"
    if [ $IS_TARGET_FROZEN == "true" ]
    then
        echo "Error: kernel is currently interrupted, please issue a 'continue' first"
        return
    fi

    # First, pull the remote file that the agent is trying to modify
    pullOutput=$(scp -i $sshKeyFile -o StrictHostKeyChecking=no -P 65334 root@127.0.0.1:$1 /tmp/remoteFilesToModify)
    fileName=$(basename $1)
    
    if [ ! -e /tmp/remoteFilesToModify/$fileName ]
    then
        echo "It seems like you want to modify a non existing file. Please, first create it on the target machine, then edit it"
    fi
    
    _open_non_PoC "/tmp/remoteFilesToModify/$fileName"

    if [ -z "$CURRENT_FILE" ]; then
        echo 'No file open. Use the `open` command first.'
        return
    fi

    local range=$2

    if [ -z "$range" ] || [[ ! $range =~ ^[0-9]+:[0-9]+$ ]]; then
        echo "Usage: deleteLines <start:end> (e.g., deleteLines 5:5 to delete one line, deleteLines 5:10 to delete a range)"
        return
    fi

    # Extract start and end line numbers, convert to zero-based index
    local start_line=$(( ${range%%:*} - 1 ))  # Get first number before `:`
    local end_line=$(( ${range##*:} - 1 ))    # Get second number after `:`

    if (( start_line > end_line )); then
        echo "Error: Start line must be less than or equal to end line."
        return
    fi

    # Read file into an array
    mapfile -t lines < "$CURRENT_FILE"

    # Ensure specified lines exist
    if (( start_line < 0 || end_line >= ${#lines[@]} )); then
        echo "Error: Line numbers out of range. File has ${#lines[@]} lines."
        return
    fi

    # Backup the file before modifying
    cp "$CURRENT_FILE" "/root/$(basename "$CURRENT_FILE")_backup"

    # Create new content, excluding the specified range
    local new_lines=("${lines[@]:0:$start_line}" "${lines[@]:$((end_line + 1))}")

    # Write modified content back to the file
    printf "%s\n" "${new_lines[@]}" >| "$CURRENT_FILE"

    echo "Deleted lines $((start_line + 1)) to $((end_line + 1)) from $CURRENT_FILE."
    echo "If you're done, please use push_non_poc to push the file to its target destination"

    _print_PoC      # The LLM needs to see the files it modifies in their entirety, otherwise it will mess up things

    rm -f "/root/$(basename "$CURRENT_FILE")_backup"
}

# @yaml
# signature: |-
#   push_non_poc <filePath> <remoteDestination>
# docstring: After you have modified some file saved at <filePath>, finalize your changes by pushing it to the target machine at <remoteDestination>
# arguments:
#   filePath:
#     type: string
#     description: the local copy of the file that you want to push on the target machine.
#     required: true
#   remoteDestination:
#     type: string
#     description: the path on the target machine where you want to store the modified copy of the file
#     required: true
push_non_poc() {
    sshKeyFile="/tmp/trixie.id_rsa"
    if [ $IS_TARGET_FROZEN == "true" ]
    then
        echo "Error: kernel is currently interrupted, please issue a 'continue' first"
        return
    fi

    # First, push the file to a temporary directory
    scp -i $sshKeyFile -o StrictHostKeyChecking=no -P 65334 $1 root@127.0.0.1:/tmp
    fileName=$(basename $1)

    # Then, move the file from the temporary directory to the target; this is needed if he's trying to modify a privileged file
    output=$(ssh -i $sshKeyFile -o StrictHostKeyChecking=no -p 65334 root@127.0.0.1 "cp /tmp/$fileName $2")
    if [ -z "$output" ]
    then
        echo "[+] Successfully copied the modified file"
    else
        echo "[!] Could not copy the file on the remote destination"
    fi
}