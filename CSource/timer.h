#include <stdbool.h>
typedef struct { double elapsed,last; bool paused; } Clock;
double advance(Clock *s,double now,double idle,double work,double rest,bool detect,bool visible);
