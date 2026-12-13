#include <flutter/runtime_effect.glsl>
precision highp float;

uniform vec2 size;
uniform vec2 rotation;
uniform float slide;
out vec4 fragColor;

mat2 turn(float a) {
  return mat2(cos(a), sin(a), -sin(a), cos(a));
}

// Tapered, curved strokes meet at a smooth union.
float arm(vec3 p) {
  float h = (p.y + .49) / 1.02;
  p.x += .046 * sin(h * 3.14159);
  vec3 v = vec3(.69, 1.02, .09);
  p.y += .49;
  float t = clamp(dot(p, v) / dot(v, v), 0., 1.);
  return length(p - t * v) - (.232 + .092 * smoothstep(.14, 1., t));
}
float boxSdf(vec3 p,vec3 b) {
  vec3 q=abs(p)-b;
  return length(max(q,0.))+min(max(q.x,max(q.y,q.z)),0.);
}
float scene(vec3 p) {
  if (slide < .5) {
    float a = arm(p);
    float b = arm(vec3(-p.x, p.y, -p.z));
    float blend = max(.0, .31 - abs(a-b));
    return min(a,b) - blend*blend/.31*.25;
  }
  if (slide < 1.5) {
    p.xy = turn(-.48) * p.xy;
    vec3 a = p - vec3(.37,0.,0.);
    vec3 b = p + vec3(.37,0.,0.);
    a.yz = turn(-.65)*a.yz;
    b.yz = turn(.92)*b.yz;
    return min(length(vec2(length(a.xy)-.44,a.z)),
        length(vec2(length(b.xy)-.44,b.z)))-.135;
  }
  if (slide < 2.5) {
    p.yz = turn(.55)*p.yz;
    p.xz = turn(.72)*p.xz;
    p.y -= .36*clamp(floor(p.y/.36+.5),-1.,1.);
    return boxSdf(p, vec3(.59,.012,.59))-.087;
  }
  p.xz = turn(.68)*p.xz;
  p.yz = turn(.33)*p.yz;
  vec3 q=abs(p);
  float holes=min(length(q.xy),min(length(q.yz),length(q.xz)));
  return max(boxSdf(p,vec3(.485))-.075,.34-holes)-.052;
}

// A studio environment with long softboxes and a bank of windows.
vec3 studio(vec3 n,vec3 p) {
  vec3 r=reflect(vec3(0.,0.,-1.),n);
  float y=r.y+.14*sin(4.*r.x+1.)+.18*p.x;
  float light=.42+.21*y+.23*r.z+.17*sin(r.x*4.+y*2.);
  light+=.33*exp(-abs(y+.5)*6.);
  light*=.33+.67*smoothstep(-.36,-.19,y);
  vec3 c=mix(vec3(.003,.004,.093),vec3(.015,.143,1.),clamp(light*1.42,0.,1.));
  c+=vec3(.13,.21,.69)*pow(1.-max(0.,n.z),2.);
  c*=1.-.78*exp(-abs(y+.22)*20.);
  float strip=abs(r.x+.53*r.y+.22*p.x-.45);
  c+=vec3(.33,.48,1.)*exp(-strip*9.)*smoothstep(-.1,.6,r.y);
  c+=vec3(.96,1.,1.)*(1.-smoothstep(.038,.064,strip))*smoothstep(.15,.64,r.y);
  float edge=abs(y-.83+.2*r.x);
  c+=vec3(.7,.83,1.)*exp(-edge*28.);
  c+=vec3(.7,.84,1.)*exp(-abs(r.x+.87)*36.)*smoothstep(-.4,.45,r.y);
  vec2 panel=vec2(r.x+.42*r.y+.42, r.y-.38+.11*r.x);
  float frame=1.-smoothstep(.0,.024,max(abs(panel.x)-.19,abs(panel.y)-.29));
  frame*=smoothstep(-.36,.13,p.y);
  vec2 pane=abs(fract((panel+vec2(.19,.29))*vec2(7.9,5.17))-.5);
  c+=vec3(.79,.85,.96)*frame*(1.-smoothstep(.42,.51,max(pane.x,pane.y)))*smoothstep(.0,.4,r.z);
  c+=vec3(.23,.36,.88)*exp(-abs(y+.65)*24.);
  c+=vec3(.66,.81,1.)*pow(1.-abs(n.z),6.);
  return c;
}

void main() {
  vec2 uv=(FlutterFragCoord().xy/size-.5)*vec2(2.5,-2.05);
  vec3 ray=vec3(0.,0.,-1.);
  vec3 origin=vec3(uv,1.45);
  origin.xy=turn(-.10)*origin.xy;
  origin.yz=turn(rotation.y)*origin.yz;
  ray.yz=turn(rotation.y)*ray.yz;
  origin.xz=turn(rotation.x)*origin.xz;
  ray.xz=turn(rotation.x)*ray.xz;
  float t=.0;
  float d=1.;
  for(int i=0;i<44;i++) {
    d=scene(origin+ray*t);
    if(d<.0008 || t>2.9) break;
    t+=.84*d;
  }
  if(d>.005 || t>2.9) {fragColor=vec4(0.);return;}
  vec3 p=origin+ray*t;
  vec2 e=vec2(.001,0.);
  vec3 n=normalize(vec3(scene(p+e.xyy)-scene(p-e.xyy),
      scene(p+e.yxy)-scene(p-e.yxy),scene(p+e.yyx)-scene(p-e.yyx)));
  float ao=clamp(scene(p+n*.23)/.23,.33,1.);
  n.xz=turn(-rotation.x)*n.xz;
  n.yz=turn(-rotation.y)*n.yz;
  n.xy=turn(.10)*n.xy;
  float alpha=1.-smoothstep(.0008,.005,d);
  fragColor=vec4(min(vec3(1.),studio(n,p)*ao)*alpha,alpha);
}
