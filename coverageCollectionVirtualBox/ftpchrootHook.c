#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <dlfcn.h>
#include <unistd.h>
#include <sys/mount.h>
#include <errno.h>
#include <string.h>
#include <limits.h>
#include <sys/stat.h>
#include <sys/types.h>

/*
    Compile with:

        clang -shared -fPIC -o ftpchrootHook.so ftpchrootHook.c -ldl
    
    Start proftpd with:

        LD_PRELOAD=/tmp/ftpchrootHook.so /opt/proftpd/proftpd/proftpd -d10 > /tmp/stdout.txt 2> /tmp/stderr.txt

*/

/*
    Helper function, called before the bind mount
*/
void ensure_dir(const char *path)
{
    struct stat st;
    if (stat(path, &st) == -1)
    {
        mkdir(path, 0755);
    }
}


// Override chroot
int chroot(const char *path)
{
    fprintf(stderr, "[ftpchrootHook] Intercepted chroot('%s')\n", path);

    /*
        Retrieve the real system call
    */
    int (*real_chroot)(const char *) = dlsym(RTLD_NEXT, "chroot");
    if (!real_chroot)
    {
        fprintf(stderr, "[ftpchrootHook] Failed to resolve real chroot: %s\n", dlerror());
        return -1;
    }

    /*
        Construct full chrooted tmp path
        For example:

            /srv/ftp/tmp
        
        This will be accessible inside the chroot, so that the coverage file can be used
    */
    char new_tmp_path[PATH_MAX];
    snprintf(new_tmp_path, sizeof(new_tmp_path), "%s/tmp", path);

    // Ensure chroot's /tmp directory exists
    ensure_dir(new_tmp_path);

    // Bind-mount the host's /tmp into the chroot's /tmp
    if (mount("/tmp", new_tmp_path, NULL, MS_BIND, NULL) != 0)
    {
        fprintf(stderr, "[ftpchrootHook] Failed to bind-mount /tmp to %s: %s\n",
                new_tmp_path, strerror(errno));
        return -1;
    }

    fprintf(stderr, "[ftpchrootHook] Bind-mounted /tmp into chroot at %s\n", new_tmp_path);

    // Now do the real chroot
    // thanks to the bind mount, now coverage can be written
    int ret = real_chroot(path);
    if (ret != 0)
    {
        perror("[ftpchrootHook] real chroot failed");
        return ret;
    }

    return 0;
}