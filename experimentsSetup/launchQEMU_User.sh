#!/bin/bash

# Parse arguments
while [[ $# -gt 0 ]]; do
    case "$1" in
        --kernelPath)
            if [[ -n "$2" && ! "$2" =~ ^-- ]]; then
                KERNEL_PATH="$2"
                shift 2
            else
                echo "Error: --kernelPath requires a path to an executable"
                exit 1
            fi
            ;;
        *)
            echo "Unknown argument: $1"
            exit 1
            ;;
    esac
done

# Check if the executable path was provided
if [[ -z "$KERNEL_PATH" ]]; then
    echo "Error: --kernelPath argument is required"
    exit 1
fi

# Check if the qemu launcher exists and is executable
if [[ ! -x "$KERNEL_PATH/runQemu.sh" ]]; then
    echo "Error: '$KERNEL_PATH' is not an executable file or does not exist"
    exit 1
fi

# Launch the QEMU launcher
"$KERNEL_PATH/runQemu.sh . $KERNEL_PATH/image/"
