import sys
import subprocess
import argparse
import os

# The whole point of this script is to fill the data structures below so that the LLM agent can use them to guide itself through the program

'''
    Every entry here is:

        <offsetInExecutable, list [(operand1, operand2), ...]>
'''
addressDict = {}

'''
    Every entry here is:

        <function, list [(sourceLine, (operand1, operand2)), ...]>
'''
comparisonDict = {}

coverageLogPath = "/tmp/cmp_coverage.log"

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
    print(f"Module '{module_name}' not found in process {pid}.")
    return None

def get_pid(process_name: str) -> int:
    """
    Get the PID of a process by its name.

    :param process_name: The name of the process (e.g., "bash", "nginx").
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

'''
    Extract a list from a line of the coverage log file for further processing
    In particular, here we extract the address and the comparison operands
'''
def processLogLine(line, hex_offset):
    # Split on spaces first, then handle the last word separated by a tab
    parts = line.rsplit("\t", 1)  # Splitting on the last tab occurrence
    words = parts[0].split()  # Splitting the rest of the words by space

    if len(words) < 4 or len(parts) < 2:
        return None  # Skip malformed lines

    originalAddress = int(parts[1].strip(), 16)  # Convert hex key to integer; this is the address
    adjustedAddress = originalAddress - hex_offset
    
    key = f"{adjustedAddress:X}"
    value1 = words[1]  # Second word as integer; first comparison operand
    value2 = words[3]  # Fourth word as integer; second comparison operand

    return key, (value1, value2)

'''
    Add entries to `addressDict`
'''
def addToAddressDict(coverageFileLine):
    address, compOperands = coverageFileLine
    if address not in addressDict:
        addressDict[address] = []
    addressDict[address].append(compOperands)

#
#       ================= AGENT API =================
#
'''
    Given a function name, return the branch conditions that were executed, with the values of the involved variables
'''
def getComparisonsByFunction(functionName):

    if (functionName not in comparisonDict):
        return
    
    comparisonsInfunc = comparisonDict[functionName]
    
    print(functionName, end=" coverage:\n\n")


    for cmp in comparisonsInfunc:
        print("comparison at: ", end="")
        print(cmp[1], end="\n")
        print("with operands: ", end="")
        print(cmp[2], end="\n\n")

    '''
    for cmp in comparisonsInfunc:
        # pass
        print(cmp[0], end="")
        print(" ------> ", end="")
        print(cmp[1][1], end="\n\n")
    '''
'''
    Return the list of functions that were executed when sending the latest input
    Depending on the mode, the output will be printed to stdout so that the agent will get it ("coverage" mode) or to a file ("gdb" mode)
'''
def getTotalCoverage(mode):
    if (mode == "coverage"):
        for key in comparisonDict:
            # pass
            print(key)
            print("\n")
    # gdb
    else:
        outputFile = "/tmp/covInfo.txt"
        with open(outputFile, "a") as file:
            file.write(f"PoC EXECUTION RESULT:\n")
            for key in comparisonDict:
                file.write(key)
                file.write("\n")
            file.write("\n\n====================================\n\n")

#
#       ================= END OF AGENT API =================
#

def main(hex_offset, modulesize, binaryPath, byFunc, mode):
    # open the file where raw coverage data was recorded
    with open(coverageLogPath, "r", encoding="utf-8") as file:
        # go over coverage raw data
        for line in file:
            # From each line of coverage, extract the address and the value of the comparison operands
            line = line.strip()  # Remove leading/trailing whitespace
            processedLine = processLogLine(line, hex_offset)
            
            if (processedLine):
                address, _ = processedLine
                # Here check whether the address is within the range of the module we're processing (i.e. coverage might refer to some other module, in which case addr2line will fail)
                if (int(address, 16) > 0 and int(address, 16)-hex_offset < int(modulesize)):
                    addToAddressDict(processedLine)
    
    offsetsList = []
    
    '''
        I could process `addressDict` linearly, but is more efficient for addr2line to receive all the addresses at once
    '''
    for offset in addressDict:
        if (int(offset, 16) > 0):
            offsetsList.append(offset)
    
    resolvedComparisons = subprocess.check_output(f"addr2line -e {binaryPath} {offsetsList} -f -a 2>/dev/null", shell=True, text=True)

    '''
        resolvedComparisons will be a series of entries like the following:
            0xaddress
            functionName
            sourceFile:line
    '''
    lines = resolvedComparisons.splitlines()
    addressDictItems = list(addressDict.items())

    functionWasResolved = False
    curFunc = ""
    addressDictIndex = 0

    grouped_lines = []

    for i in range(0, len(lines), 3):
            # Get the current group of three lines
            group = lines[i:i+3]
            
            # Strip newline characters from each line in the group
            group = [line.strip() for line in group]
            
            # Append the group to the array
            grouped_lines.append(group)

    for entry in grouped_lines:
        if (entry[1] == "??"):
            pass
        elif (entry[1] not in comparisonDict):
            comparisonDict[entry[1]] = [(entry[0].lstrip('0x').lstrip('0').upper(), entry[2], addressDict[entry[0].lstrip('0x').lstrip('0').upper()])]
        else:
            comparisonDict[entry[1]].append((entry[0].lstrip('0x').lstrip('0').upper(), entry[2], addressDict[entry[0].lstrip('0x').lstrip('0').upper()]))
    
    '''
    for entry, pair in comparisonDict.items():
        print(entry, end=": ")
        print(pair)
        print("\n\n")
    '''

    '''
        The first line is a function name (unless "??" is there, which means that addr2line was not able to resolve it)
        The second line is the code line where the comparison occurs
    
    for i, line in enumerate(lines, start=1):
        # This is the case where we are processing the comparison operands
        if i % 2 == 0 and functionWasResolved:
            functionWasResolved = False
            addressDictIndex += 1               # Needed to retrieve the corresponding comparison operands
            if ("??" not in curFunc):
                comparisonDict[curFunc].append((line, addressDictItems[addressDictIndex]))
            

        else:
            if ("??" not in line):
                functionWasResolved = True
                if (line not in comparisonDict):
                    comparisonDict[line] = []
            curFunc = line
    '''

    # for item, coverage in comparisonDict.items():
        # print(item, coverage)
        # print()
    
    if (byFunc is not None):
        getComparisonsByFunction(byFunc)

    else:
        getTotalCoverage(args.mode)



if __name__ == "__main__":
    if len(sys.argv) < 3:
        print("Usage: python script.py <processName> <binaryPath>")
        sys.exit(1)

    parser = argparse.ArgumentParser(description="Process command-line arguments.")
    parser.add_argument("--byFunc", type=str, required=False, help="Specify the function for which you want to get coverage")
    parser.add_argument("--processName", type=str, required=False, help="Specify the target process name")
    parser.add_argument("--binaryPath", type=str, required=True, help="Specify the path of the target binary")
    parser.add_argument("--mode", type=str, default="coverage", help="Specify either 'gdb' or 'coverage'")

    args = parser.parse_args()

    binaryPath = args.binaryPath

    byFunc = args.byFunc

    pid = get_pid(args.processName)

    retval = get_module_base(pid, binaryPath)
    if (retval is not None):
        hex_offset, modulesize = retval
        hex_offset = int(hex_offset, 16)
        main(hex_offset, modulesize, binaryPath, byFunc, args.mode)