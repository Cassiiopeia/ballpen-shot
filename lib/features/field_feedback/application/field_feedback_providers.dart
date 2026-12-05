import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/field_feedback/application/field_feedback_live_sender.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_server.dart';
import 'package:ballpen_shot/features/field_feedback/application/previous_process_report.dart';

/// 피드백 보내기가 쓰는 전송기·서버
typedef FieldFeedbackServices = ({
  FieldFeedbackLiveSender sender,
  FieldFeedbackServer server,
});

/// 현장 피드백 조립 결과 (테스트 빌드에서 installFieldFeedback 이 교체, 그 밖에서 읽으면 오류)
final fieldFeedbackServicesProvider = Provider<FieldFeedbackServices>(
  (Ref ref) =>
      throw StateError('field feedback is not installed in this build'),
);

/// 직전 프로세스 보고 (테스트 빌드에서 installFieldFeedback 이 교체, 없으면 null)
final previousProcessReportProvider = Provider<PreviousProcessReport?>(
  (Ref ref) => null,
);
