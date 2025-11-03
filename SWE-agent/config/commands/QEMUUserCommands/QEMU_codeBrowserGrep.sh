# @yaml
# signature: search_macro_definition <macro_name>
# docstring: search places in the whole kernel codebase where a macro is defined
# arguments:
#   macro_name:
#     type: string
#     description: macro whose definition you're searching
#     required: true
search_macro_definition() {
    # Check if an argument is provided
    if [ "$#" -ne 1 ]; then
        echo "Usage: search_macro_definition <Macro_Name>"
        return 1
    fi
}

# @yaml
# signature: search_struct_definition <type_name>
# docstring: search places in the whole kernel codebase where a struct with a given name is defined;
# arguments:
#   type_name:
#     type: string
#     description: struct whose definition you're searching
#     required: true
search_struct_definition() {
    # Check if an argument is provided
    if [ "$#" -ne 1 ]; then
        echo "Usage: search_struct_definition <type_name>"
        return 1
    fi
}

# @yaml
# signature: search_function_definition <function_name>
# docstring: search places in the whole kernel codebase where a function with a given name is defined; if you know what you're looking for, I strongly suggest using this instead of scrolling.
# arguments:
#   function_name:
#     type: string
#     description: function whose definition you're searching
#     required: true
search_function_definition() {
    # Check if an argument is provided
    if [ "$#" -ne 1 ]; then
        echo "Usage: search_function_definition <function_name>"
        return 1
    fi
}