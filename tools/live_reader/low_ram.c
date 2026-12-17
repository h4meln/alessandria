// A separate, killable process for disposable Android emulators only.
// Never count its pages as reader memory. Leave room for Android services.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/system_properties.h>
#include <unistd.h>

static int available(void) {
    char line[120];
    int kb = 0;
    FILE *f = fopen("/proc/meminfo", "r");
    if (!f) return 0;
    while (fgets(line, sizeof(line), f))
        if (sscanf(line, "MemAvailable: %d kB", &kb) == 1) break;
    fclose(f);
    return kb/1024;
}

int main(void) {
    char prop[PROP_VALUE_MAX] = {0};
    __system_property_get("ro.kernel.qemu", prop);
    if (strcmp(prop, "1")) return 2;
    FILE *f = fopen("/proc/self/oom_score_adj","w");
    if (!f) return 3;
    fprintf(f, "980\n");
    if (fclose(f)) return 4;
    const int chunk = 8 * 1024 * 1024;
    void *blocks[96];
    int n = 0;
    for (int tick=0; tick<2000; tick++) {
        int free_mb=available();
        if (free_mb<190) break;
        if (free_mb<295 && n>0) munmap(blocks[--n],chunk);
        else if (free_mb>355 && n<96) {
            void *p=mmap(NULL,chunk,PROT_READ|PROT_WRITE,MAP_PRIVATE|MAP_ANONYMOUS,-1,0);
            if(p==MAP_FAILED) break;
            memset(p,n+1,chunk);
            blocks[n++]=p;
        }
        if (tick%50==0) {
            printf("time=%.1f heldMiB=%d availableMiB=%d\n",tick/10.,8*n,free_mb);
            fflush(stdout);
        }
        usleep(100000);
    }
    return 0;
}
