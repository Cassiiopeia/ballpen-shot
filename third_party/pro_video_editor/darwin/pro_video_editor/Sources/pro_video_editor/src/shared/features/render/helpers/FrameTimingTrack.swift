import AVFoundation

/// 4K 60fps 유지: 출력 프레임 시각을 원본 영상 트랙에 맞춤 (자체 합성기의 H.264 4K 프리셋은 지정이 없으면 30fps)
/// 늘인 구간(배속·끝 멈춤)은 원본 타이밍도 늘어나므로, 원본을 제 속도로 채운 타이밍 전용 트랙을 추가
///
/// - Returns: 프레임 타이밍 기준 트랙 ID, 대상이 아니면 `kCMPersistentTrackID_Invalid`
func addFrameTimingTrack(
  to composition: AVMutableComposition,
  videoTrackID: CMPersistentTrackID,
  instructions: [AVVideoCompositionInstructionProtocol],
  renderSize: CGSize,
  frameDuration: CMTime
) async throws -> CMPersistentTrackID {
  // 대상: 1080p 초과, 30fps 초과
  guard renderSize.width * renderSize.height > 1920 * 1088,
    Double(frameDuration.timescale) / Double(frameDuration.value) > 30,
    let videoTrack = composition.track(withTrackID: videoTrackID)
  else { return kCMPersistentTrackID_Invalid }

  // 늘인 구간 없음: 영상 트랙 그대로 기준 (추가 디코딩 없음)
  let segments = videoTrack.segments.filter { !$0.isEmpty }
  let hasScaledSegment = segments.contains {
    CMTimeCompare($0.timeMapping.source.duration, $0.timeMapping.target.duration) != 0
  }
  guard hasScaledSegment else { return videoTrackID }

  guard
    let timingTrack = composition.addMutableTrack(
      withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
  else { return kCMPersistentTrackID_Invalid }

  // 구간별 채움: 제 속도 구간은 같은 원본 범위, 늘인 구간은 원본 처음부터 반복
  for segment in segments {
    guard let url = segment.sourceURL else { continue }
    // 트랙은 asset 을 붙잡지 않음: 삽입이 끝날 때까지 asset 보관
    let asset = AVURLAsset(url: url)
    let tracks = try await asset.loadTracks(withMediaType: .video)
    guard let source = tracks.first(where: { $0.trackID == segment.sourceTrackID }) else {
      continue
    }
    let mapping = segment.timeMapping
    if CMTimeCompare(mapping.source.duration, mapping.target.duration) == 0 {
      try withExtendedLifetime(asset) {
        try timingTrack.insertTimeRange(mapping.source, of: source, at: mapping.target.start)
      }
      continue
    }
    let sourceRange = try await source.load(.timeRange)
    var filled = CMTime.zero
    while filled < mapping.target.duration {
      let length = CMTimeMinimum(sourceRange.duration, mapping.target.duration - filled)
      try timingTrack.insertTimeRange(
        CMTimeRange(start: sourceRange.start, duration: length), of: source,
        at: mapping.target.start + filled)
      filled = filled + length
    }
    withExtendedLifetime(asset) {}
  }

  // 합성 지시에 요구 트랙으로 넣어야 타이밍이 적용됨 (그림에는 안 씀)
  for case let instruction as CustomVideoCompositionInstruction in instructions {
    instruction.requireTimingTrack(timingTrack.trackID)
  }
  return timingTrack.trackID
}
