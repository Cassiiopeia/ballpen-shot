/// 선 질감: solid 볼펜, highlighter 형광펜, chalk 분필
enum TrajectoryTexture { solid, highlighter, chalk }

/// 꼬리 길이: full 전체 유지, long 긴 꼬리, short 짧은 꼬리
enum TrajectoryTail { full, long, short }

/// 선 끝: round 둥글게, tapered 꼬리 쪽으로 가늘어짐
enum TrajectoryLineEnd { round, tapered }

/// 효과 세기: off 끔, soft 약하게, strong 강하게
enum TrajectoryEffectLevel { off, soft, strong }

/// 머리 효과: none 끔, ball 흰 공, flare 반짝이는 빛, sparks 흩어지는 불티
enum TrajectoryHeadEffect { none, ball, flare, sparks }

/// 착지 효과: none 끔(기본), marker 움직이지 않는 자리 고리와 점, ripple 바닥에 퍼지는 고리, burst 짧은 빛줄기
enum TrajectoryLandingEffect { none, marker, ripple, burst }

/// 선 모양: solid 실선, dotted 점선
enum TrajectoryLinePattern { solid, dotted }
