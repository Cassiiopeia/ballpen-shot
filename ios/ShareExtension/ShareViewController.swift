import UIKit
import UniformTypeIdentifiers

// 공유 확장 (#332): 받은 영상 > App Group 보관함에 복사 > 앱 열기 > 닫기
// App Group·보관함 폴더·URL 스킴은 Runner/SharedVideoChannel.swift 와 같아야 함
final class ShareViewController: UIViewController {
  private static let appGroupIdentifier = "group.kr.suhsaechan.ballpenShot"
  private static let inboxDirectoryName = "SharedVideoInbox"
  private static let hostAppUrl = URL(string: "ballpenshot://shared-video")!
  private static let failedTitle = "영상을 가져오지 못했어요"
  private static let closeLabel = "닫기"

  private let spinner = UIActivityIndicatorView(style: .large)
  private var hasStarted = false

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = UIColor.black.withAlphaComponent(0.4)
    spinner.color = .white
    spinner.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(spinner)
    NSLayoutConstraint.activate([
      spinner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
      spinner.centerYAnchor.constraint(equalTo: view.centerYAnchor),
    ])
    spinner.startAnimating()
  }

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    guard !hasStarted else { return }
    hasStarted = true
    copySharedVideos()
  }

  // 영상 첨부만 순서대로 복사 (하나라도 담기면 앱 열기)
  private func copySharedVideos() {
    let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? [])
      .flatMap { $0.attachments ?? [] }
      .filter { $0.hasItemConformingToTypeIdentifier(UTType.movie.identifier) }
    guard
      let container = FileManager.default.containerURL(
        forSecurityApplicationGroupIdentifier: Self.appGroupIdentifier)
    else {
      showFailure()
      return
    }
    copyNext(providers[...], container: container, copiedCount: 0)
  }

  private func copyNext(_ providers: ArraySlice<NSItemProvider>, container: URL, copiedCount: Int) {
    guard let provider = providers.first else {
      DispatchQueue.main.async {
        if copiedCount > 0 { self.openHostApp() } else { self.showFailure() }
      }
      return
    }
    // 넘겨받은 임시 파일은 이 블록이 끝나면 지워져 안에서 복사
    provider.loadFileRepresentation(forTypeIdentifier: UTType.movie.identifier) { url, _ in
      let isCopied = url.map { self.storeInInbox($0, container: container) } ?? false
      self.copyNext(
        providers.dropFirst(), container: container, copiedCount: copiedCount + (isCopied ? 1 : 0))
    }
  }

  // 임시 폴더에 다 쓴 뒤 보관함으로 이동 (앱이 쓰는 중인 파일을 읽지 않게)
  private func storeInInbox(_ source: URL, container: URL) -> Bool {
    let fileManager = FileManager.default
    let entryName = "\(Int(Date().timeIntervalSince1970 * 1000))_\(UUID().uuidString)"
    let staging = container.appendingPathComponent("staging/\(entryName)", isDirectory: true)
    let inbox = container.appendingPathComponent(Self.inboxDirectoryName, isDirectory: true)
    do {
      try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)
      try fileManager.createDirectory(at: inbox, withIntermediateDirectories: true)
      try fileManager.copyItem(at: source, to: staging.appendingPathComponent(source.lastPathComponent))
      try fileManager.moveItem(at: staging, to: inbox.appendingPathComponent(entryName))
      return true
    } catch {
      try? fileManager.removeItem(at: staging)
      NSLog("[shared video] extension copy failed : %@", String(describing: type(of: error)))
      return false
    }
  }

  // 공유 확장은 extensionContext.open 을 쓸 수 없어 응답자 사슬의 UIApplication 으로 앱 열기
  private func openHostApp() {
    var responder: UIResponder? = self
    while let current = responder {
      if let application = current as? UIApplication {
        application.open(Self.hostAppUrl, options: [:], completionHandler: nil)
        break
      }
      responder = current.next
    }
    extensionContext?.completeRequest(returningItems: nil)
  }

  private func showFailure() {
    spinner.stopAnimating()
    let alert = UIAlertController(title: Self.failedTitle, message: nil, preferredStyle: .alert)
    alert.addAction(
      UIAlertAction(title: Self.closeLabel, style: .default) { _ in
        self.extensionContext?.completeRequest(returningItems: nil)
      })
    present(alert, animated: true)
  }
}
