#include <stdint.h>
#include <math.h>
#include <stdlib.h>

// Three neighbours on each side in a 7-tap, motion-gated temporal pass.
// Weight is shared across channels and rejected at occlusions. All samples
// are actual Cycles frames. The first and last frames are neighbours.
static inline float gate(const uint8_t *a,const uint8_t *b) {
    int r=a[2]-b[2], g=a[1]-b[1], blue=a[0]-b[0];
    float d=1.0f+(r*r+2*g*g+blue*blue)*(1.0f/704.0f);
    return 1.f/(d*d);
}
static inline int byte(float v){return (int)fmaxf(0.f,fminf(255.f,v+.5f));}
void finish(uint8_t *dest, int stride, int w,int h,const uint8_t **input){
    for(int y=0;y<h;y++){
        uint8_t *out=dest+y*stride;
        for(int x=0;x<w;x++,out+=4){
            int off=4*(y*w+x);
            const uint8_t *orig=input[3]+off;
            float colors[3]={orig[0],orig[1],orig[2]}, sum=1.f;
            for(int k=-1;k<=1;k+=2){
                float weight=1.f;
                for(int i=1;i<=3;i++){
                    const uint8_t *p=input[3+i*k]+off;
                    weight*=gate(orig,p);
                    float q=weight*(i==1?.85f:i==2?.55f:.26f);
                    for(int c=0;c<3;c++) colors[c]+=p[c]*q;
                    sum+=q;
                }
            }
            float b=colors[0]/sum,g=colors[1]/sum,r=colors[2]/sum;
            // Very gentle lift in midtones; keep white reflections white.
            float medium=(r+2*g+b)*.25f/255.f;
            float curve=1.17f-.163f*medium;
            out[0]=byte(b*curve);
            out[1]=byte(g*curve);
            out[2]=byte(r*curve*1.006f);
            out[3]=255;
        }
    }
}
