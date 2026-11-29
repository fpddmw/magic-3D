// Planck spectra sampled at 20 nm (380..780 nm), CIE 1931 2-degree observer,
// converted to linear sRGB and normalized to red. Exposure is artistic.
vec3 fire_radiance(float heat) {
    float t = clamp(heat * 1.22, 0.0, 1.0);
    vec3 tint = mix(vec3(1.0, 0.008, 0.0), vec3(1.0, 0.208, 0.0), smoothstep(0.11, 0.43, t)); // 1000..1800 K
    tint = mix(tint, vec3(1.0, 0.436, 0.116), smoothstep(0.40, 0.72, t)); // 2800 K
    tint = mix(tint, vec3(1.0, 0.713, 0.474), smoothstep(0.70, 1.0, t)); // 4400 K
    return tint * (0.06 * t + 5.6 * t * t * t);
}
