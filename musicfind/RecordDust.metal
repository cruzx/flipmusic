#include <metal_stdlib>
using namespace metal;

struct DustUniforms { float4 stage, frame, tint; };
struct DustVertex {
    float4 position [[position]];
    float2 uv;
    float4 color;
    uint mode [[flat]];
};
static float randomDust(float2 v) {
    float3 p = fract(float3(v.xyx) * 0.1031);
    p += dot(p, p.yzx + 33.33);
    return fract((p.x + p.y) * p.z);
}
static float releaseAt(float2 p, constant DustUniforms &u) {
    float h = u.stage.z * 0.77;
    float y = saturate((p.y - u.stage.y - (u.stage.w-h)*0.5)/h);
    return 0.09 + 0.42 * (0.55*y + 0.45*randomDust(floor(p/1.8)+u.frame.w));
}
static float2 flow(float2 p, float2 end, float t, float lane, float drift, float depth, float width) {
    float ease = t*t*(1.8-0.8*t);
    float2 q = mix(p,end,ease);
    float spread = sin(t * M_PI_F);
    q.x += spread*(drift*(1-t)*depth + lane*width*0.17*sin(t*2*M_PI_F));
    q.y -= spread*(8+14*depth)*(1-t);
    return q;
}
vertex DustVertex recordDustVertex(uint vert [[vertex_id]], uint instance [[instance_id]],
    constant DustUniforms &u [[buffer(0)]], constant uint &mode [[buffer(1)]], texture2d<float> art [[texture(0)]]) {
    constexpr sampler sampleArt(coord::normalized, filter::linear, address::clamp_to_edge);
    DustVertex o;
    float2 uv = float2(vert & 1, (vert >> 1) & 1);
    float2 p = uv*u.frame.xy;
    o.color = 1; o.uv = uv; o.mode = mode;
    if (mode == 0) {
        p = u.stage.xy + uv*u.stage.zw;
    } else if (mode < 3) {
        uint id = instance % 480;
        float2 seed = float2(float(instance),u.frame.w + (mode == 1 ? 17.0 : 0.0));
        float2 cell = float2(id%24,id/24);
        float2 frac = (cell+float2(randomDust(seed),randomDust(seed+4.2)))/float2(24,20);
        float h = u.stage.z * 0.77;
        float2 source = u.stage.xy + float2(frac.x*u.stage.z,(u.stage.w-h)*0.5+frac.y*h);
        float4 pixel = art.sample(sampleArt,(source-u.stage.xy)/u.stage.zw,level(0));
        float depth = randomDust(seed+8.1), lane = (id%2) ? -1.0 : 1.0;
        float drift = (randomDust(seed+9.3)-0.5)*40;
        float age = (u.frame.z-releaseAt(source,u))/(0.60+0.12*depth);
        float t = saturate(age);
        float2 end = float2(u.frame.x*0.5+drift*0.1,-5);
        float visibility = step(0.08,pixel.a)*smoothstep(0.0,0.1,age)*(1-smoothstep(0.94,1.0,age));
        o.color = float4(mix(u.tint.rgb, pixel.rgb, 0.48), visibility);
        if (mode == 1) {
            float delay = randomDust(seed+13.2)*0.1;
            float dustAge = (age-delay)/(1.0+delay);
            float dustTime = saturate(dustAge);
            p = flow(source,end,dustTime,lane,drift,depth,u.frame.x);
            p += (uv-0.5)*(7.0+9.5*depth)*(1.0-0.18*dustTime);
            o.color.a = step(0.08,pixel.a)*smoothstep(0.0,0.12,dustAge)*(1-smoothstep(0.93,1.0,dustAge));
        } else {
            p = flow(source,end,t,lane,drift,depth,u.frame.x);
            float angle = drift+lane*t*4.8;
            float2 offset = (uv-0.5)*(2.8+depth*depth*8.2)*(1-0.52*t);
            offset.x *= 0.20+0.80*abs(cos(angle+t*2));
            p += float2(cos(angle)*offset.x-sin(angle)*offset.y,sin(angle)*offset.x+cos(angle)*offset.y);
        }
    } else {
        p = float2(u.frame.x*0.5,0)+(uv-0.5)*float2(u.frame.x*0.84,104);
    }
    o.position = float4(p/u.frame.xy*float2(2,-2)+float2(-1,1),0,1);
    return o;
}
fragment float4 recordDustFragment(DustVertex in [[stage_in]], constant DustUniforms &u [[buffer(0)]], texture2d<float> art [[texture(0)]]) {
    constexpr sampler sampleArt(coord::normalized, filter::linear, address::clamp_to_edge);
    if (in.mode==0) {
        float4 pixel = art.sample(sampleArt,in.uv);
        float release = releaseAt(u.stage.xy+in.uv*u.stage.zw,u);
        float remaining = 1-smoothstep(release,release+0.14,u.frame.z);
        float edge = 4*remaining*(1-remaining);
        pixel.rgb = mix(pixel.rgb, mix(u.tint.rgb,float3(1),0.55)*pixel.a,edge*0.58);
        return pixel*remaining;
    }
    float alpha = in.color.a;
    float3 color = in.color.rgb;
    if (in.mode==1) {
        float radius = length(in.uv*2-1);
        float core = 1-smoothstep(0.10,0.32,radius);
        float halo = 0.44*exp(-4.5*radius*radius)*(1-smoothstep(0.72,1.0,radius));
        alpha *= core + (1-core)*halo;
        float3 glowTint = mix(normalize(max(color,float3(0.04))),float3(1),0.22);
        color = mix(glowTint,float3(1),core);
    } else if (in.mode==2) {
        float2 f = in.uv*2-1;
        alpha *= 1-smoothstep(0.84,1.0,abs(f.x+0.28*f.y)+abs(f.y)*0.92);
        color = mix(color*0.68,float3(1),smoothstep(-0.06,0.06,f.x+0.20*f.y));
    } else {
        alpha = exp(-dot(in.uv-0.5,in.uv-0.5)*22)*smoothstep(0.7,1.12,u.frame.z)*(1-smoothstep(1.12,1.45,u.frame.z))*0.78;
        color = mix(u.tint.rgb,float3(1),alpha);
    }
    return float4(color*alpha,alpha);
}
