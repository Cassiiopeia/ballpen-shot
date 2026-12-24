import 'package:ballpen_shot/features/intro/application/intro_language.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';

/// 소개의 장면 글과 버튼, 두 질문: 언어마다 한 벌
enum IntroTexts {
  korean(
    title: '공이 날아간 선을 그려요',
    line: '스윙 영상만 고르면 돼요',
    next: '다음',
    skip: '건너뛰기',
    pickVideo: BsLabels.pickVideo,
    confirm: '확인',
    sceneDescription: '골퍼가 친 공이 날아가며 선이 그려지는 그림',
    pickTitle: '내 선 고르기',
    continueWithFreeLine: '투어로 계속',
    questionsTitle: '나에게 맞게',
    distanceQuestion: '거리',
    analysisQuestion: '분석',
    meter: '미터',
    yard: '야드',
    fast: '빠르게',
    best: '가장 정확하게',
    timePerShotHint: '한 샷에 빠르게 약 3분 · 가장 정확하게 약 7~12분',
    changeLaterHint: '휴대폰마다 달라요 · 설정에서 바꿀 수 있어요',
  ),
  japanese(
    title: 'ボールの軌道を描きます',
    line: 'スイング動画を選ぶだけ',
    next: '次へ',
    skip: 'スキップ',
    pickVideo: '動画を選ぶ',
    confirm: 'OK',
    sceneDescription: 'ゴルファーが打ったボールの軌道が線で描かれる絵',
    pickTitle: '自分の線を選ぶ',
    continueWithFreeLine: 'ツアーで続ける',
    questionsTitle: '自分に合わせる',
    distanceQuestion: '距離',
    analysisQuestion: '解析',
    meter: 'メートル',
    yard: 'ヤード',
    fast: '速く',
    best: '最も正確に',
    timePerShotHint: '1ショット: 速く約3分 · 正確に約7〜12分',
    changeLaterHint: '端末により異なります · 設定で変更できます',
  ),
  english(
    title: 'See your ball flight',
    line: 'Just pick a swing video',
    next: 'Next',
    skip: 'Skip',
    pickVideo: 'Choose a video',
    confirm: 'Done',
    sceneDescription:
        'Illustration of a golfer hitting a ball with its flight drawn as a line',
    pickTitle: 'Pick your line',
    continueWithFreeLine: 'Continue with Tour',
    questionsTitle: 'Make it yours',
    distanceQuestion: 'Units',
    analysisQuestion: 'Analysis',
    meter: 'Meters',
    yard: 'Yards',
    fast: 'Fast',
    best: 'Most accurate',
    timePerShotHint: 'Per shot: fast about 3 min · accurate 7–12 min',
    changeLaterHint: 'Varies by phone · Change in Settings',
  );

  const IntroTexts({
    required this.title,
    required this.line,
    required this.next,
    required this.skip,
    required this.pickVideo,
    required this.confirm,
    required this.sceneDescription,
    required this.pickTitle,
    required this.continueWithFreeLine,
    required this.questionsTitle,
    required this.distanceQuestion,
    required this.analysisQuestion,
    required this.meter,
    required this.yard,
    required this.fast,
    required this.best,
    required this.timePerShotHint,
    required this.changeLaterHint,
  });

  factory IntroTexts.of(IntroLanguage language) => switch (language) {
    IntroLanguage.korean => IntroTexts.korean,
    IntroLanguage.japanese => IntroTexts.japanese,
    IntroLanguage.english => IntroTexts.english,
  };

  final String title;
  final String line;
  final String next;
  final String skip;
  final String pickVideo;
  final String confirm;
  final String sceneDescription;
  final String pickTitle;
  // 잠긴 선을 미리 보는 중의 버튼 (첫 프리셋 이름)
  final String continueWithFreeLine;
  final String questionsTitle;
  final String distanceQuestion;
  final String analysisQuestion;
  final String meter;
  final String yard;
  final String fast;
  final String best;
  final String timePerShotHint;
  final String changeLaterHint;
}
