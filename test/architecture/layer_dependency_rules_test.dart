import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../support/table_test_runner.dart';
import 'architecture_test_support.dart';
import 'auto_track_layer_rules.dart';
import 'feature_import_rules.dart';

// 계층 규칙: 안쪽 계층(application, data, domain)은 화면(presentation)을 모름
const List<String> _innerLayerFolders = <String>[
  '/application/',
  '/data/',
  '/domain/',
];
final RegExp _presentationImport = RegExp(r'/presentation/');

// 계층 규칙: 기능 간 의존은 아래 목록의 방향만 허용 (순환 금지)
// trajectory <- auto_track / library <- analysis_queue / editor <- settings(내 상태·기본값) <- home, dev_tools (테스트 빌드 전용, 아무도 의존하지 않음) / auto_track <- device_tuning <- home, settings, editor
// field_feedback (테스트 빌드 전용 현장 디버깅): auto_track·library·trajectory 만 알고, editor 가 상수 판정 안에서 버튼만 씀
// shot_overlay (영상 위 부가 요소: 표식·수치): trajectory 만 알고, library(저장 형식)·editor(편집·영상 저장)·settings(거리 단위)가 씀
const Map<String, Set<String>>
_allowedFeatureDependencies = <String, Set<String>>{
  'trajectory': <String>{},
  // ads (광고 정책·SDK): core 와 trajectory(결과 미리보기)만 알고, editor(저장 중 광고)·home(복귀 광고)·settings(직접 보기)·dev_tools 가 씀
  // app_update (스토어 새 판 안내): 진행 중인 일(대기열·가져오기·저장)과 링크 열기만 알고, home·dev_tools 가 씀
  'app_update': <String>{
    'analysis_queue',
    'editor',
    'settings',
    'video_import',
  },
  'ads': <String>{},
  // review (별점 요청): core 만 알고, editor(저장 완료)·dev_tools 가 씀
  'review': <String>{},
  // pro (평생 이용권 결제·안내): core 만 알고, editor(잠긴 선·이어 저장)·home(시작 때 보유 확인)·settings(PRO 줄)가 씀
  'pro': <String>{'trajectory'},
  // analysis_limit (무료 하루 분석 수·다시 찾기 확인): 보관함 샷·분석 카드·임시 사본·PRO 안내를 알고, editor·home 이 분석 전에 씀
  'analysis_limit': <String>{
    'analysis_queue',
    'library',
    'pro',
    'video_import',
  },
  'auto_track': <String>{'trajectory'},
  'library': <String>{'pro', 'shot_overlay', 'trajectory'},
  'shot_overlay': <String>{'trajectory'},
  // video_import (고른 영상 하나씩 가져오기 상태·취소·공간 확인): core 만 알고, 분석 카드(analysis_queue)·홈(home)이 씀
  'video_import': <String>{},
  // analysis_queue: 분석 목록 시트가 소개 장면(intro)을 진행 장면으로 다시 씀
  'analysis_queue': <String>{'auto_track', 'intro', 'video_import'},
  'editor': <String>{
    'ads',
    'review',
    'analysis_limit',
    'pro',
    'auto_track',
    'field_feedback',
    'library',
    'shot_overlay',
    'trajectory',
  },
  'field_feedback': <String>{'auto_track', 'library', 'trajectory'},
  // intro (첫 실행 소개·질문 2개): 답을 분석 정확도(auto_track)·거리 단위(shot_overlay)에 저장하고, 기존 사용자는 editor·library 기록으로 판정
  'device_tuning': <String>{'auto_track'},
  'intro': <String>{
    'device_tuning',
    'auto_track',
    'editor',
    'library',
    'shot_overlay',
    'trajectory',
  },
  'settings': <String>{
    'ads',
    'pro',
    'device_tuning',
    'analysis_queue',
    'intro',
    'auto_track',
    'editor',
    'library',
    'shot_overlay',
    'trajectory',
    'video_import',
  },
  'dev_tools': <String>{
    'app_update',
    'review',
    'ads',
    'analysis_queue',
    'auto_track',
    'editor',
    'home',
    'library',
    'settings',
    'trajectory',
  },
  'home': <String>{
    'app_update',
    'ads',
    'analysis_limit',
    'pro',
    'device_tuning',
    'analysis_queue',
    'editor',
    'intro',
    'library',
    'settings',
    'trajectory',
    'video_import',
  },
};
final RegExp _featureImportPath = RegExp(r'features/([a-z_]+)/');

List<String> _readImports(File file) => importPathPattern
    .allMatches(readCodeWithoutComments(file))
    .map((RegExpMatch match) => match.group(1)!)
    .toList();

void main() {
  testRows(
    '계층 의존: 안쪽 계층·기능 간·domain 순수성·저장소·플러그인 import 방향',
    <String, void Function()>{
      'application·data·domain은 presentation을 import하지 않음': () {
        final List<String> violations = <String>[
          for (final File file in listDartFiles('lib/features'))
            if (_innerLayerFolders.any(toProjectPath(file).contains))
              for (final String importPath in _readImports(file))
                if (_presentationImport.hasMatch(importPath))
                  '${toProjectPath(file)}: $importPath',
        ];
        expect(violations, isEmpty, reason: violations.join('\n'));
      },
      '기능 간 import는 허용된 방향만 사용': () {
        final List<String> violations = <String>[];
        for (final File file in listDartFiles('lib/features')) {
          final String ownFeature = toProjectPath(file).split('/')[2];
          final Set<String>? allowed = _allowedFeatureDependencies[ownFeature];
          if (allowed == null) {
            violations.add('${toProjectPath(file)}: 목록에 없는 기능 $ownFeature');
            continue;
          }
          for (final String importPath in _readImports(file)) {
            final String? importedFeature = _featureImportPath
                .firstMatch(importPath)
                ?.group(1);
            if (importedFeature != null &&
                importedFeature != ownFeature &&
                !allowed.contains(importedFeature)) {
              violations.add('${toProjectPath(file)}: $importPath');
            }
          }
        }
        expect(violations, isEmpty, reason: violations.join('\n'));
      },
      'core·presentation은 features를 import하지 않음': () {
        final List<String> violations = <String>[
          for (final File file in <File>[
            ...listDartFiles('lib/core'),
            ...listDartFiles('lib/presentation'),
          ])
            for (final String importPath in _readImports(file))
              if (_featureImportPath.hasMatch(importPath))
                '${toProjectPath(file)}: $importPath',
        ];
        expect(violations, isEmpty, reason: violations.join('\n'));
      },
      '기능 의존 규칙 패턴이 위반 예시를 잡음': () {
        expect(
          _featureImportPath
              .firstMatch(
                "import 'package:ballpen_shot/features/editor/x.dart';",
              )!
              .group(1),
          'editor',
        );
        expect(
          _presentationImport.hasMatch('features/home/presentation/a.dart'),
          isTrue,
        );
      },
      ...readFeatureImportRules(),
      ...readAutoTrackLayerRules(),
    },
  );
}
