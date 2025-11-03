import subprocess
import argparse
from collections import defaultdict
import re
import os

# Input file containing runtime PC addresses (one per line)
input_file = "/tmp/coverage_info.txt"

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

resolvedAddrDictionary = defaultdict(list)
resolvedAddr = []
pc_addresses = []
comparisonOperands = []
interestingComparisonOperands = []      # This is awful, but let's stick with this solution for now

# This is a map where each entry is as follows:
#
#   code_location -------> "functionName \n arguments"
#
comOpsCoverage = defaultdict(list)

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

# Function to check if an address belongs to the module
def is_in_module(address, module_load_address, module_memory_size):
    return address >= module_load_address and address <= module_load_address+module_memory_size


def processLogLine(line, module_load_address, module_memory_size):
    try:
        # Split on spaces first, then handle the last word separated by a tab
        parts = line.rsplit("\t", 1)  # Splitting on the last tab occurrence
        words = parts[0].split()  # Splitting the rest of the words by space

        if len(words) < 4 or len(parts) < 2:
            return None  # Skip malformed lines

        originalAddress = int(parts[1].strip(), 16)  # Convert hex key to integer; this is the address
        adjustedAddress = 0
        if (is_in_module(originalAddress, module_load_address, module_memory_size)):
            adjustedAddress = originalAddress - module_load_address
        
        if (adjustedAddress == 0):
            return None
        
        key = f"{adjustedAddress:X}"
        value1 = words[1]  # Second word as integer; first comparison operand
        value2 = words[3]  # Fourth word as integer; second comparison operand

        return key, (value1, value2)
    except Exception as e:
        return None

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
'''
def getTotalCoverage():
    for key in comparisonDict:
        # pass
        print(key)
        print("\n")

def main(module_load_address, module_memory_size, binaryPath, byFunc):

    if not os.path.exists(coverageLogPath):
        return

    # open the file where raw coverage data was recorded
    with open(coverageLogPath, "r", encoding="utf-8") as file:
        # go over coverage raw data
        for line in file:
            # From each line of coverage, extract the address and the value of the comparison operands
            line = line.strip()  # Remove leading/trailing whitespace
            processedLine = processLogLine(line, module_load_address, module_memory_size)
            if (processedLine):
                addToAddressDict(processedLine)
    
    offsetsList = []
    
    '''
        I could process `addressDict` linearly, but is more efficient for addr2line to receive all the addresses at once
    '''
    for offset in addressDict:
        offsetsList.append(offset)
        
    if (len(offsetsList) == 0):
        return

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
        if (int(group[0], 16) != 0):
            grouped_lines.append(group)
    
    for entry in grouped_lines:
        if (entry[1] == "??"):
            pass
        elif (entry[1] not in comparisonDict):
            comparisonDict[entry[1]] = [(entry[0].lstrip('0x').lstrip('0').upper(), entry[2], addressDict[entry[0].lstrip('0x').lstrip('0').upper()])]
        else:
            comparisonDict[entry[1]].append((entry[0].lstrip('0x').lstrip('0').upper(), entry[2], addressDict[entry[0].lstrip('0x').lstrip('0').upper()]))
    
    if (byFunc is not None):
        getComparisonsByFunction(byFunc)

    else:
        getTotalCoverage()
    

if __name__ == "__main__":

    parser = argparse.ArgumentParser(description="Script with optional argument")

    parser.add_argument("--byFunc", metavar="functionName", type=str, help="Specify a function name")
    parser.add_argument("--driverPath", metavar="driverPath", type=str, help="Specify the driver path")
    parser.add_argument("--moduleName", metavar="moduleName", type=str, help="Name of the target loadable kernel module")

    args = parser.parse_args()

    procModResults = getSizeAndLoadAddress(args.moduleName)

    if (procModResults is None):
        print("[!] Failed to process /proc/modules, exiting...")
        exit(1)
    
    module_memory_size, module_load_address = procModResults

    main(module_load_address, module_memory_size, args.driverPath, args.byFunc)
