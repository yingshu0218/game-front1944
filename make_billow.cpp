// Offline optical data for the blast shader, no external textures.
// c++ -std=c++17 -O3 -fopenmp make_billow.cpp -o /tmp/billow
// /tmp/billow | ffmpeg -v error -f rawvideo -pixel_format rgba -video_size 768x768 -i - -frames:v 1 -y game/assets/billow.png
// Bake four small 3D clouds. R directional lighting, G turbulence,
// B optical depth of the hot interior, A particle coverage.
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstdint>
#include <random>
#include <vector>

namespace {
constexpr int W=384, Z=144;
constexpr float step=2.f/Z;
float grid[64*64*64];
unsigned char pixels[W*W*4*4];
float sat(float a){return std::clamp(a,0.f,1.f);}
float ease(float t){return t*t*(3-2*t);}
float mix(float a,float b,float w){return a+(b-a)*w;}
float noise(float x,float y,float z){
    int i=std::floor(x),j=std::floor(y),k=std::floor(z);
    x=ease(x-i);y=ease(y-j);z=ease(z-k);
    auto row=[&](int yy,int zz){
        const float *v=grid+64*((yy&63)+64*(zz&63));
        return mix(v[i&63],v[(i+1)&63],x);
    };
    return mix(mix(row(j,k),row(j+1,k),y),mix(row(j,k+1),row(j+1,k+1),y),z);
}
struct Sphere{float x,y,z,r;};
void bake(int tile){
    std::mt19937 rng(3991+71*tile);
    auto rand01=[&](){return float(rng()>>8)/16777216.f;};
    std::vector<Sphere> foam{{0,0,0,.55f}};
    for(int i=0;i<29;++i){
        float h=rand01()*1.85f-.86f,a=i*2.4f+rand01()*.61f;
        float r=.14f+rand01()*.221f;
        float d=.71f+rand01()*.14f-r*.77f;
        float s=d*std::sqrt(1.f-h*h);
        foam.push_back({std::cos(a)*s,std::sin(a)*s,h*d,r});
    }
    std::vector<float> density(W*W*Z);
    std::vector<uint8_t> grain(W*W*Z);
    #pragma omp parallel for schedule(dynamic)
    for(int k=0;k<Z;++k)for(int j=0;j<W;++j)for(int i=0;i<W;++i){
        int id=i+W*(j+W*k);
        float x=(2.f*i+1)/W-1,y=(2.f*j+1)/W-1,z=(k+.5f)*step-1;
        float rr=x*x+y*y+z*z;
        if(rr>1)continue;
        float u=x*4.4f+tile*11.f,v=y*4.4f,w=z*4.4f;
        float a=x+.093f*noise(u,v,w);
        float b=y+.096f*noise(w+21,u,v);
        float c=z+.088f*noise(v,w,u+31);
        float dist=1;
        for(auto f:foam){
            float dx=a-f.x,dy=b-f.y,dz=c-f.z;
            dist=std::min(dist,std::sqrt(dx*dx+dy*dy+dz*dz)-f.r);
        }
        if(dist>.2f)continue;
        float f=noise(u*2,v*2,w*2)+.54f*noise(v*4,w*4,u*4)
                 +.32f*noise(w*8,u*8,v*8)+.19f*noise(v*17,u*17,w*17)
                 +.11f*noise(w*35,v*35,u*35);
        float power=tile==3?.123f:.068f;
        float rho=sat(.49f+(power*f-dist)*(tile==3?5.2f:10.f));
        density[id]=rho*rho*sat((.936f-rr)*14);
        grain[id]=uint8_t(255*sat(.5f+.44f*f));
    }
    #pragma omp parallel for
    for(int j=0;j<W;++j)for(int i=0;i<W;++i){
        float t=1,lit=0,turb=0,core=0;
        for(int k=Z-1;k>=0 && t>.005f;--k){
            int id=i+W*(j+W*k);
            if(!density[id])continue;
            // Trace from each sample toward the upper left key light.
            float shadow=0;
            for(int m=1;m<=30;++m){
                int x=i-4*m,y=j-6*m,h=k+m;
                if(x<0||y<0||h>=Z)break;
                shadow+=density[x+W*(y+W*h)];
                if(shadow>=10)break;
            }
            float a=1-std::exp(-density[id]*step*(tile==3?10.f:24.f));
            float light=.78f*std::exp(-shadow*.29f)+.22f*std::exp(-shadow*.07f);
            lit+=a*t*light;
            turb+=a*t*grain[id]/255.f;
            core+=a*t*sat(k*step-.84f);
            t*=1-a;
        }
        float w=1/std::max(.001f,1-t);
        auto p=pixels+4*(i+tile%2*W+W*2*(j+tile/2*W));
        p[0]=uint8_t(255*sat(lit*w));
        p[1]=uint8_t(255*sat(turb*w));
        p[2]=uint8_t(255*sat(core*w));
        p[3]=uint8_t(255*sat(1-t));
    }
}
}
int main(){
    std::mt19937 rng(196);
    for(auto &g:grid)g=float(rng()>>8)/8388608.f-1;
    for(int i=0;i<4;++i)bake(i);
    return std::fwrite(pixels,1,sizeof pixels,stdout)==sizeof pixels ? 0:1;
}
