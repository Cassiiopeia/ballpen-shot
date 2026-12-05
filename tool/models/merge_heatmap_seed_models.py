"""공 히트맵 시드 3개 ONNX > 한 그래프 (#205): 입력 frames 공유, heatmap = ((h0 + h1) + h2) / 3 (float32)
앱 OnnxBallModelRuntime 이 세션 1개로 실행 (세션 3개면 ORT 메모리 영역 3개가 각자 최고치까지 커짐)
덧셈 순서·나눗셈은 기존 앱 평균(float32 로 h0 + h1 + h2 누적 후 / 3)과 같아 결과 비트 동일
visibility 출력은 앱이 쓰지 않아 뺌, 입출력 높이·너비는 가변 (동결 어드레스는 144x144 고정 선언이라 가변으로 바꿈, 노드·가중치 동일)

원본: ballpen-shot-fixtures model_b_heatmap/frozen 의 시드 0·1·2 (SHA256SUMS)
사용:
  python3 -I -B tool/models/merge_heatmap_seed_models.py assets/models/flight_fv3_seed_mean.onnx \
      <frozen>/flight_fv3_seed0.onnx <frozen>/flight_fv3_seed1.onnx <frozen>/flight_fv3_seed2.onnx
"""
import sys

import onnx
from onnx import TensorProto, compose, helper

FRAMES_INPUT = 'frames'
HEATMAP_OUTPUT = 'heatmap'


def merge(output_path, seed_paths):
    base = onnx.load(seed_paths[0])
    nodes, initializers = [], []
    for index, path in enumerate(seed_paths):
        prefixed = compose.add_prefix(onnx.load(path), prefix=f'seed{index}_')
        for node in prefixed.graph.node:
            # 시드별 입력 이름 > 공유 입력
            node.input[:] = [FRAMES_INPUT if name == f'seed{index}_{FRAMES_INPUT}' else name
                             for name in node.input]
            nodes.append(node)
        initializers.extend(prefixed.graph.initializer)
    # 평균 (기존 앱과 같은 순서: 시드 0 + 1 > + 2 > / 시드 수)
    count = helper.make_tensor('seed_count', TensorProto.FLOAT, [], [float(len(seed_paths))])
    running = f'seed0_{HEATMAP_OUTPUT}'
    for index in range(1, len(seed_paths)):
        summed = f'seed_sum_{index}'
        nodes.append(helper.make_node('Add', [running, f'seed{index}_{HEATMAP_OUTPUT}'], [summed]))
        running = summed
    nodes.append(helper.make_node('Div', [running, 'seed_count'], [HEATMAP_OUTPUT]))
    # 입출력 모양 [1, 9, 높이, 너비] > [1, 1, 높이, 너비] (높이·너비 가변)
    frames_input = helper.make_tensor_value_info(FRAMES_INPUT, TensorProto.FLOAT, [1, 9, 'height', 'width'])
    heatmap_output = helper.make_tensor_value_info(HEATMAP_OUTPUT, TensorProto.FLOAT, [1, 1, 'height', 'width'])
    graph = helper.make_graph(nodes, 'heatmap_seed_mean', [frames_input], [heatmap_output],
                              initializer=initializers + [count])
    model = helper.make_model(graph, opset_imports=base.opset_import)
    model.ir_version = base.ir_version
    onnx.checker.check_model(model)
    onnx.save(model, output_path)


if __name__ == '__main__':
    merge(sys.argv[1], sys.argv[2:])
