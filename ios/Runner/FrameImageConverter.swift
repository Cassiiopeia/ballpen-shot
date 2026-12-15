import CoreGraphics
import CoreVideo
import Foundation

/// 디코더 BGRA 화면 > 표시 방향·목표 크기 RGBA (위 행부터), 필요한 영역만 그림
/// 썸네일 경로처럼 CGContext 고품질 보간으로 축소, 회전은 preferredTransform 각도(0·90·180·270)로 같은 그리기에 포함
enum FrameImageConverter {
  /// BGRA 화소 버퍼 > 표시 방향·목표 크기 그림 중 region 만 RGBA (region 크기, 버퍼는 그리는 동안만 잠금)
  static func drawRotated(
    _ pixelBuffer: CVPixelBuffer, transform: CGAffineTransform, width: Int, height: Int, region: CGRect
  ) throws -> [UInt8] {
    CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }
    guard let image = makeImage(from: pixelBuffer) else {
      throw SequentialFrameError.readerFailed("pixel buffer")
    }
    return try drawRotated(image, transform: transform, width: width, height: height, region: region)
  }

  /// 잠긴 BGRA 화소 버퍼 > CGImage (복사 없이 버퍼를 가리킴, 잠금 안에서만 씀)
  private static func makeImage(from pixelBuffer: CVPixelBuffer) -> CGImage? {
    guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else { return nil }
    let width = CVPixelBufferGetWidth(pixelBuffer)
    let height = CVPixelBufferGetHeight(pixelBuffer)
    let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
    // BGRA 메모리 순서 = 32비트 리틀 엔디언 + 알파 앞
    let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
    guard
      let provider = CGDataProvider(
        dataInfo: nil, data: baseAddress, size: bytesPerRow * height, releaseData: { _, _, _ in })
    else { return nil }
    return CGImage(
      width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: bytesPerRow,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: bitmapInfo),
      provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
  }

  /// 원래 방향 그림 > 표시 방향으로 돌려 목표 크기에 그린 뒤 region 만 RGBA 바이트로 (위 행부터)
  private static func drawRotated(
    _ image: CGImage, transform: CGAffineTransform, width: Int, height: Int, region: CGRect
  ) throws -> [UInt8] {
    let regionWidth = Int(region.width), regionHeight = Int(region.height)
    var pixels = [UInt8](repeating: 0, count: regionWidth * regionHeight * 4)
    let isDrawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
      guard
        let context = CGContext(
          data: buffer.baseAddress, width: regionWidth, height: regionHeight, bitsPerComponent: 8,
          bytesPerRow: regionWidth * 4, space: CGColorSpaceCreateDeviceRGB(),
          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
      else { return false }
      context.interpolationQuality = .high
      // 전체 그림 좌표 > 영역 좌표 (CG 는 아래가 0 이라 위 여백만큼이 아니라 아래 여백만큼 이동)
      context.translateBy(x: -region.minX, y: -(CGFloat(height) - region.minY - region.height))
      let rotationDegrees = rotationDegreesOf(transform)
      let isQuarterTurn = rotationDegrees % 180 != 0
      // 돌리기 전 그림을 그릴 크기 (90·270 은 가로세로 맞바꿈)
      let drawWidth = CGFloat(isQuarterTurn ? height : width)
      let drawHeight = CGFloat(isQuarterTurn ? width : height)
      // CG 좌표(아래가 0): 시계 방향 90 > (0, h) 이동 뒤 -90도, 270 > (w, 0) 이동 뒤 +90도, 180 > (w, h) 이동 뒤 180도
      switch rotationDegrees {
      case 90:
        context.translateBy(x: 0, y: CGFloat(height))
        context.rotate(by: -.pi / 2)
      case 180:
        context.translateBy(x: CGFloat(width), y: CGFloat(height))
        context.rotate(by: .pi)
      case 270:
        context.translateBy(x: CGFloat(width), y: 0)
        context.rotate(by: .pi / 2)
      default:
        break
      }
      context.draw(image, in: CGRect(x: 0, y: 0, width: drawWidth, height: drawHeight))
      return true
    }
    guard isDrawn else { throw SequentialFrameError.readerFailed("context") }
    return pixels
  }

  /// preferredTransform > 시계 방향 회전 각도 (0, 90, 180, 270)
  static func rotationDegreesOf(_ transform: CGAffineTransform) -> Int {
    let degrees = Int((atan2(transform.b, transform.a) * 180 / .pi).rounded())
    return ((degrees % 360) + 360) % 360
  }
}
