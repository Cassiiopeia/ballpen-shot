// 보고서 테스트와 평가 스크립트가 함께 쓰는 환경 변수 이름

// 실제 영상 폴더(labels.csv 포함). 없으면 보고서 테스트를 건너뜀
const String videoDirectoryVariable = 'AUTO_TRACK_REAL_VIDEO_DIRECTORY';
// 영상별 지표 JSON을 저장할 파일 (없으면 출력만)
const String reportPathVariable = 'AUTO_TRACK_REPORT_PATH';
// 파일명 부분 일치 필터
const String filterVariable = 'AUTO_TRACK_FILE_FILTER';
// 오디오 조건 쉼표 목록: original 원본, none 트랙 없음, silent 무음 트랙, weak 약화 (기본 original)
const String audioConditionsVariable = 'AUTO_TRACK_AUDIO_CONDITIONS';
// 1이면 폰처럼 프레임을 JPEG로 한 번 거침
const String jpegVariable = 'AUTO_TRACK_JPEG';
// 프레임 번호 오프셋
const String offsetVariable = 'AUTO_TRACK_FRAME_OFFSET';
// 학습 모델 경로 시험(#148): Python onnxruntime 서버 명령 (예: python3 ort_server.py <모델 폴더> 1), 없으면 규칙 방식만
const String modelServerVariable = 'AUTO_TRACK_MODEL_SERVER';
