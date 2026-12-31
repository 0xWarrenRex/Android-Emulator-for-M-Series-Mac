"""Convert the OpenCV Zoo SFace 2021dec weights to a Core ML neural network."""
from pathlib import Path
import hashlib, subprocess, sys, tempfile
import onnx
import numpy as np
import coremltools as ct
from coremltools.models import datatypes
from coremltools.models.neural_network import NeuralNetworkBuilder

url = 'https://media.githubusercontent.com/media/opencv/opencv_zoo/main/models/face_recognition_sface/face_recognition_sface_2021dec.onnx'
digest = '0ba9fbfa01b5270c96627c4ef784da859931e02f04419c829e83484087c34e79'
with tempfile.TemporaryDirectory() as folder:
    path = Path(sys.argv[1]) if len(sys.argv)>1 and sys.argv[1]!="--verify" else Path(folder)/'net.onnx'
    if len(sys.argv)==1 or sys.argv[1]=="--verify":
        subprocess.run(['curl','--proto','=https','--proto-redir','=https','-fsSL',url,'-o',str(path)],check=True)
    if hashlib.sha256(path.read_bytes()).hexdigest()!=digest:
        raise ValueError('Unexpected face model digest')
    network_bytes=path.read_bytes()
    graph = onnx.load_model_from_string(network_bytes).graph
weights = {t.name:onnx.numpy_helper.to_array(t) for t in graph.initializer}
b = NeuralNetworkBuilder([('data',datatypes.Array(3,112,112))],[('fc1',datatypes.Array(128))])
last = 'data'
for layer in graph.node:
    out = layer.output[0]
    attrs = {a.name:onnx.helper.get_attribute_value(a) for a in layer.attribute}
    args = [weights[name] for name in layer.input[1:]]
    kw = dict(name=out,input_name=last,output_name=out)
    op = layer.op_type
    if op in ('Sub','Mul','Dropout'):
        continue
    if op=='Conv':
        w=args[0]
        t,l,d,r=attrs['pads']
        b.add_convolution(out,w.shape[1],w.shape[0],*attrs['kernel_shape'],*attrs['strides'],'valid',attrs['group'],
                          w.transpose(2,3,1,0),None,False,input_name=last,output_name=out,
                          padding_top=t,padding_left=l,padding_bottom=d,padding_right=r)
    elif op=='BatchNormalization':
        b.add_batchnorm(channels=len(args[0]),gamma=args[0],beta=args[1],mean=args[2],variance=args[3],epsilon=attrs['epsilon'],**kw)
    elif op=='PRelu':
        b.add_activation(non_linearity='PRELU',params=args[0].reshape(-1),**kw)
    elif op=='Flatten':
        b.add_flatten(mode=0,**kw)
    elif op=='Gemm':
        b.add_inner_product(W=args[0],b=args[1],input_channels=args[0].shape[1],output_channels=args[0].shape[0],has_bias=True,**kw)
    else:
        raise ValueError(op)
    last=out
b.set_pre_processing_parameters(image_input_names=['data'],image_scale=1/128,red_bias=-127.5/128,green_bias=-127.5/128,blue_bias=-127.5/128)
b.spec.description.metadata.shortDescription='SFace 2021dec, converted from OpenCV Zoo. Apache-2.0.'
ct.utils.save_spec(b.spec,'SFace.mlmodel')
if '--verify' in sys.argv:
    import onnxruntime as ort
    from PIL import Image
    network = ct.models.MLModel('SFace.mlmodel',compute_units=ct.ComputeUnit.CPU_ONLY)
    reference=ort.InferenceSession(network_bytes,providers=['CPUExecutionProvider'])
    rgb=np.random.default_rng(42).integers(0,256,(112,112,3),dtype=np.uint8)
    a=reference.run(None,{'data':rgb.transpose(2,0,1).astype(np.float32)[None]})[0].reshape(-1)
    c=network.predict({'data':Image.fromarray(rgb)})['fc1'].reshape(-1)
    score=np.dot(a,c)/np.linalg.norm(a)/np.linalg.norm(c)
    print('Core ML / ONNX cosine:',score)
    if not score>0.999:raise ValueError('Model conversion mismatch')
