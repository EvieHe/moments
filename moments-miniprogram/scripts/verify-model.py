"""CPU smoke of the exact bundled ONNX tensor contract; not WeChat-device acceptance."""
from pathlib import Path
import numpy as np
import onnxruntime as ort
model=Path(__file__).resolve().parent.parent/'.local-models/u2netp.onnx'
opts=ort.SessionOptions()
opts.intra_op_num_threads=2
opts.inter_op_num_threads=1
session=ort.InferenceSession(str(model),sess_options=opts,providers=['CPUExecutionProvider'])
inputs=session.get_inputs()
assert len(inputs)==1 and inputs[0].name=='input.1', [(x.name,x.shape) for x in inputs]
assert inputs[0].shape==[1,3,320,320], inputs[0].shape
assert any(x.name=='1959' for x in session.get_outputs())
rgb=np.full((320,320,3),230,dtype=np.float32)
y,x=np.ogrid[:320,:320]
rgb[(x-100)**2+(y-145)**2<55**2]=[158,63,36]
rgb[(x>200)&(x<278)&(y>95)&(y<220)]=[35,89,125]
tensor=((rgb/np.max(rgb)-np.array([.485,.456,.406],dtype=np.float32))/np.array([.229,.224,.225],dtype=np.float32)).transpose(2,0,1)[None]
result=session.run(['1959'],{'input.1':np.ascontiguousarray(tensor)})[0]
assert result.shape==(1,1,320,320) and result.dtype==np.float32
assert np.isfinite(result).all() and float(result.max()-result.min())>1e-6
print('PASS exact ONNX CPU inference tensor contract; synthetic image, not accuracy or device evidence')
