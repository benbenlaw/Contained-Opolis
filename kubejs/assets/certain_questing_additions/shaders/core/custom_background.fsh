#version 330

#define parallaxIntensity 5.0
#define TIME_SCALE 1.0
#define NEBULA_STRENGTH 1.0
#define STAR_BRIGHTNESS 1.0
#define VIGNETTE 0.45
#define ENABLE_PLANET
#define ENABLE_SHOOTING_STARS
#define SHOOTING_STAR_COUNT 5
#define SHOOTING_PERIOD 8.0
#define SHOOTING_CHANCE 0.7

const vec3 BG_BOTTOM = vec3(0.004, 0.006, 0.020);
const vec3 BG_TOP    = vec3(0.016, 0.012, 0.050);
const vec3 NEB_A     = vec3(0.34, 0.10, 0.68);
const vec3 NEB_B     = vec3(0.06, 0.45, 0.80);
const vec3 NEB_C     = vec3(0.95, 0.28, 0.58);

in vec2 texCoord0;
out vec4 fragColor;

#moj_import <certain_questing_additions:background_compat.glsl>

const float SP_PI = 3.14159265;

uint hash(uint x) {
    x += (x << 10u);
    x ^= (x >> 6u);
    x += (x << 3u);
    x ^= (x >> 11u);
    x += (x << 15u);
    return x;
}
uint hash(uvec2 v) { return hash(v.x ^ hash(v.y)); }

float floatConstruct(uint m) {
    const uint ieeeMantissa = 0x007FFFFFu;
    const uint ieeeOne = 0x3F800000u;
    m &= ieeeMantissa;
    m |= ieeeOne;
    float f = uintBitsToFloat(m);
    return f - 1.0;
}

float random(vec2 v) { return floatConstruct(hash(floatBitsToUint(v))); }

float vnoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    float a = random(i);
    float b = random(i + vec2(1.0, 0.0));
    float c = random(i + vec2(0.0, 1.0));
    float d = random(i + vec2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 5; i++) {
        v += a * vnoise(p);

        p = vec2(0.8 * p.x + 0.6 * p.y, -0.6 * p.x + 0.8 * p.y) * 2.03 + 17.0;
        a *= 0.5;
    }
    return v;
}

vec3 starLayer(vec2 p, float cell, float seed, float radius, float density, float spikes, float t) {
    vec2 g = p / cell;
    vec2 id = floor(g) + vec2(seed * 37.0, seed * 91.0);
    vec2 f = fract(g);

    float r3 = random(id + vec2(29.0, 53.0));
    if (r3 > density) return vec3(0.0);

    float r1 = random(id);
    float r2 = random(id + vec2(13.0, 7.0));
    float r4 = random(id + vec2(71.0, 3.0));
    float r5 = random(id + vec2(97.0, 11.0));

    float rad = radius * (0.65 + 0.7 * r4);
    float margin = clamp((spikes > 0.5 ? 16.0 : 4.5) * rad / cell, 0.05, 0.45);
    vec2 sp = mix(vec2(margin), vec2(1.0 - margin), vec2(r1, r2));

    vec2 d = (f - sp) * cell;
    float lsq = dot(d, d) / (rad * rad);
    float core = exp(-lsq * 2.0);
    float glow = 0.25 * exp(-lsq * 0.35);

    float u = r3 / density;
    float bright = mix(0.25, 1.0, u * u * u);

    float spike = 0.0;
    if (spikes > 0.5 && u > 0.8) {
        vec2 ad = abs(d);
        spike = 0.5 * (exp(-ad.x / (rad * 5.0)) * exp(-ad.y / (rad * 0.5))
                     + exp(-ad.y / (rad * 5.0)) * exp(-ad.x / (rad * 0.5)));
    }

    float twinkle = 1.0 - 0.35 * (0.5 + 0.5 * sin(t * (1.5 + 3.0 * r2) + r4 * 6.2831));

    vec3 tint = mix(vec3(0.62, 0.78, 1.0), vec3(1.0), smoothstep(0.0, 0.5, r5));
    tint = mix(tint, vec3(1.0, 0.78, 0.55), smoothstep(0.75, 1.0, r5));

    return tint * (core + glow + spike) * bright * twinkle;
}

vec3 drawPlanet(vec2 uv, vec3 col, float aspect) {
    vec2 c = vec2(aspect * 0.80, 0.27);
    float r = 0.15;
    vec2 p = uv - c;

    float tilt = -0.38;
    float ca = cos(tilt);
    float sa = sin(tilt);
    vec2 q = vec2(ca * p.x + sa * p.y, -sa * p.x + ca * p.y);

    float dist = length(p) / r;
    float disc = 1.0 - smoothstep(0.985, 1.0, dist);

    vec3 atmo = vec3(0.45, 0.50, 1.0);
    col += atmo * exp(-max(dist - 1.0, 0.0) * 9.0) * 0.22 * (1.0 - disc);

    float er = length(vec2(q.x, q.y / 0.28)) / r;
    float ringMask = smoothstep(1.45, 1.52, er) * (1.0 - smoothstep(2.15, 2.22, er));
    float bands = 0.55 + 0.30 * sin(er * 70.0) + 0.25 * vnoise(vec2(er * 45.0, 3.0));
    ringMask *= clamp(bands, 0.0, 1.0) * (1.0 - 0.9 * smoothstep(1.78, 1.80, er) * (1.0 - smoothstep(1.80, 1.84, er)));
    vec3 ringCol = vec3(0.78, 0.68, 0.58);
    float ringBack = step(0.0, q.y);

    col = mix(col, ringCol * 0.55, ringMask * 0.75 * ringBack * (1.0 - disc));

    vec2 pn = p / r;
    vec3 n = vec3(pn, sqrt(max(0.0, 1.0 - dot(pn, pn))));
    vec3 L = normalize(vec3(-0.65, -0.45, 0.60));
    float ndl = dot(n, L);
    float diffuse = smoothstep(-0.10, 0.85, ndl);

    float lat = q.y / r;
    float band = sin(lat * 11.0 + 2.2 * vnoise(vec2(q.x / r * 2.5, lat * 5.0)) * 2.0);
    vec3 surf = mix(vec3(0.20, 0.22, 0.55), vec3(0.78, 0.52, 0.80), 0.5 + 0.5 * band);
    surf = mix(surf, vec3(0.95, 0.80, 0.85), 0.25 * smoothstep(0.6, 1.0, band));

    float fres = pow(1.0 - n.z, 3.0);
    vec3 lit = surf * (0.025 + diffuse) + atmo * fres * (0.15 + 0.6 * diffuse);
    col = mix(col, lit, disc);

    col = mix(col, ringCol * (0.35 + 0.65 * smoothstep(-0.4, 0.6, ndl)), ringMask * 0.85 * (1.0 - ringBack));

    return col;
}

float shootingStar(vec2 uv, float t, float aspect, float seed) {
    const float DURATION = 1.1;
    float k = t / SHOOTING_PERIOD + seed * 0.37;
    float id = floor(k);
    float ph = fract(k) * SHOOTING_PERIOD;
    if (ph > DURATION) return 0.0;
    if (random(vec2(id + 200.0, seed)) > SHOOTING_CHANCE) return 0.0;

    float life = ph / DURATION;
    vec2 start = vec2(random(vec2(id, seed)) * aspect, 0.1 + 0.8 * random(vec2(id + 100.0, seed)));
    float side = random(vec2(id + 400.0, seed)) > 0.5 ? 1.0 : -1.0;
    vec2 dir = normalize(vec2(side, -0.45 - 0.3 * random(vec2(id + 300.0, seed))));
    vec2 head = start + dir * life * 0.6;

    vec2 p = uv - head;
    float along = -dot(p, dir);
    float perp = dot(p, vec2(-dir.y, dir.x));

    float trailLen = 0.03 + 0.20 * sin(SP_PI * life);
    float w = 0.0013;
    float trail = step(0.0, along) * exp(-max(along, 0.0) / (trailLen * 0.4));
    float beam = exp(-(perp * perp) / (w * w));
    float headGlow = exp(-dot(p, p) / (w * w * 6.0));

    return sin(SP_PI * life) * (trail * beam + 1.5 * headGlow);
}

void main() {

    vec2 fragCoord = texCoord0 * size;
    vec2 center = size / 2.0;
    float scale = zoom / 16.0;

    vec2 relative = fragCoord - center;
    relative /= scale;
    vec2 zoomed_frag = relative + center;
    vec2 base_uv = zoomed_frag / size;

    float aspect = size.x / size.y;
    base_uv.x *= aspect;
    vec2 uv = base_uv;

    vec2 scrollPos = vec2(0.0);
    if (scrollSize.x > 0.0) scrollPos.x = scrollOffset.x / scrollSize.x;
    if (scrollSize.y > 0.0) scrollPos.y = scrollOffset.y / scrollSize.y;

    float t = time * TIME_SCALE;
    float par = parallaxIntensity / scale;

    vec3 col = mix(BG_BOTTOM, BG_TOP, clamp(texCoord0.y, 0.0, 1.0));

    vec2 buv = uv + scrollPos * 0.02 * par - vec2(aspect * 0.5, 0.5);
    float bandDist = dot(buv, normalize(vec2(-0.45, 0.9)));
    float band = exp(-bandDist * bandDist * 6.0);

    vec2 np = uv * 2.0 + scrollPos * 0.03 * par + vec2(t * 0.004, -t * 0.002);
    vec2 q = vec2(fbm(np), fbm(np + vec2(5.2, 1.3)));
    float n = fbm(np + 2.2 * q + vec2(t * 0.01, 0.0));

    float dens = smoothstep(0.30, 0.85, n);
    vec3 neb = mix(NEB_A, NEB_B, smoothstep(0.25, 0.75, q.x));
    neb = mix(neb, NEB_C, smoothstep(0.55, 0.95, n) * q.y);

    float dust = smoothstep(0.55, 0.80, fbm(np * 2.3 + 11.0));
    float mask = (0.25 + 0.95 * band) * NEBULA_STRENGTH;

    col += neb * (dens * 0.85 + dens * dens * dens * 0.6) * mask * (1.0 - 0.65 * dust);

#ifdef ENABLE_PLANET
    col = drawPlanet(uv + scrollPos * 0.015 * par, col, aspect);
#endif

    float px = size.y / 1080.0;
    vec2 sp = zoomed_frag / px;
    float dMul = 0.55 + 0.9 * band;

    vec3 stars = vec3(0.0);
    stars += starLayer(sp + scrollPos * 20.0  * par + 13.0, 48.0,  1.0, 0.9, clamp(0.55 * dMul, 0.0, 1.0), 0.0, t);
    stars += starLayer(sp + scrollPos * 45.0  * par + 71.0, 80.0,  2.0, 1.2, clamp(0.50 * dMul, 0.0, 1.0), 0.0, t);
    stars += starLayer(sp + scrollPos * 80.0  * par + 29.0, 130.0, 3.0, 1.6, clamp(0.45 * dMul, 0.0, 1.0), 0.0, t);
    stars += starLayer(sp + scrollPos * 130.0 * par + 5.0,  200.0, 4.0, 2.2, clamp(0.40 * dMul, 0.0, 1.0), 1.0, t);
    col += stars * STAR_BRIGHTNESS;

#ifdef ENABLE_SHOOTING_STARS
    float shoot = 0.0;
    for (int i = 0; i < SHOOTING_STAR_COUNT; i++) {
        shoot += shootingStar(uv, t, aspect, float(i) + 1.0);
    }
    col += vec3(0.75, 0.90, 1.0) * shoot;
#endif

    col = 1.0 - exp(-col * 1.4);
    vec2 vc = texCoord0 - 0.5;
    col *= 1.0 - VIGNETTE * clamp(dot(vc, vc) * 2.2, 0.0, 1.0);

    fragColor = vec4(col, 1.0);
}
