## Usage

The output of this tool is a list of functions that will be targeted by the agent, along with the corresponding stack trace.

```
./extractAgentTargets -p=/path/to/compile_commands.json --numTargets=5
```

Optionally, you can choose to exclude targets whose stacktrace include `main()` and/or to exclude targets that are likely entry points themselves:

```
./extractAgentTargets -p=/path/to/compile_commands.json --numTargets=5 --excludeMain --excludeEntryPoints
```
