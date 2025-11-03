typedef struct {
 unsigned char *buff;
 size_t size;
} OutputVals;

__attribute__((noinline)) __attribute__((used))
OutputVals hook(unsigned char* buf, size_t size)
{ 
    volatile char sink;
    if (size > 0) {
       sink = buf[0];
    }
  
    OutputVals vals;
    vals.buff = buf;
    vals.size = size; 
    return vals; 
}