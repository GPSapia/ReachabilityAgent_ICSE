import sys
import os
import argparse

def get_module_base(pid: int, module_name: str) -> str:
    """
    Get the base address of a module in a given process.

    :param pid: Process ID.
    :param module_name: Name of the module (e.g., "libc.so.6").
    :return: Base address as a hex string (e.g., "0x7f8c4b000000"), or None if not found.
    """
    maps_path = f"/proc/{pid}/maps"

    if not os.path.exists(maps_path):
        print(f"Error: Process {pid} does not exist.")
        return None

    try:
        with open(maps_path, "r") as f:
            for line in f:
                parts = line.split()
                if len(parts) >= 6 and parts[5] == module_name:
                    base_addr = parts[0].split('-')[0]
                    return f"0x{base_addr}", parts[4]
    except Exception as e:
        print(f"Error reading {maps_path}: {e}")
    if (".so" not in module_name):
        print(f"Module '{module_name}' not found in process {pid}.")
    return None

def get_pid(process_name: str) -> int:
    """
    Get the PID of a process by its name.

    :param binaryPath: The name of the process (e.g. "janus")
    :return: The PID as an integer, or None if not found.
    """
    try:
        # Iterate through all processes in /proc
        for pid in os.listdir("/proc"):
            if pid.isdigit():
                cmd_path = f"/proc/{pid}/cmdline"
                try:
                    with open(cmd_path, "r") as f:
                        cmdline = f.read().split("\x00")[0]  # Read first part (executable name)
                        if cmdline and process_name in cmdline:
                            return int(pid)
                except FileNotFoundError:
                    continue  # Process may have exited
                except Exception as e:
                    print(f"Error reading {cmd_path}: {e}")
    except Exception as e:
        print(f"Error accessing /proc: {e}")

    print(f"Process '{process_name}' not found.")
    return None

if __name__ == "__main__":
    if len(sys.argv) < 3:
        print("Usage: python gdbRetrieveBaseAddress.py <processName> <moduleName>")
        sys.exit(1)

    parser = argparse.ArgumentParser(description="Process command-line arguments.")
    parser.add_argument("--processName", type=str, required=False, help="Process name")
    parser.add_argument("--moduleName", type=str, required=False, help="Module whose base address you want to retrieve")
    parser.add_argument("--checkRunning", action="store_true", help="Run this script just to check whether the process to debug is actually running on the system")

    args = parser.parse_args()

    pid = get_pid(args.processName)

    retval = get_module_base(pid, args.moduleName)
    if (retval is not None):
        hex_offset, modulesize = retval
        print(hex_offset)
    else:
        if (args.checkRunning):
            print("Not running")
        else:
            print("Not found")