// Pearlescent sheen clipped to a pill (corner radius = half the height).
// values: x = strength, y = bands along the sweep, z = angle (degrees, 0 = bands vertical, sweeping left to right), w = drift speed (cycles/sec).
float4 shade(float2 uv, constant OmniShader& shader) {
    float strength = clamp(shader.values.x, 0.0, 1.0);
    float frequency = max(shader.values.y, 0.1);
    float2 size = shader.size;
    float2 p = uv * size - size * 0.5;
    float radius = min(size.x, size.y) * 0.5;
    float2 q = abs(p) - size * 0.5 + radius;
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
    float inside = clamp(0.5 - d, 0.0, 1.0);
    float angle = shader.values.z * M_PI_F / 180.0;
    float2 dir = float2(cos(angle), sin(angle));
    float extent = abs(dir.x) * size.x + abs(dir.y) * size.y;
    float along = dot(p, dir) / extent + 0.5;
    float phase = (along * frequency - shader.time * shader.values.w) * 2.0 * M_PI_F;
    float3 pearl = 0.65 + 0.35 * cos(phase + float3(0.0, 2.1, 4.2));
    float band = pow(0.5 + 0.5 * cos(phase), 6.0);
    float4 accent = shader.colors[omni_accent];
    return float4(mix(accent.rgb, pearl, 0.7), strength * (0.12 + 0.5 * band) * accent.a * inside);
}
