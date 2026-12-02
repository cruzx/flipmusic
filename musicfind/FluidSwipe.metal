#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

static float fluidHash(float2 point) {
    point = fract(point * float2(123.34, 456.21));
    point += dot(point, point + 45.32);
    return fract(point.x * point.y);
}

static float fluidNoise(float2 point) {
    float2 cell = floor(point);
    float2 local = fract(point);
    local = local * local * (3.0 - 2.0 * local);

    float a = fluidHash(cell);
    float b = fluidHash(cell + float2(1.0, 0.0));
    float c = fluidHash(cell + float2(0.0, 1.0));
    float d = fluidHash(cell + float2(1.0, 1.0));
    return mix(mix(a, b, local.x), mix(c, d, local.x), local.y);
}

static float fluidFBM(float2 point) {
    float value = 0.0;
    float amplitude = 0.55;
    for (int octave = 0; octave < 4; octave++) {
        value += amplitude * fluidNoise(point);
        point = point * 2.03 + float2(17.13, 9.71);
        amplitude *= 0.48;
    }
    return value;
}

[[ stitchable ]] half4 fluidSwipeMask(
    float2 position,
    half4 color,
    float2 size,
    float progress,
    float direction,
    float time
) {
    float2 safeSize = max(size, float2(1.0));
    float2 uv = position / safeSize;
    float axis = direction >= 0.0 ? 1.0 - uv.x : uv.x;
    float eased = progress * progress * (3.0 - 2.0 * progress);

    float2 flowPoint = float2(uv.x * 2.2 - time * 0.22 * direction, uv.y * 3.4);
    float broadNoise = fluidFBM(flowPoint) - 0.48;
    float fineNoise = fluidNoise(flowPoint * 3.1 + float2(time * 0.16, -time * 0.11)) - 0.5;
    float curl = sin(uv.y * 10.5 + time * 1.25) * 0.035;
    float turbulence = broadNoise * 0.23 + fineNoise * 0.055 + curl;
    turbulence *= mix(1.0, 0.28, eased);

    float front = eased * 1.18 - 0.08 + turbulence;
    float softness = mix(0.025, 0.085, 1.0 - abs(progress * 2.0 - 1.0));
    float alpha = 1.0 - smoothstep(front - softness, front + softness, axis);

    float edgeDistance = abs(axis - front);
    float vapor = fluidNoise(float2(uv.x * 5.0 + time * 0.18, uv.y * 8.0 - time * 0.30));
    float wisps = smoothstep(0.76, 0.96, vapor) * (1.0 - smoothstep(0.02, 0.22, edgeDistance));
    alpha = max(alpha, wisps * smoothstep(0.02, 0.24, eased));
    alpha = progress >= 0.995 ? 1.0 : clamp(alpha, 0.0, 1.0);

    return half4(color.rgb, color.a * half(alpha));
}

[[ stitchable ]] half4 lenticularArtwork(
    float2 position,
    SwiftUI::Layer albumLayer,
    float2 size,
    texture2d<half, access::sample> artistTexture,
    float2 motion,
    float stripeWidth
) {
    constexpr sampler imageSampler(coord::normalized, address::clamp_to_edge, filter::linear);
    float2 safeSize = max(size, float2(1.0));
    float2 uv = clamp(position / safeSize + motion * float2(0.004, 0.002), 0.0, 1.0);
    half4 albumColor = albumLayer.sample(position - motion * float2(1.4, 0.7));
    half4 artistColor = artistTexture.sample(imageSampler, uv);

    float viewAmount = smoothstep(-0.08, 0.68, motion.x + motion.y * 0.16);
    float phase = (position.x / max(stripeWidth, 2.0)) + motion.x * 0.78;
    float rib = sin(phase * 6.2831853);
    float threshold = mix(0.72, -0.72, viewAmount);
    float artistMask = smoothstep(threshold - 0.16, threshold + 0.16, rib);

    float ridge = pow(max(0.0, 1.0 - abs(rib)), 12.0);
    half3 mixedColor = mix(albumColor.rgb, artistColor.rgb, half(artistMask));
    mixedColor += half3(ridge * (0.025 + 0.035 * abs(motion.x)));
    return half4(mixedColor, max(albumColor.a, artistColor.a));
}

// This is a fill shader for the liquid rectangle, not a layer effect.
// Sample the live surface once per column; no image texture is involved.
static float thinLiquidLevel(device const float *levels, int count, float x) {
    float sample = clamp(x, 0.0, 1.0) * float(count - 1);
    int i = min(int(sample), count - 2);
    float f = sample - float(i);
    float a = levels[max(0, i - 1)];
    float b = levels[i];
    float c = levels[i + 1];
    float d = levels[min(count - 1, i + 2)];
    // Monotone cubic interpolation prevents artificial overshoot between
    // columns; rounded crests remain between the actual simulation samples.
    float ab = b - a;
    float bc = c - b;
    float cd = d - c;
    float mb = ab * bc > 0.0 ? (2.0 * ab * bc) / (ab + bc) : 0.0;
    float mc = bc * cd > 0.0 ? (2.0 * bc * cd) / (bc + cd) : 0.0;
    return b + f * (mb + f * (3.0 * bc - 2.0 * mb - mc
                          + f * (mb + mc - 2.0 * bc)));
}

[[ stitchable ]] half4 thinLiquidMaterial(
    float2 position, float2 size,
    device const float *levels, int count, half4 dye, half4 lightColor, float thicknessScale
) {
    if (count < 2) return half4(0.0);
    float2 uv = position / max(size, float2(1.0));
    float surface = thinLiquidLevel(levels, count, uv.x);
    float depth = uv.y - surface;
    if (depth <= 0.0) return half4(0.0);

    // Use actual local thickness. A wall crest is clear at its own tip even
    // when it rises well above the middle of the liquid.
    float left = thinLiquidLevel(levels, count, uv.x - 0.021);
    float right = thinLiquidLevel(levels, count, uv.x + 0.021);
    float slope = (right - left) * (size.y / max(size.x, 1.0)) / 0.042;
    float thickness = depth * thicknessScale * rsqrt(1.0 + slope * slope);
    // Treat the first few pixels as the clear meniscus. The body builds up
    // immediately below it instead of fading in through a wide, hazy band.
    float pixelDepth = thicknessScale / max(size.y, 1.0);
    float coverage = smoothstep(0.0, max(0.005, 1.35 * pixelDepth), thickness);
    float absorption = (1.0 - exp(-thickness * 3.8)) * 0.58 * coverage;

    float preferredSlope = (uv.x - 0.36) * 0.56;
    float incidence = (slope - preferredSlope) * 5.4;
    float reflected = exp(-incidence * incidence);
    float curvature = min(0.65, abs(left + right - 2.0 * surface) * 36.0);
    float glintX = (uv.x - clamp(0.40 - slope * 0.34, 0.22, 0.77)) / 0.21;
    float glintY = (thickness - (0.021 + abs(slope) * 0.018)) / 0.024;
    float light = 0.13 * reflected * exp(-glintX * glintX - glintY * glintY) * coverage;

    // Weak contact light only on the wet, curved wall. No drawn outline.
    float wall = 1.0 - smoothstep(0.0, 0.067, min(uv.x, 1.0 - uv.x));
    light += 0.053 * wall * exp(-thickness * 18.0) * coverage
             * clamp(abs(slope) * 2.4 + curvature, 0.0, 1.0);

    float body = smoothstep(0.028, 0.56, thickness);
    half3 shallowDye = mix(dye.rgb, lightColor.rgb, 0.10h);
    half3 deepDye = mix(dye.rgb * 0.73h, dye.rgb, 0.31h);
    half3 pigment = mix(shallowDye, deepDye, half(body));
    half3 sheen = mix(lightColor.rgb, half3(1.0), 0.72h);
    half a = half(absorption + (1.0 - absorption) * light);
    half3 rgb = pigment * half(absorption * (1.0 - light)) + sheen * half(light);
    return half4(rgb, a);
}
