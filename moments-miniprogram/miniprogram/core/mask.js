function maskModule(){
 function input(rgba,w,h){if(rgba.length!==w*h*4||w!==320||h!==320)throw Error('expected 320x320 RGBA');
 const n=w*h,out=new Float32Array(n*3),mean=[.485,.456,.406],sd=[.229,.224,.225];let peak=0;for(let i=0;i<n;i++)for(let c=0;c<3;c++)peak=Math.max(peak,rgba[i*4+c]);if(!peak)throw Error('empty RGB image');
 for(let i=0;i<n;i++)for(let c=0;c<3;c++)out[c*n+i]=(rgba[i*4+c]/peak-mean[c])/sd[c];return out;}
 function normalize(values,w,h){if(values.length!==w*h||w<=0||h<=0)throw Error('invalid mask');let lo=Infinity,hi=-Infinity;for(const v of values){if(!Number.isFinite(v))throw Error('nonfinite mask');lo=Math.min(lo,v);hi=Math.max(hi,v);}if(hi-lo<1e-6)throw Error('constant mask: no usable foreground');const out=new Float32Array(values.length);for(let i=0;i<out.length;i++)out[i]=(values[i]-lo)/(hi-lo);return out;}
 function composite(rgba,w,h,mask,mw,mh){if(!Number.isInteger(w)||!Number.isInteger(h)||w<=0||h<=0||w*h>4e6||rgba.length!==w*h*4||!Number.isInteger(mw)||!Number.isInteger(mh)||mw<=0||mh<=0||mask.length!==mw*mh)throw Error('invalid image dimensions');const out=new Uint8ClampedArray(rgba);
 for(let y=0;y<h;y++)for(let x=0;x<w;x++){const u=Math.max(0,Math.min(mw-1,(x+.5)*mw/w-.5)),v=Math.max(0,Math.min(mh-1,(y+.5)*mh/h-.5));const a=Math.floor(u),b=Math.floor(v),c=Math.min(a+1,mw-1),d=Math.min(b+1,mh-1),fx=u-a,fy=v-b;const alpha=(mask[b*mw+a]*(1-fx)+mask[b*mw+c]*fx)*(1-fy)+(mask[d*mw+a]*(1-fx)+mask[d*mw+c]*fx)*fy;const i=(y*w+x)*4;out[i+3]=Math.round(out[i+3]*Math.max(0,Math.min(1,alpha)));}return out;}
 return {input,normalize,composite};
}
module.exports=maskModule();
