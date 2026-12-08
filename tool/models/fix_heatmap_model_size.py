"""히트맵 모델 입출력 높이·너비 고정본 (#320): 가변 [1, 9, height, width] > [1, 9, 크기, 크기], 노드·가중치 동일
iOS CoreML(MLProgram)은 고정 크기여야 빠름 (맥 M3 Pro 576x576: 가변 61ms, 고정 10.7ms, CPU 76ms)
앱은 크기 이하 입력을 오른쪽·아래 0 으로 채워 넣고 출력에서 원래 크기만 잘라 냄 (ios HeatmapCoreMlChannel.swift)

사용:
  python3 -I -B tool/models/fix_heatmap_model_size.py assets/models/flight_fv3_seed_mean.onnx \
      assets/models/flight_fv3_seed_mean_576.onnx 576
"""
import sys

import onnx

SIZE_DIM_PARAMS = ('height', 'width')


def fix_size(input_path, output_path, size):
    model = onnx.load(input_path)
    for value in list(model.graph.input) + list(model.graph.output):
        for dim in value.type.tensor_type.shape.dim:
            if dim.dim_param in SIZE_DIM_PARAMS:
                dim.Clear()
                dim.dim_value = size
    onnx.checker.check_model(model)
    onnx.save(model, output_path)


if __name__ == '__main__':
    fix_size(sys.argv[1], sys.argv[2], int(sys.argv[3]))
