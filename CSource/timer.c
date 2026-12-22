#include "timer.h"
#include <math.h>
// Return the next wake-up delay. Zero starts a break, negative means paused.
double advance(Clock *s,double now,double idle,double work,double rest,bool detect,bool visible) {
    double dt=fmax(0,now-s->last);
    s->last=now;
    if(s->paused) return -1;
    if(detect && idle>=rest) s->elapsed=0;
    else s->elapsed+=dt;
    double left=work-s->elapsed;
    if(left<=0) return 0;
    double step=visible || left<=60 ? 1 : 60;
    double delay=left-(ceil(left/step)-1)*step;
    if(detect) delay=idle>=rest ? fmin(5,rest/4) : fmin(delay,rest-idle);
    return fmax(.02,delay);
}
