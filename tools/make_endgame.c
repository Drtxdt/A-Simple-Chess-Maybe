/* Development-only table extraction. Fathom is MIT licensed (see provenance). */
#include "fathom/src/tbprobe.c"
#include <time.h>

int main(int argc, char **argv) {
    if (argc != 3 || !tb_init(argv[1]) || TB_LARGEST < 4) return 2;
    const int triangle[10] = {0,1,2,3,9,10,11,18,19,27};
    size_t length = 2*10*64*64*64;
    unsigned char *data = malloc(length);
    memset(data,255,length);
    unsigned valid=0;
    clock_t start = clock();
    for (int w=0; w<10; w++) {
        int wk=triangle[w];
        for (int bk=0; bk<64; bk++) {
            if (abs(wk%8-bk%8)<=1 && abs(wk/8-bk/8)<=1) continue;
            for (int b=0; b<64; b++) {
                if (b==wk || b==bk) continue;
                for (int n=0; n<64; n++) {
                    if (n==wk || n==bk || n==b) continue;
                    uint64_t weak=UINT64_C(1)<<wk, strong=UINT64_C(1)<<bk;
                    uint64_t bishop=UINT64_C(1)<<b, knight=UINT64_C(1)<<n;
                    for(int turn=0; turn<2; turn++) {
                        Pos pos={weak,strong|bishop|knight,weak|strong,0,0,bishop,knight,0,0,0,(bool)turn};
                        if (!is_valid(&pos)) continue;
                        int success=1, dtz=probe_dtz(&pos,&success);
                        if (!success || abs(dtz)>253) { fprintf(stderr,"Probe failed\n"); return 3; }
                        size_t index=(turn*10+w)*262144+bk*4096+b*64+n;
                        data[index]=dtz==0?0:abs(dtz)+1;
                        valid++;
                    }
                }
            }
        }
        printf("%d/10: %u positions, %.1fs\n",w+1,valid,(double)(clock()-start)/CLOCKS_PER_SEC);
        fflush(stdout);
    }
    FILE *file=fopen(argv[2],"wb");
    if(!file || fwrite(data,1,length,file)!=length) return 4;
    fclose(file); free(data); tb_free();
    return 0;
}
