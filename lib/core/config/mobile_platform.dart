import 'dart:io';

import 'package:flutter/foundation.dart';

/// Android·iOS 앱에서 실행 중 (웹·데스크톱 시험은 false)
bool get isMobilePlatform => !kIsWeb && (Platform.isAndroid || Platform.isIOS);
