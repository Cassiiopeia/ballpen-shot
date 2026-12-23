import 'gray_frame.dart';
import 'plane_transform.dart';

// 비행 점 추적 공통 자료형 (후보·연결·문·추적 입력·출력 점)

/// 비행 공 후보 점: 기준 좌표(px), 부호 응답(+밝은 점, -어두운 점), 갈색 정도(앞쪽 프레임만, 그 외 0)
typedef FlightDot = ({double x, double y, double response, double brownness});

/// 연결된 점 하나: 프레임 번호와 후보
typedef LinkedFlightDot = ({int frameIndex, FlightDot dot});

/// 시작점 고정: 그 프레임의 후보 하나에서 출발
typedef FlightSeed = ({int frameIndex, FlightDot dot});

/// 연결 결과: 시간순 점, 모든 가설이 끝나 추적이 멈췄는지
typedef FlightLink = ({List<LinkedFlightDot> points, bool isTerminated});

/// 후보를 찾을 원: 예측 위치(기준 좌표)와 문 반경 (px)
typedef GateCircle = ({double x, double y, double radius});

/// 점 추적에 넣는 영역 한 장: 추적 순번(30fps 간격 연속 번호), 밝기, 파랑(갈색 판정 구간만, 그 외 null),
/// 이 장을 정합에 넣으며 새로 정해진 카메라 변환 (기준 앞 순번은 기준 장에 몰림)
typedef FlightScanFrame = ({
  int sample,
  GrayFrame brightness,
  GrayFrame? blue,
  Map<int, PlaneTransform> transforms,
});

/// 추적 설정: 임팩트·카메라 기준 순번, 정지 공 위치(영역 좌표, 기준 프레임), 지면 경계 행
typedef FlightScanSetup = ({
  int impactSample,
  int referenceSample,
  double ballX,
  double ballY,
  int groundLimitRow,
});
