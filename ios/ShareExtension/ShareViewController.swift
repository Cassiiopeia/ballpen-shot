import UIKit
import UniformTypeIdentifiers

// 공유 확장 (#332): 받은 영상 > App Group 보관함에 복사 > 앱 열기 > 닫기
// App Group·보관함 폴더·URL 스킴은 Runner/SharedVideoChannel.swift 와 같아야 함
final class ShareViewController: UIViewController {
  private static let appGroupIdentifier = "group.kr.suhsaechan.ballpenShot"
  private static let inboxDirectoryName = "SharedVideoInbox"
  private static let hostAppUrl = URL(string: "ballpenshot://shared-video")!
  // 문구 원본: ShareExtension/<언어>.lproj/Localizable.strings
  private static let failedTitle = NSLocalizedString("shareImportFailedTitle", comment: "")
  private static let closeLabel = NSLocalizedString("close", comment: "")

  // 실패 모달 모양: lib/presentation/design 의 BsConfirmDialog 와 같은 값 (bs_colors, bs_radius, bs_spacing, bs_typography, bs_motion)
  private static let scrimColor = UIColor.black.withAlphaComponent(0.6)
  private static let sheetColor = UIColor(white: 0x23 / 255.0, alpha: 1)
  private static let textColor = UIColor(white: 0xf5 / 255.0, alpha: 1)
  private static let cardCornerRadius: CGFloat = 24
  private static let cardPadding: CGFloat = 24
  private static let screenEdge: CGFloat = 16
  private static let cardMaxWidth: CGFloat = 320
  private static let buttonHeight: CGFloat = 56
  private static let titleFontSize: CGFloat = 24
  private static let buttonFontSize: CGFloat = 17
  private static let enterScale: CGFloat = 0.96
  private static let enterSeconds: TimeInterval = 0.24
  private static let pressedScale: CGFloat = 0.96

  private let spinner = UIActivityIndicatorView(style: .large)
  private var hasStarted = false

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = Self.scrimColor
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

  // 실패 모달: 바깥 닫기 영역 > 판(제목, 닫기 버튼) > 페이드 + 살짝 확대
  private func showFailure() {
    spinner.stopAnimating()
    addOutsideCloseArea()
    let card = makeFailureCard()
    view.addSubview(card)
    let preferredWidth = card.widthAnchor.constraint(equalToConstant: Self.cardMaxWidth)
    preferredWidth.priority = .defaultHigh
    NSLayoutConstraint.activate([
      card.centerXAnchor.constraint(equalTo: view.centerXAnchor),
      card.centerYAnchor.constraint(equalTo: view.centerYAnchor),
      card.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: Self.screenEdge),
      preferredWidth,
    ])
    animateEntrance(of: card)
    UIAccessibility.post(notification: .screenChanged, argument: card)
  }

  private func addOutsideCloseArea() {
    let outsideArea = UIControl(frame: view.bounds)
    outsideArea.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    outsideArea.addAction(UIAction { [weak self] _ in self?.close() }, for: .touchUpInside)
    view.addSubview(outsideArea)
  }

  private func makeFailureCard() -> UIView {
    let titleLabel = UILabel()
    titleLabel.text = Self.failedTitle
    titleLabel.textColor = Self.textColor
    titleLabel.font = UIFontMetrics(forTextStyle: .title2)
      .scaledFont(for: .systemFont(ofSize: Self.titleFontSize, weight: .heavy))
    titleLabel.adjustsFontForContentSizeCategory = true
    titleLabel.textAlignment = .center
    titleLabel.numberOfLines = 0
    titleLabel.lineBreakStrategy = .hangulWordPriority

    let stack = UIStackView(arrangedSubviews: [titleLabel, makeCloseButton()])
    stack.axis = .vertical
    stack.spacing = Self.cardPadding
    stack.translatesAutoresizingMaskIntoConstraints = false

    let card = UIView()
    card.backgroundColor = Self.sheetColor
    card.layer.cornerRadius = Self.cardCornerRadius
    card.accessibilityViewIsModal = true
    card.translatesAutoresizingMaskIntoConstraints = false
    card.addSubview(stack)
    NSLayoutConstraint.activate([
      stack.topAnchor.constraint(equalTo: card.topAnchor, constant: Self.cardPadding),
      stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -Self.cardPadding),
      stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: Self.cardPadding),
      stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -Self.cardPadding),
    ])
    return card
  }

  // 주 버튼: 흰 알약 + 검은 글자, 눌리면 살짝 줄어듦
  private func makeCloseButton() -> UIButton {
    var configuration = UIButton.Configuration.filled()
    configuration.cornerStyle = .capsule
    configuration.baseBackgroundColor = .white
    configuration.baseForegroundColor = .black
    var title = AttributedString(Self.closeLabel)
    title.font = UIFontMetrics(forTextStyle: .headline)
      .scaledFont(for: .systemFont(ofSize: Self.buttonFontSize, weight: .bold))
    configuration.attributedTitle = title

    let button = UIButton(
      configuration: configuration, primaryAction: UIAction { [weak self] _ in self?.close() })
    button.configurationUpdateHandler = { button in
      let scale = button.isHighlighted && !UIAccessibility.isReduceMotionEnabled ? Self.pressedScale : 1
      button.transform = CGAffineTransform(scaleX: scale, y: scale)
    }
    button.heightAnchor.constraint(greaterThanOrEqualToConstant: Self.buttonHeight).isActive = true
    return button
  }

  // 동작 줄이기면 바로 표시
  private func animateEntrance(of card: UIView) {
    guard !UIAccessibility.isReduceMotionEnabled else { return }
    card.alpha = 0
    card.transform = CGAffineTransform(scaleX: Self.enterScale, y: Self.enterScale)
    let animator = UIViewPropertyAnimator(
      duration: Self.enterSeconds,
      controlPoint1: CGPoint(x: 0.2, y: 0.8),
      controlPoint2: CGPoint(x: 0.2, y: 1)
    ) {
      card.alpha = 1
      card.transform = .identity
    }
    animator.startAnimation()
  }

  private func close() {
    extensionContext?.completeRequest(returningItems: nil)
  }
}
