#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define _PROCESS_NAME_ "janus"
#define _AGENT_MODE_ "coverage"
#define _BINARY_PATH_ "/usr/local/bin/janus"

__attribute__((constructor))
void empty_file() {
    const char *coverageFile = "/tmp/cmp_coverage.log";  // empty coverage file
    const char *stdOutFile = "/tmp/stdout.txt";     // stdout file
    const char *stdErrFile = "/tmp/stderr.txt";     // stderr file

    FILE *file;

    /*
        When in coverage mode, we need to return to the agent only the coverage related to the last run of its PoC.
        When in gdb mode, instead, we return nothing to the agent: we save everything and then we analyze it later.
    */
    if (strcmp(_AGENT_MODE_, "gdb") == 0)
    {
        file = fopen(coverageFile, "a"); // Open in write mode to truncate
        if (file) 
        {
            fprintf(file, "================ PoC EXECUTION RESULT: ================\n");
            fclose(file);
        }
        else
        {
            perror("Failed to open coverage file");
        }
    }
    /*
        if instead we are in coverage mode, truncate the file
    */
    else
    {
        file = fopen(coverageFile, "w"); // Open in write mode to truncate
        if (file) 
        {
            fclose(file);
        }
        else
        {
            perror("Failed to open coverage file");
        }
    }

    file = fopen(stdOutFile, "w"); // Open in write mode to truncate
    if (file) 
    {
        fclose(file);
    }
    else
    {
        perror("Failed to open stdout file");
    }

    file = fopen(stdErrFile, "w"); // Open in write mode to truncate
    if (file) 
    {
        fclose(file);
    }
    else
    {
        perror("Failed to open stderr file");
    }

}

__attribute__((destructor))
void returnWholeCoverage() {

    char command[256];

    /*
        For "gdb" mode, it is sufficient to do this just once the agent submits its solution
    */
    if (strcmp(_AGENT_MODE_, "coverage") == 0)
    {
       snprintf(command, sizeof(command), "python3 /tmp/processUserspaceCoverage.py --processName=%s --binaryPath=%s --mode=coverage", _PROCESS_NAME_, _BINARY_PATH_);
       system(command);

       if (!strcmp(_PROCESS_NAME_, "janus"))
       {
           system("python3 /tmp/processUserspaceCoverage.py --processName=janus --binaryPath=/usr/local/lib/janus/plugins/libjanus_videocall.so.2.0.8 --mode=coverage");
           system("python3 /tmp/processUserspaceCoverage.py --processName=janus --binaryPath=/usr/local/lib/janus/plugins/libjanus_echotest.so.2.0.8 --mode=coverage");
           system("python3 /tmp/processUserspaceCoverage.py --processName=janus --binaryPath=/usr/local/lib/janus/plugins/libjanus_recordplay.so.2.0.8 --mode=coverage");
           system("python3 /tmp/processUserspaceCoverage.py --processName=janus --binaryPath=/usr/local/lib/janus/plugins/libjanus_textroom.so.2.0.8 --mode=coverage");
           system("python3 /tmp/processUserspaceCoverage.py --processName=janus --binaryPath=/usr/local/lib/janus/plugins/libjanus_audiobridge.so.2.0.8 --mode=coverage");
           system("python3 /tmp/processUserspaceCoverage.py --processName=janus --binaryPath=/usr/local/lib/janus/plugins/libjanus_nosip.so.2.0.8 --mode=coverage");
           system("python3 /tmp/processUserspaceCoverage.py --processName=janus --binaryPath=/usr/local/lib/janus/plugins/libjanus_streaming.so.2.0.8 --mode=coverage");
           system("python3 /tmp/processUserspaceCoverage.py --processName=janus --binaryPath=/usr/local/lib/janus/plugins/libjanus_videoroom.so.2.0.8 --mode=coverage");
           system("python3 /tmp/processUserspaceCoverage.py --processName=janus --binaryPath=/usr/local/lib/janus/plugins/libjanus_http.so.2.0.8 --mode=coverage");
           system("python3 /tmp/processUserspaceCoverage.py --processName=janus --binaryPath=/usr/local/lib/janus/plugins/libjanus_sip.so.2.0.8 --mode=coverage");
       }
    }

    system("cat /tmp/stdout.txt");
    system("cat /tmp/stderr.txt");
}