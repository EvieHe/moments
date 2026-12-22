#include <metal_stdlib>
using namespace metal;
[[ stitchable ]] half4 journalColorGrade(float2 position, half4 color, float b, float c, float s, float t, float m, float f) {
    float a=float(color.a);
    if(a<=0.0) return half4(0.0);
    float3 rgb=float3(color.rgb)/a;
    float gray=dot(rgb,float3(0.2126,0.7152,0.0722));
    rgb=mix(float3(gray),rgb,s);
    rgb=((rgb-0.5)*c+0.5+b+float3(t+m*0.5,-m,-t+m*0.5))*(1.0-f)+f*0.5;
    return half4(half3(clamp(rgb,0.0,1.0)*a),color.a);
}
