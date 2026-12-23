// Låseskærmens ur som glas. Tallene er målt på ægte iOS 26-låseskærme (samme billede, samme tidspunkt) og regnet efter
// punkt for punkt: baggrunden sløres 16 pt, lysnes 23 %, og de yderste 4 pt af cifret bryder lyset op til 40 pt indad.
#include <metal_stdlib>
using namespace metal;

struct GlassUniforms {
    float4 rect;        // cifrenes felt i viewet (pt): x, y, bredde, højde
    float2 view;        // viewets størrelse (pt)
    float2 screen;      // skærmens størrelse (pt)
    float2 wallScale;   // baggrundens uv = p * wallScale + wallBias
    float2 wallBias;
    float4 color;       // farve og hvor dækkende den er (0 = kun lys)
    float2 light;       // lysets retning
    float shine;        // lysstribens styrke
    float glow;         // hvor meget glasset lysner
    float dim;          // baggrundens mørke (0–1)
    float noteShade;    // mørket bag notifikationerne nederst (0–1)
    float unit;         // pt pr. målt pt (skærmens bredde / 393)
    float fieldScale;   // afstandsfeltets pixels pr. pt
    float pixels;       // skærmpixels pr. pt
    float zone;         // kantens bredde (målte pt)
    float2 pad;
};

struct GlassVertex {
    float4 position [[position]];
    float2 p;           // pt i viewet
    float2 uv;          // i afstandsfeltet
};

vertex GlassVertex clockGlassVertex(uint id [[vertex_id]], constant GlassUniforms &u [[buffer(0)]]) {
    float2 c = float2(id & 1, id >> 1);
    GlassVertex o;
    o.p = u.rect.xy + c * u.rect.zw;
    o.uv = c;
    float2 n = o.p / u.view * 2 - 1;
    o.position = float4(n.x, -n.y, 0, 1);
    return o;
}

fragment float4 clockGlassFragment(GlassVertex in [[stage_in]], constant GlassUniforms &u [[buffer(0)]],
                                   texture2d<float> field [[texture(0)]], texture2d<float> soft [[texture(1)]],
                                   texture2d<float> clear [[texture(2)]]) {
    constexpr sampler s(filter::linear, address::clamp_to_edge);
    float px = field.sample(s, in.uv).r;
    float cover = saturate(px / u.fieldScale * u.pixels + 0.5);
    float d = px / (u.fieldScale * u.unit);     // målte pt fra kanten
    if (d < -1.6) { return float4(0); }

    // Retningen ud mod den nærmeste kant
    float2 e = 1.5 / float2(field.get_width(), field.get_height());
    float2 g = float2(field.sample(s, in.uv + float2(e.x, 0)).r - field.sample(s, in.uv - float2(e.x, 0)).r,
                      field.sample(s, in.uv + float2(0, e.y)).r - field.sample(s, in.uv - float2(0, e.y)).r);
    float len = length(g);
    float2 n = len > 1e-3 ? -g / len : float2(0);

    // Ved kanten ses baggrunden længere inde (glasset krummer), og den er mindre sløret
    float t = saturate(1 - d / u.zone);
    float2 p = in.p - n * (10 * u.zone * u.unit * t * sqrt(t));
    float2 uv = p * u.wallScale + u.wallBias;
    float3 c = mix(soft.sample(s, uv).rgb, clear.sample(s, uv).rgb, t);
    c *= (1 - u.dim) * (1 - 0.345 * u.noteShade * smoothstep(200.0, 500.0, p.y / u.screen.y * 852));

    c = c * 0.96 + u.color.rgb * u.glow;
    c = mix(c, u.color.rgb, u.color.a);

    // Lyset fanger kanten dér, hvor den vender mod lyset, og på den modsatte side
    float facing = u.shine * smoothstep(0.6, 1.0, abs(dot(n, u.light)));
    c += (1 - c) * saturate(facing * 0.8 * (1 - smoothstep(0.1, 1.1, d)));

    // En hårfin genskinslinje 0,83 pt uden for kanten, dér hvor lysstriben er
    float hair = facing * 0.26 * saturate(1 - abs(d + 0.83) * u.unit * u.pixels / 0.9) * (1 - cover);
    return float4(saturate(c) * cover + hair, cover + hair);
}
