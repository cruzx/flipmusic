#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;
namespace Ink {
float hash(float2 p) {
    float3 q = fract(p.xyx * float3(.1031,.1030,.0973));
    q += dot(q,q.yzx+33.33);
    return fract((q.x+q.y)*q.z);
}
float noise(float2 p) {
    float2 a=floor(p), f=fract(p);
    f=f*f*(3.-2.*f);
    return mix(mix(hash(a),hash(a+float2(1,0)),f.x),
               mix(hash(a+float2(0,1)),hash(a+1.),f.x),f.y);
}
float cloud(float2 p) {
    float v=0.;
    for(int i=0;i<4;i++) {
        v+=noise(p)*(.55f/float(1<<i));
        p=float2(1.63*p.x-1.23*p.y,1.23*p.x+1.63*p.y)+7.1;
    }
    return v;
}
}
[[ stitchable ]] half4 liquidInk(float2 pos,half4 original,float2 size,float t,float2 tilt,half4 tint,float style,device const float *trail, int count) {
    float2 uv=pos/max(size,1.);
    float2 ratio=float2(1.,size.y/max(size.x,1.));
    float2 p=(uv-.5)*ratio;
    float swirl=0.;
    float2 flow=0.;
    for(int i=0;i+4<count;i+=5) {
        float age=trail[i+4];
        float2 d=(uv-float2(trail[i],trail[i+1]))*ratio;
        float2 velocity=float2(trail[i+2],trail[i+3])*ratio;
        // Preserve a defined wake, then gently diffuse and fade it to zero.
        float weight=exp(-dot(d,d)*75./(1.+age*.62)-age*.54)
                     *(1.-smoothstep(2.15,4.,age));
        float spin=sin(age*2.5+float(i)*.05+velocity.x)*.65+.85;
        flow+=weight*(float2(-d.y,d.x)*spin-velocity*.068+d*.36);
        swirl+=weight;
    }
    p+=flow/(1.+length(flow)*2.8);
    swirl=1.-exp(-swirl*1.55);
    t*=.58;
    float2 pull=tilt*float2(.34,.42);
    p-=pull*(.72+.28*sin(4.*p.y+3.*p.x+t));
    float2 q=p*3.1+float2(.12*t,-.24*t);
    float2 a=float2(Ink::cloud(q),Ink::cloud(q+float2(5.4,.14*t)))-.5;
    float2 b=q+2.65*a;
    float n=Ink::cloud(b+float2(0,.12*t));
    float f=Ink::cloud(b+2.1*n+float2(4.,-.17*t));
    float2 center=float2(-.47*cos(.85*t),.42*sin(1.12*t));
    float lean=saturate(length(tilt));
    center=mix(center,tilt*float2(.48,.40),lean);
    float dist=length((uv-.5-center)*float2(1,1.25)+.34*a);
    float density=.52-dist+.12*lean+.52*(f-.5)+.23*sin(t*1.7)+.42*swirl;
    float edge=min(min(uv.x,1.-uv.x),min(uv.y,1.-uv.y));
    float light=smoothstep(-.18,.36,density)+.45*swirl;
    // Keep a stable hue family. Motion moves pigment and pearly highlights.
    float3 pigment=float3(tint.rgb);
    float peak=max(pigment.r,max(pigment.g,pigment.b));
    pigment/=max(.08,peak);
    float chroma=peak-min(float(tint.r),min(float(tint.g),float(tint.b)));
    float3 ice=float3(.26,.64,.79);
    float3 iris=float3(.51,.44,.82);
    float3 base=mix(ice,pigment,smoothstep(.015,.14,chroma)*.83);
    float3 accent;
    if(style<.5) {
        accent=mix(base,base+float3(.18,.14,.24),.68);
        base=mix(base,float3(.36,.40,.56),.22);
    } else if(style<1.5) {
        base=ice;
        accent=iris;
    } else {
        base=float3(.82,.36,.46);
        accent=float3(1.,.73,.49);
    }
    float wash=smoothstep(.26,.76,n+.095*sin(t*.53+uv.y*3.));
    float3 hue=mix(base,accent,wash);
    float filament=pow(saturate(1.-abs(2.*fract(f*2.6)-1.)),3.);
    float glow=saturate(.54*light+.33*smoothstep(.23,.76,f)+.19*filament);
    float3 rgb=mix(hue*.29,hue,glow);
    rgb=mix(rgb,float3(.96,.95,1.),.34*smoothstep(.7,1.,glow)+.13*swirl);
    float edgeWeight=1.-smoothstep(.02,.38,edge);
    float alpha=saturate((.08+.62*light+.15*filament)*(.22+.78*edgeWeight)+.36*swirl);
    alpha*=1.-.46*smoothstep(.55,.89,uv.y);
    return half4(half3(saturate(rgb))*half(alpha),half(alpha));
}
[[ stitchable ]] half4 inkGlass(float2 p, SwiftUI::Layer layer,float2 size,float radius,float scale) {
    p/=scale;
    float2 v=p-size*.5, q=abs(v)-size*.5+radius;
    float dist=radius-length(max(q,0.))-min(max(q.x,q.y),0.);
    float2 normal=sign(v)*max(q,0.)/max(.001,length(max(q,0.)));
    float rim=1.-smoothstep(0.,19.,dist);
    float2 at=p-normal*rim*11.;
    half4 c=layer.sample(at*scale)*.2h;
    for(int i=0;i<8;i++) {
        float a=float(i)*.785398;
        c+=layer.sample((at+float2(cos(a),sin(a))*min(4.,max(0.,dist)))*scale)*.1h;
    }
    return c+half4(half3(.18*rim*rim),0)*c.a;
}

// Retain the photographed veins and pollen while glazing the translucent tissue.
[[ stitchable ]] half4 gardenGlaze(float2 position, half4 sampleColor, float2 centre,
                                  float radius, half4 pigment, half4 reflected, float turn) {
    if (sampleColor.a < 0.002h) return half4(0);
    half3 src = sampleColor.rgb / sampleColor.a;
    half2 uv = half2((position-centre)/radius);
    half d = length(uv);
    half tip = smoothstep(0.10h, 0.97h, d);
    half sun = saturate(0.53h - dot(uv,half2(0.36h+half(turn)*0.14h,0.27h)));
    half value = dot(src,half3(0.28h,0.58h,0.14h));
    half tint = smoothstep(0.04h, 0.86h, d + (sun-0.5h)*0.22h);
    half3 glaze = mix(reflected.rgb,pigment.rgb,0.35h+0.62h*tint);
    half3 rgb = glaze * min(1.0h,0.35h+value*0.72h+0.085h*sun+0.045h*tip);
    // Lift only the sunlit rim, preserving chroma in translucent midtones.
    rgb = mix(rgb,half3(1.0h,0.98h,0.94h),sun*tip*0.29h);
    half core = 1.h-smoothstep(0.08h,0.48h,d);
    half pollen = smoothstep(0.08h,0.52h,src.r-src.b)*core*0.74h;
    rgb = mix(rgb,half3(1.h,0.76h,0.43h),core*0.22h);
    rgb = mix(rgb,half3(1.h,0.70h,0.21h)*(0.63h+value*0.64h),pollen);
    return half4(saturate(rgb)*sampleColor.a,sampleColor.a);
}
