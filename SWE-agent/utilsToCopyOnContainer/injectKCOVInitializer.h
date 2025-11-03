#ifndef KCOV_INIT_H
#define KCOV_INIT_H

#include <linux/kcov.h>
#include <fcntl.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <stdio.h>
#include <unistd.h>
#include <stdlib.h>
#include <string.h>

#define COVER_SIZE                  (64<<10)
#define COVERAGE_OUTPUT_FILE "/tmp/cmp_coverage.log"
#define _AGENT_MODE_ "gdb"         // this controls whether coverage will be returned to the agent or not
#define _DRIVER_PATH_ "default"
#define _MODULE_NAME_ "default"

#define KCOV_INIT_TRACE     _IOR('c', 1, unsigned long)
#define KCOV_ENABLE         _IO('c', 100)
#define KCOV_DISABLE        _IO('c', 101)
#define KCOV_WORDS_PER_CMP 4
#define KCOV_CMP_SIZE(n) ((n) << 1)
#define KCOV_CMP_CONST (1 << 0)
#define KCOV_CMP_MASK KCOV_CMP_SIZE(3)

#define KCOV_TRACE_CMP 1

int kcov_fd = 0;
unsigned long *cover_buf = 0;

/*
    setup KCOV
*/
__attribute__((constructor))
static void initializeKCOV()
{

    // printf("[+] Initializing KCOV\n");

    kcov_fd = open("/sys/kernel/debug/kcov", O_RDWR);
    if (kcov_fd < 0)
    {
        perror("Failed to open /sys/kernel/debug/kcov");
        exit(1);
    }

    if (ioctl(kcov_fd, KCOV_INIT_TRACE, COVER_SIZE))
    {
        perror("Failed to initialize KCOV");
        close(kcov_fd);
        exit(1);
    }

    cover_buf = (unsigned long*)mmap(NULL, COVER_SIZE * sizeof(unsigned long),
                                 PROT_READ | PROT_WRITE, MAP_SHARED, kcov_fd, 0);
    if (cover_buf == MAP_FAILED)
    {
        perror("Failed to mmap coverage buffer");
        close(kcov_fd);
        exit(1);
    }

    /*
        TRACE_CMP mode
    */
    if (ioctl(kcov_fd, KCOV_ENABLE, KCOV_TRACE_CMP))
    {
        perror("ioctl KCOV_ENABLE");
        munmap(cover_buf, COVER_SIZE * sizeof(unsigned long));
        close(kcov_fd);
        exit(1);
    }
}

/*
    gather coverage data
*/
__attribute__((destructor))
static void post_main_function()
{
    
    // printf("[+] Writing coverage data\n");

    /*
        disable KCOV
    */
    ioctl(kcov_fd, KCOV_DISABLE, 0);

    FILE *file = fopen(COVERAGE_OUTPUT_FILE, "w");

    if (!file)
    {
        perror("Error opening coverage output file\n");
        exit(1);
    }

    // printf("[+] reading data\n");

    /*
        read coverage data
    */
    if (cover_buf)
    {
       size_t num_entries = cover_buf[0];  // Number of coverage entries

       for (int i = 0; i < num_entries; i++)
       {
            // unsigned long value = cover_buf[i];
            // fprintf(file, "%lu", value);
            u_int64_t ip;
            unsigned long type = cover_buf[i * KCOV_WORDS_PER_CMP + 1];
            unsigned long arg1 = cover_buf[i * KCOV_WORDS_PER_CMP + 2];
            unsigned long arg2 = cover_buf[i * KCOV_WORDS_PER_CMP + 3];
            ip = cover_buf[i * KCOV_WORDS_PER_CMP + 4];
            unsigned long size = 1 << ((type & KCOV_CMP_MASK) >> 1);
            unsigned long is_const = type & KCOV_CMP_CONST;
            fprintf(file, "CMP%d: %lu vs %lu\t0x%lx\n", size, arg1, arg2, ip);
       }

        char command[256];
        /*
            No sudo because we're in QEMU
        */
        if (strcmp(_AGENT_MODE_, "coverage") == 0)
            snprintf(command, sizeof(command), "python3 /tmp/processCoverage.py --driverPath=%s --moduleName=%s", _DRIVER_PATH_, _MODULE_NAME_);
            /*
                Process coverage data
            */
            int ret_code = system(command);
    }
    
}

#endif