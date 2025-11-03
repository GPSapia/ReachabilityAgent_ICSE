import sys
import os
import argparse

def getSizeAndLoadAddress(moduleName):
    try:
        with open("/proc/modules", "r") as file:
            for line in file:
                fields = line.split()
                if len(fields) < 6:
                    continue  # Skip malformed lines

                if fields[0] == moduleName:  # Check if module matches
                    size = int(fields[1])  # Second column (size in bytes)
                    load_address = fields[5]  # Last column (load address)
                    return size, int(load_address, 16)

    except FileNotFoundError:
        print("Error: /proc/modules not found")
    except Exception as e:
        print(f"Error: {e}")

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Script with optional argument")

    parser.add_argument("--moduleName", metavar="moduleName", type=str, help="Name of the target loadable kernel module")

    args = parser.parse_args()

    procModResults = getSizeAndLoadAddress(args.moduleName)

    if (procModResults is not None):
        module_memory_size, module_load_address = procModResults
        print(module_load_address)
    else:
        print("not found")