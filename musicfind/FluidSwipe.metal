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

    float left = thinLiquidLevel(levels, count, uv.x - 0.021);
    float right = thinLiquidLevel(levels, count, uv.x + 0.021);
    float slope = (right - left) * (size.y / max(size.x, 1.0)) / 0.042;
    float distance = depth * size.y * rsqrt(1.0 + slope * slope);
    float coverage = smoothstep(0.0, 1.25, distance);

    // The rim is thin and mostly clear. The optical path widens quickly
    // under the rim, then deepens more slowly through the pool.
    float path = (0.32 * smoothstep(1.0, 12.0, distance)
                  + 0.68 * smoothstep(5.0, 0.53 * size.y, distance)) * thicknessScale;
    float lensAxis = uv.x + 0.18 * depth + 0.9 * (right - left);
    float transmittedLight = exp(-abs(lensAxis - 0.24) * 6.0);
    float absorption = (1.0 - exp(-1.9 * path)) * mix(0.62, 0.42, transmittedLight);
    float edgeShade = 0.12 * smoothstep(1.1, 3.4, distance)
                          * (1.0 - smoothstep(4.1, 8.1, distance));

    // A curved meniscus turns toward the light only over part of its width.
    // Its highlight bends and slides with the simulated surface normal.
    float normalAngle = atan(slope);
    float keyX = (uv.x - 0.29 + normalAngle * 1.25) / 0.23;
    float fillX = (uv.x - 0.81 + normalAngle * 0.8) / 0.13;
    float rim = exp(-pow(abs(distance - 1.25) / 1.15, 2.0));
    float lens = exp(-pow(abs(distance - 5.8 - 6.0 * abs(normalAngle)) / 4.4, 2.0));
    float reflected = rim * (0.24 * exp(-keyX * keyX) + 0.11 * exp(-fillX * fillX))
                    + lens * 0.22 * exp(-keyX * keyX);
    // A narrow reflection follows the wetted side of the container.
    float wallDistance = min(position.x, size.x - position.x);
    float wallReflection = exp(-pow(abs(wallDistance - 2.1) / 1.7, 2.0));
    reflected += wallReflection * 0.20 * smoothstep(1.0, 7.0, distance)
               * (1.0 - smoothstep(18.0, 0.56 * size.y, distance));

    half3 shallowDye = mix(dye.rgb, lightColor.rgb, 0.23h);
    half3 deepDye = dye.rgb * 0.56h;
    half3 body = mix(shallowDye, deepDye, half(smoothstep(0.28, 1.15, path)));
    body = mix(body, lightColor.rgb, half(transmittedLight * smoothstep(0.08, 0.48, path) * 0.14));
    half bodyAlpha = half(absorption + (1.0 - absorption) * edgeShade);
    half3 bodyRGB = body * half(absorption * (1.0 - edgeShade));
    half reflectionAlpha = half(reflected);
    half3 reflectedLight = mix(lightColor.rgb, half3(1.0), 0.78h);
    return half4(bodyRGB * (1.0h - reflectionAlpha) + reflectedLight * reflectionAlpha,
                 bodyAlpha * (1.0h - reflectionAlpha) + reflectionAlpha) * half(coverage);
}

// Radial gravity-wave packets launched at the lower edge. The leading swell
// travels faster than its capillary tail. Overlapping slopes bend the artwork.
static float2 cardWaveSlope(float2 position, float2 size, device const float *packets, int count) {
    float2 point = position / max(size.y, 1.0);
    float aspect = size.x / max(size.y, 1.0);
    float2 slope = 0;
    for (int i = 0; i + 5 < count; i += 6) {
        float2 delta = point - float2(aspect * packets[i], 1.025);
        float radius = max(length(delta), 0.001);
        float u = (radius - packets[i + 1]) * packets[i + 3];
        float wake = (radius - packets[i + 2]) * packets[i + 3] / 0.82;
        // Beyond five widths the Gaussian is below 1.4e-11.
        if (abs(u) > 5 && abs(wake) > 5) continue;
        float cosine;
        float sine = sincos(u * 2.35, cosine);
        float swell = packets[i + 4] * exp(-u*u) * (cosine - 0.85*u*sine);
        float tail = packets[i + 5] * exp(-wake*wake) * cos(2.8*wake);
        slope += delta / radius * (swell + tail);
    }
    return clamp(slope, -1.0, 1.0);
}

[[ stitchable ]] half4 coverWaveRefraction(float2 position, SwiftUI::Layer image,
                                           float2 coverSize, device const float *packets, int count) {
    float2 cardSize = float2(coverSize.x, coverSize.y / 0.72);
    float2 slope = cardWaveSlope(position, cardSize, packets, count);
    float opacity = smoothstep(0.015, 0.60, length(slope)) * 0.78;
    return image.sample(clamp(position - slope * 7.0, float2(0), coverSize)) * half(opacity);
}

[[ stitchable ]] half4 cardWaterWave(float2 position, float2 size, device const float *packets, int count, half4 albumTint) {
    if (position.y >= 0.88 * size.y) return half4(0);
    float2 slope = cardWaveSlope(position, size, packets, count);
    float2 point = position / max(size.y, 1.0);
    float facing = dot(slope, float2(-0.38,-0.92));
    half3 dye = albumTint.rgb / max(0.22h, max(albumTint.r, max(albumTint.g, albumTint.b)));
    half light = half(max(facing, 0.0)) * 0.15h;
    half shade = half(max(-facing, 0.0)) * 0.085h;
    half weight = half((1.0 - 0.20 * smoothstep(0.30, 0.50, point.y))
                       * (1.0 - smoothstep(0.50, 0.88, point.y)));
    half glow = half(smoothstep(0.025, 0.68, max(facing, 0.0))
                     * smoothstep(0.38, 0.82, point.y)) * 0.045h;
    return half4(mix(dye, half3(1), 0.32h) * light, light + shade) * weight
         + half4(dye * glow, glow) * weight;
}

[[ stitchable ]] half4 playlistFog(float2 position, float2 size, float seconds) {
    float progress = saturate((seconds - 1.39) / 0.94);
    if (progress <= 0.0) return half4(1.0);
    if (progress >= 1.0) return half4(0.0);
    float2 uv = position / max(size, float2(1.0));
    float2 field = position / max(size.x, 1.0);
    float curl = fluidNoise(field * 4.1 + float2(progress * 0.56, -progress));
    float mist = fluidFBM(field * 5.0 + float2(curl, -progress * 1.3));
    float depth = uv.y + 0.16 * abs(uv.x - 0.5) + 0.55 * (mist - 0.5);
    float edge = mix(-0.45, 1.65, smoothstep(0.0, 1.0, progress));
    return half4(half(smoothstep(edge - 0.23, edge + 0.23, depth)));
}

[[ stitchable ]] half4 lyricPixelReveal(float2 pos, SwiftUI::Layer layer, float age, half4 tint,
                                       float echo, float4 bounds) {
    half4 original = layer.sample(pos);
    float h = max(1.0, bounds.w);
    float y = (pos.y - bounds.y) / h;
    bool scanning = echo >= 0;
    float t = scanning ? echo / 0.47 : saturate(age / 0.64);
    // Stepped resolution preserves the square edges as blocks resolve into strokes.
    float scale = t < 0.46 ? 0.28 : (t < 0.62 ? 0.15 : (t < 0.80 ? 0.085 : 0.045));
    float cell = max(1.0, h * scale);
    float2 grid = floor((pos - bounds.xy) / cell);
    float2 center = bounds.xy + (grid + 0.5) * cell;
    float tick = floor(t * 12.0);
    float seed = fluidHash(grid);
    float flicker = fluidHash(grid + float2(tick, -tick));
    float rowShift = (fluidHash(float2(grid.y, tick)) - 0.5) * cell;
    center.x += rowShift;
    half ink = 0;
    for (int i = -1; i <= 1; ++i) {
        for (int j = -1; j <= 1; ++j) {
            ink = max(ink, layer.sample(center + float2(i, j) * cell * 0.31).a);
        }
    }
    half intensity = half(flicker < 0.13 ? 0.35 : (flicker < 0.32 ? 0.72 : 1.0));
    float bleach = smoothstep(0.43 + seed * 0.33, 0.92, t);
    half3 color = mix(tint.rgb, half3(1), half(bleach));
    half4 block = half4(color * intensity * ink, ink);
    if (scanning) {
        float pulse = smoothstep(0.0, 0.14, t) * (1.0 - smoothstep(0.65, 1.0, t));
        float mask = pulse * smoothstep(0.25, 0.65, flicker);
        return mix(original, block, half(mask));
    }
    float onset = (1.0 - saturate(y)) * 0.32 + seed * 0.12;
    block *= half(smoothstep(onset, onset + 0.04, t));
    return mix(block, original, half(smoothstep(0.71 + seed * 0.18, 1.0, t)));
}

// Each frame contains a horizontal displacement field and a separate visibility row.
[[ stitchable ]] half4 glassLyric(float2 p, SwiftUI::Layer layer, float2 size,
                                 float phase, float variant, float fontSize,
                                 texture2d<half> field, half4 coverTint) {
    constexpr sampler linearSampler(coord::normalized, address::clamp_to_edge, filter::linear);
    float durationFrames = variant == 0 || variant == 3 ? 31 : variant == 1 ? 32 : 47;
    float frame = round(saturate(phase) * durationFrames) * 47 / durationFrames;
    float x = (41.5 + 425 * p.x / max(1.0f, size.x)) / 512;
    float row = (variant * 48 + floor(frame)) * 2 + 0.5;
    float next = floor(frame) < 47 ? row + 2 : row;
    float3 motion = 0;
    // Filter across neighboring columns only: adjacent texture rows hold different frames.
    for (int tap = -2; tap <= 2; ++tap) {
        float u = x + float(tap) / 512;
        float weight = (3 - abs(tap)) / 9.0;
        motion += weight * float3(mix(field.sample(linearSampler, float2(u,row/384)),
                                      field.sample(linearSampler, float2(u,next/384)), half(fract(frame))).rgb);
    }
    float2 edge = float2(mix(field.sample(linearSampler,float2(x,(row+1)/384)),
                             field.sample(linearSampler,float2(x,(next+1)/384)),half(fract(frame))).rg);
    float visibility = edge.r;
    float lineHeight = fontSize * 1.2;
    float center = size.y * 0.5;
    if (size.y > fontSize * 3.2) {
        float first = fontSize * 0.72 + lineHeight * 0.5;
        center = first + round((p.y - first) / lineHeight) * lineHeight;
    }
    float2 source = float2(p.x + (motion.r * 255 - 128) * (160.0/255) * size.x / 425,
                          center + (p.y-center)*motion.b*4 + (motion.g*255-128)*(160.0/255)*fontSize/48);
    float across = clamp(2 * p.x / max(size.x, 1.0f) - 1, -1.0f, 1.0f);
    float endWeight = smoothstep(0.40, 1.0, abs(across));
    float depth = endWeight * (1 - smoothstep(0.45, 0.95, phase));
    // Anchor each end at its outer edge as its letterforms come toward the viewer.
    float2 anchor = float2(across < 0 ? 0 : size.x, center);
    source = anchor + (source - anchor) / (1 + float2(0.28, 0.42) * depth);
    // Project an inclined convex lens across the entering row.
    float direction = (variant == 0 || variant == 2) ? -1.0 : 1.0;
    float lensRadius = max(fontSize * 1.45, size.x * 0.17);
    float progress = mix(phase, smoothstep(0.0, 1.0, phase), 0.68);
    float travel = direction > 0 ? progress : 1 - progress;
    float arc = sin(progress * M_PI_F);
    float tilt = direction * (0.14 + 0.18 * arc);
    float2 lensCenter = float2(mix(-lensRadius, size.x + lensRadius, travel),
                               center - fontSize * 0.13 * arc);
    float2 local = p - lensCenter;
    float2 lensUV = float2(local.x + tilt * local.y, local.y * 1.3) / lensRadius;
    float lensWeight = 1 - smoothstep(0.04, 1.0, dot(lensUV, lensUV));
    source -= lensWeight * float2(local.x * (0.20 + 0.09 * arc) + tilt * local.y, local.y * 0.18);
    // Each stroke settles locally just behind the passing lens.
    float lag = -direction * local.x / lensRadius;
    float wake = smoothstep(0.15, 0.55, lag) * (1 - smoothstep(0.55, 1.85, lag));
    source.y += fontSize * 0.095 * wake * sin((lag - 0.15) * 4.4);
    source = mix(p, source, 1 - smoothstep(0.92,1.0,phase));
    float softness = edge.g;
    float radius = softness * fontSize * 0.13;
    half4 ink = layer.sample(source);
    if (radius > 0.1) {
        ink = ink * 0.4h + 0.15h * (layer.sample(source + float2(radius,0))
            + layer.sample(source - float2(radius,0)) + layer.sample(source + float2(0,radius))
            + layer.sample(source - float2(0,radius)));
    }
    // The refracted rim picks up the cover hue in proportion to the local bend.
    float bend = saturate(length(source - p) / max(1.0f, fontSize * 0.4));
    if (bend > 0.01 && ink.a > 0.001h) {
        float2 normal = normalize(source - p);
        half neighbor = layer.sample(source + normal * max(1.0f, fontSize * 0.045)).a;
        half rim = saturate((ink.a - neighbor) / ink.a);
        half tintAmount = half(bend * (1 - smoothstep(0.86, 1.0, phase))) * (0.16h + 0.50h * rim);
        ink.rgb = mix(ink.rgb, coverTint.rgb * ink.a, tintAmount);
    }
    return ink * half(visibility);
}
