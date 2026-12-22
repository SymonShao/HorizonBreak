#include "timer.h"
#include <assert.h>
int main(void) {
    Clock c={0};
    assert(advance(&c,60,0,2700,180,true,false)==60);
    assert(advance(&c,120,179,2700,180,true,false)==1);
    assert(advance(&c,121,180,2700,180,true,false)==5 && c.elapsed==0);
    assert(advance(&c,122,0,2700,180,true,true)==1);
    c.paused=true;
    assert(advance(&c,150,0,2700,180,true,false)<0 && c.elapsed==1);
    c.paused=false;
    assert(advance(&c,2848,9999,2700,180,false,false)==1);
    assert(advance(&c,2849,9999,2700,180,false,false)==0);
}
