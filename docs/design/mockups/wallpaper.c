// Draws Marrow's two wallpapers: a porous lattice, like the inside of bone. Nothing in them comes from anywhere else.
// On a Mac: cc -O2 -o /tmp/wall wallpaper.c, then
//   /tmp/wall light.ppm 2400 1500 fbf6ee b7c3da 39457a f3a878 .8 2.4 5 .9 2.6 .4 .28
//   /tmp/wall dark.ppm 2400 1500 7d8fd6 2c3270 090a1c d9683f .8 2.4 5 .9 2.6 .4 .28
// and for each of the two: ffmpeg -i light.ppm -q:v 3 wallpaper-light.jpg
#include <stdio.h>
#include <stdlib.h>
#include <math.h>
#include <dispatch/dispatch.h>
typedef struct{float x,y,z;}v3;
static v3 v(float x,float y,float z){return(v3){x,y,z};}
static v3 add(v3 a,v3 b){return v(a.x+b.x,a.y+b.y,a.z+b.z);} static v3 mul(v3 a,float k){return v(a.x*k,a.y*k,a.z*k);}
static float dot(v3 a,v3 b){return a.x*b.x+a.y*b.y+a.z*b.z;} static v3 nrm(v3 a){return mul(a,1/sqrtf(dot(a,a)));}
static v3 mix(v3 a,v3 b,float t){return add(mul(a,1-t),mul(b,t));} static float cl(float x){return x<0?0:x>1?1:x;}
static float thick=.62f, S=1.f, F=.13f;
static float field(v3 p){ p=mul(p,S);
  p.x+=.55f*sinf(p.y*.37f+1.3f); p.y+=.45f*sinf(p.z*.31f); p.z+=.5f*sinf(p.x*.29f+.7f);
  float g=sinf(p.x)*cosf(p.y)+sinf(p.y)*cosf(p.z)+sinf(p.z)*cosf(p.x);
  return (fabsf(g+.25f)-thick)*.55f/S; }
static float hex(const char*s,int i){char b[3]={s[i*2],s[i*2+1],0};return powf(strtol(b,0,16)/255.f,2.2f);}
static v3 col(const char*s){return v(hex(s,0),hex(s,1),hex(s,2));}
int main(int c,char**a){ // out W H lit mid deep fog camx camy camz
  int W=atoi(a[2]),H=atoi(a[3]); v3 lit=col(a[4]),mid=col(a[5]),deep=col(a[6]),fog=col(a[7]);
  v3 o=v(atof(a[8]),atof(a[9]),atof(a[10])),L=nrm(v(-.55f,.75f,-.45f)); float zoom=atof(a[11]); S=atof(a[12]); F=atof(a[14]); thick=atof(a[13]);
  unsigned char*px=malloc(W*H*3);
  dispatch_apply(H,dispatch_get_global_queue(0,0),^(size_t y){for(int x=0;x<W;x++){v3 acc=v(0,0,0);
    for(int s=0;s<4;s++){float u=((x+(s&1)*.5f)-W*.5f)/H,w=-((y+(s>>1)*.5f)-H*.5f)/H;
      v3 d=nrm(v(u,w,zoom)); float ca=cosf(.42f),sa=sinf(.42f); d=v(d.x*ca+d.z*sa,d.y,-d.x*sa+d.z*ca);
      float t=.0f;int hit=0; v3 p=o; for(int i=0;i<260;i++){p=add(o,mul(d,t));float h=field(p);if(h<.0016f*(1+t)){hit=1;break;}t+=h*.7f;if(t>26)break;}
      v3 k=fog; if(hit){float e=.004f; v3 n=nrm(v(field(add(p,v(e,0,0)))-field(add(p,v(-e,0,0))),field(add(p,v(0,e,0)))-field(add(p,v(0,-e,0))),field(add(p,v(0,0,e)))-field(add(p,v(0,0,-e)))));
        float df=cl(dot(n,L)*.5f+.5f); float ao=0,q=1; for(int i=1;i<=5;i++){float r=.16f*i;ao+=q*(r-field(add(p,mul(n,r)))/.55f*.8f);q*=.62f;} ao=cl(1-.75f*ao);
        float sss=cl(field(add(p,mul(L,.5f)))+.45f); float rim=powf(cl(1+dot(n,d)),3);
        k=mix(deep,mid,cl(df*1.25f*ao+.1f*sss)); k=mix(k,lit,powf(cl(df*ao),2.6f)); k=add(k,mul(lit,.10f*rim*ao));
        k=mix(fog,k,expf(-t*F)); }
      acc=add(acc,k);} acc=mul(acc,.25f);
    float r[3]={acc.x,acc.y,acc.z}; for(int j=0;j<3;j++){float g=powf(cl(r[j]),1/2.2f)*255+((x*13+y*7+j*3)%8)/8.f; px[(y*W+x)*3+j]=g>255?255:g;}}});
  FILE*f=fopen(a[1],"wb");fprintf(f,"P6\n%d %d\n255\n",W,H);fwrite(px,3,W*H,f);fclose(f);}
