#version 460 core

// The viewer's lens glass, drawn as a backdrop filter: one read of what is
// behind the pane, bent only inside a band along its edge, saturated, its
// bright parts pulled down, tinted, and lit along the rim. The interior is a
// single plain read, so a pane costs one pass over its own pixels.

#include <flutter/runtime_effect.glsl>

// Set by the engine for an image filter: the size of uBackdrop in pixels.
uniform vec2 uSize;
// The pane in uBackdrop's pixels: left, top, width, height.
uniform vec4 uRect;
// Corner radius, refraction band width and the deepest bend, in pixels.
uniform float uRadius;
uniform float uBand;
uniform float uBend;
// Tint, premultiplied by nothing: rgb and the share it takes of the body.
uniform vec4 uTint;
// Saturation of the backdrop, how far bright backdrop is pulled down, the
// rim light's strength and width in pixels, and the pane's presence.
uniform float uSaturation;
uniform float uShade;
uniform float uRimLight;
uniform float uRimWidth;
uniform float uPresence;

uniform sampler2D uBackdrop;

out vec4 fragColor;

const vec3 kLuma = vec3(0.2126, 0.7152, 0.0722);
// Light from the upper left, as the rim is lit across the app.
const vec2 kLight = vec2(-0.7071, -0.7071);

// Signed distance to a rounded rectangle centred on the origin: negative
// inside, in pixels.
float sdRoundRect(vec2 p, vec2 halfSize, float r) {
  vec2 q = abs(p) - halfSize + r;
  return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

// Outward normal of the same shape, with the corners rounded wider than the
// shape itself so the bend turns smoothly around them.
vec2 roundRectNormal(vec2 p, vec2 halfSize, float r) {
  vec2 q = abs(p) - halfSize + r;
  vec2 n = q.x > 0.0 && q.y > 0.0
      ? normalize(q)
      : (q.x > q.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0));
  return n * sign(p);
}

// A GLES texture is bottom-up on the engines that still flip it by hand;
// the engines that dropped the flip say so with
// IMPELLER_OPENGLES_UNFLIPPED_DEPRECATED, and their textures are top-down.
vec4 backdropAt(vec2 px) {
  vec2 uv = clamp(px, vec2(0.5), uSize - 0.5) / uSize;
#if defined(IMPELLER_TARGET_OPENGLES) && !defined(IMPELLER_OPENGLES_UNFLIPPED_DEPRECATED)
  uv.y = 1.0 - uv.y;
#endif
  return texture(uBackdrop, uv);
}

void main() {
  vec2 px = FlutterFragCoord().xy;
  vec4 plain = backdropAt(px);

  vec2 halfSize = uRect.zw * 0.5;
  vec2 p = px - (uRect.xy + halfSize);
  float r = min(uRadius, min(halfSize.x, halfSize.y));
  float d = sdRoundRect(p, halfSize, r);
  if (d > 0.5) {
    fragColor = plain;
    return;
  }

  // Depth into the pane from its edge, 0 at the rim.
  float depth = -d;
  vec2 normal = roundRectNormal(p, halfSize, min(r * 1.5, min(halfSize.x, halfSize.y)));

  vec4 seen = plain;
  if (depth < uBand) {
    // A circular profile across the band: flat where the band meets the
    // interior, steepest at the rim. The read is pulled toward the centre,
    // so the edge shows a compressed copy of what lies inside it.
    float t = 1.0 - depth / uBand;
    float bend = (1.0 - sqrt(max(1.0 - t * t, 0.0))) * uBend;
    seen = backdropAt(px - normal * bend);
  }

  vec3 color = seen.rgb;
  float luma = dot(color, kLuma);
  color = max(mix(vec3(luma), color, uSaturation), 0.0);
  luma = dot(color, kLuma);
  color *= 1.0 - uShade * luma * luma;
  color = mix(color, uTint.rgb, uTint.a);

  // The rim catches the light on the edges facing it and the edges facing
  // away, fading over a few pixels into the body.
  float facing = abs(dot(normal, kLight));
  float rim = (1.0 - smoothstep(0.0, uRimWidth, depth)) * facing * facing;
  color += vec3(rim * uRimLight);

  color = mix(plain.rgb, min(color, 1.0), uPresence);
  fragColor = vec4(color, 1.0);
}
