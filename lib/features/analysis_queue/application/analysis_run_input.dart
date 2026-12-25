import 'dart:io';

/// 분석 시작 때의 입력(영상 파일 크기·수정 시각, 방식 설정을 담은 서비스) 기억 > 지금도 같은지 묻는 함수 (#556)
bool Function() watchAnalysisRunInput({
  required String videoPath,
  required Object Function() readService,
}) {
  (int, DateTime) readFileState() {
    final FileStat stat = FileStat.statSync(videoPath);
    return (stat.size, stat.modified);
  }

  final (int, DateTime) startedFileState = readFileState();
  final Object startedService = readService();
  return () =>
      identical(readService(), startedService) &&
      readFileState() == startedFileState;
}
