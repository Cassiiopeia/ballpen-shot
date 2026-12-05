"""현장 피드백 재분석·M6 v2 대조용 ONNX 서버: 앱 OnnxBallModelRuntime 과 같은 에셋, 히트맵은 시드 3개 차례 실행 > float32 합 / 3
stdin: {"model": "address|flight|sound", "shape": [...]} 한 줄 + float32 바이트 / stdout: {"shape", "ms"} 한 줄 + float32 바이트
사용: ort_server_seeds.py <assets/models 폴더> [스레드 수]"""
import json, sys, time
import numpy as np, onnxruntime as ort

folder = sys.argv[1]
threads = int(sys.argv[2]) if len(sys.argv) > 2 else 1
options = ort.SessionOptions()
options.intra_op_num_threads = threads
options.inter_op_num_threads = 1
def load(file):
    return ort.InferenceSession(f'{folder}/{file}', options, providers=['CPUExecutionProvider'])
sessions = {
    'address': [load(f'address_v1_seed{s}.onnx') for s in range(3)],
    'flight': [load(f'flight_fv3_seed{s}.onnx') for s in range(3)],
    'sound': [load('impact_sound.onnx')],
}
stdin, stdout = sys.stdin.buffer, sys.stdout.buffer
while True:
    line = stdin.readline()
    if not line:
        break
    request = json.loads(line)
    shape = request['shape']
    data = np.frombuffer(stdin.read(int(np.prod(shape)) * 4), dtype='<f4').reshape(shape)
    group = sessions[request['model']]
    begin = time.perf_counter()
    if request['model'] == 'sound':
        output = group[0].run(None, {group[0].get_inputs()[0].name: data})[0].astype('<f4')
    else:
        total = None
        for session in group:
            heatmap = session.run(['heatmap'], {'frames': data})[0].astype('<f4')
            total = heatmap.copy() if total is None else (total + heatmap).astype('<f4')
        output = (total / np.float32(len(group))).astype('<f4')
    elapsed = (time.perf_counter() - begin) * 1000
    stdout.write((json.dumps({'shape': list(output.shape), 'ms': round(elapsed, 3)}) + '\n').encode())
    stdout.write(output.tobytes())
    stdout.flush()
