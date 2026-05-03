//
//  ActiveFeedingBannerView.swift
//  feed-bag
//

import UIKit

final class ActiveFeedingBannerView: UIControl {
  var onTap: (() -> Void)?

  private let pulseCircle: UIView = {
    let v = UIView()
    v.translatesAutoresizingMaskIntoConstraints = false
    v.backgroundColor = .systemGreen
    v.layer.cornerRadius = 5
    return v
  }()

  private let titleLabel: UILabel = {
    let l = UILabel()
    l.translatesAutoresizingMaskIntoConstraints = false
    l.font = .h4
    l.textColor = .white
    l.text = "Feeding"
    return l
  }()

  private let timerLabel: UILabel = {
    let l = UILabel()
    l.translatesAutoresizingMaskIntoConstraints = false
    l.font = UIFont.monospacedDigitSystemFont(ofSize: 16, weight: .semibold).rounded()
    l.textColor = .white.withAlphaComponent(0.85)
    l.text = "0:00"
    return l
  }()

  private let sideLabel: UILabel = {
    let l = UILabel()
    l.translatesAutoresizingMaskIntoConstraints = false
    l.font = .captionBoldM
    l.textColor = .white
    l.text = ""
    return l
  }()

  private let chevronImage: UIImageView = {
    let iv = UIImageView()
    iv.translatesAutoresizingMaskIntoConstraints = false
    iv.image = UIImage(systemName: "chevron.right", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold))
    iv.tintColor = .white.withAlphaComponent(0.5)
    iv.contentMode = .scaleAspectFit
    return iv
  }()

  private var displayLink: CADisplayLink?
  private(set) var feedingState: FeedingActivityAttributes.ContentState?

  override init(frame: CGRect) {
    super.init(frame: frame)
    setupUI()
  }

  required init?(coder: NSCoder) { fatalError() }

  private func setupUI() {
    translatesAutoresizingMaskIntoConstraints = false
    isOpaque = false
    backgroundColor = .tintColor.withAlphaComponent(1.0)
    layer.cornerRadius = 18
    clipsToBounds = true

    let leftStack = UIStackView(arrangedSubviews: [pulseCircle, titleLabel])
    leftStack.translatesAutoresizingMaskIntoConstraints = false
    leftStack.axis = .horizontal
    leftStack.spacing = 8
    leftStack.alignment = .center
    leftStack.isUserInteractionEnabled = false

    let dot = UILabel()
    dot.translatesAutoresizingMaskIntoConstraints = false
    dot.font = .captionBoldM
    dot.textColor = .white.withAlphaComponent(0.5)
    dot.text = "·"

    let rightStack = UIStackView(arrangedSubviews: [timerLabel, dot, sideLabel])
    rightStack.translatesAutoresizingMaskIntoConstraints = false
    rightStack.axis = .horizontal
    rightStack.spacing = 5
    rightStack.alignment = .center
    rightStack.isUserInteractionEnabled = false

    let outerStack = UIStackView(arrangedSubviews: [leftStack, UIView(), rightStack, chevronImage])
    outerStack.translatesAutoresizingMaskIntoConstraints = false
    outerStack.axis = .horizontal
    outerStack.spacing = 8
    outerStack.alignment = .center
    outerStack.isUserInteractionEnabled = false

    addSubview(outerStack)

    NSLayoutConstraint.activate([
      pulseCircle.widthAnchor.constraint(equalToConstant: 10),
      pulseCircle.heightAnchor.constraint(equalToConstant: 10),
      chevronImage.widthAnchor.constraint(equalToConstant: 14),

      outerStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
      outerStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
      outerStack.topAnchor.constraint(equalTo: topAnchor),
      outerStack.bottomAnchor.constraint(equalTo: bottomAnchor),
    ])

    addTarget(self, action: #selector(handleTouchDown), for: .touchDown)
    addTarget(self, action: #selector(handleTouchUp), for: [.touchUpInside, .touchUpOutside, .touchDragExit, .touchCancel])
    addTarget(self, action: #selector(tapped), for: .touchUpInside)

    startPulse()
  }

  // MARK: - Public

  func configure(with state: FeedingActivityAttributes.ContentState) {
    self.feedingState = state
    updateTimerDisplay()
    startTimerUpdates()
  }

  func syncAccentFill() {
    backgroundColor = UserSettings.accentColor.uiColor.withAlphaComponent(1.0)
  }

  func stopUpdates() {
    displayLink?.invalidate()
    displayLink = nil
  }

  // MARK: - Timer

  private func startTimerUpdates() {
    displayLink?.invalidate()
    displayLink = CADisplayLink(target: self, selector: #selector(tick))
    displayLink?.preferredFrameRateRange = CAFrameRateRange(minimum: 4, maximum: 15, preferred: 10)
    displayLink?.add(to: .main, forMode: .common)
  }

  @objc private func tick() {
    if let fresh = LiveActivityManager.shared.activeSessionContentStateIfActive() {
      feedingState = fresh
    } else {
      feedingState = nil
      stopUpdates()
    }
    updateTimerDisplay()
  }

  private func updateTimerDisplay() {
    guard let state = feedingState else { return }
    let elapsed = currentElapsed(from: state)
    let secs = Int(elapsed)
    let m = secs / 60
    let s = secs % 60
    timerLabel.text = String(format: "%d:%02d", m, s)

    if state.isPaused {
      titleLabel.text = "Paused"
      sideLabel.text = state.currentSide == .left ? "Left" : "Right"
      pulseCircle.layer.removeAnimation(forKey: "pulse")
      pulseCircle.backgroundColor = .systemOrange
      pulseCircle.alpha = 1
    } else {
      titleLabel.text = "Feeding"
      sideLabel.text = state.currentSide == .left ? "Left" : "Right"
      if pulseCircle.layer.animation(forKey: "pulse") == nil {
        startPulse()
      }
      pulseCircle.backgroundColor = .systemGreen
    }
  }

  private func currentElapsed(from state: FeedingActivityAttributes.ContentState) -> TimeInterval {
    let base = state.leftDuration + state.rightDuration
    guard state.isActive, !state.isPaused else { return base }
    return base + Date().timeIntervalSince(state.sideStartedAt)
  }

  // MARK: - Pulse animation

  private func startPulse() {
    let anim = CABasicAnimation(keyPath: "opacity")
    anim.fromValue = 1.0
    anim.toValue = 0.3
    anim.duration = 0.9
    anim.autoreverses = true
    anim.repeatCount = .infinity
    anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
    pulseCircle.layer.add(anim, forKey: "pulse")
  }

  // MARK: - Touch handling

  @objc private func handleTouchDown() {
    HapticsHelper.superLightHaptic()
    UIView.animate(withDuration: 0.075) {
      self.transform = CGAffineTransform(scaleX: 0.97, y: 0.97)
      self.alpha = 0.85
    }
  }

  @objc private func handleTouchUp() {
    UIView.animate(withDuration: 0.075) {
      self.transform = .identity
      self.alpha = 1.0
    }
  }

  @objc private func tapped() {
    HapticsHelper.lightHaptic()
    onTap?()
  }

  deinit {
    displayLink?.invalidate()
  }
}
