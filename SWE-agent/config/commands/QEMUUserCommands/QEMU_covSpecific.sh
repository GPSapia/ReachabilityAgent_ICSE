# @yaml
# signature: getCoverageByFunc <funcName>
# docstring: After you executed a PoC, you can use this command to check what lines where executed in function `funcName`. Use this if you want to debug a specific function
# arguments:
#   funcName:
#     type: string
#     description: the function whose coverage you want to retrieves
#     required: true
getCoverageByFunc() {
    if [ -z "$1" ]
    then
        echo "Usage: getCoverageByFunc <funcName>"
        return
    fi

    _debug_command "GET_COVERAGE_BY_NAME $1"
}

# @yaml
# signature: getWholeCoverage
# docstring: After you executed a PoC, you can use this command to check what lines were executed in the target module. Use this if you want a more high-level view of what are the effects of your PoC
getWholeCoverage() {

    _debug_command "GET_WHOLE_COVERAGE"
}