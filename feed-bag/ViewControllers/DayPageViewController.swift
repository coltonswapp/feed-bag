//
//  DayPageViewController.swift
//  feed-bag
//

import UIKit

/// One calendar day’s log list — used as a page inside `UIPageViewController`.
final class DayPageViewController: UIViewController {

  let day: Date
  private(set) var collectionView: UICollectionView!
  let heroBackdrop = ScrollingHeroBackdropView()

  init(day: Date, layout: UICollectionViewLayout) {
    self.day = Calendar.current.startOfDay(for: day)
    super.init(nibName: nil, bundle: nil)
    collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .clear

    collectionView.translatesAutoresizingMaskIntoConstraints = false
    collectionView.backgroundColor = .clear
    collectionView.alwaysBounceVertical = true
    collectionView.keyboardDismissMode = .onDrag
    collectionView.contentInsetAdjustmentBehavior = .never
    collectionView.clipsToBounds = false

    collectionView.insertSubview(heroBackdrop, at: 0)
    view.addSubview(collectionView)

    NSLayoutConstraint.activate([
      collectionView.topAnchor.constraint(equalTo: view.topAnchor),
      collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
    ])
  }

  func applyListContentInsets(top: CGFloat, bottom: CGFloat) {
    collectionView.contentInset.top = top
    collectionView.verticalScrollIndicatorInsets.top = top
    collectionView.contentInset.bottom = bottom
    collectionView.verticalScrollIndicatorInsets.bottom = bottom
    updateHeroBackdropLayout()
  }

  func updateHeroBackdropLayout() {
    let cv = collectionView!
    let top = cv.contentInset.top
    let bottom = cv.contentInset.bottom
    let w = cv.bounds.width
    guard w > 0 else { return }
    let pad = Self.heroBackdropOverscrollBleed
    let bodyHeight = cv.contentSize.height
    let totalHeight = bodyHeight + top + bottom
    let minHeight = cv.bounds.height + top + bottom
    let baseHeight = max(totalHeight, minHeight)
    heroBackdrop.frame = CGRect(x: 0, y: -top - pad, width: w, height: baseHeight + pad)
    cv.sendSubviewToBack(heroBackdrop)
  }

  private static let heroBackdropOverscrollBleed: CGFloat = 120

  func configureScrollEdgeEffects() {
    collectionView.topEdgeEffect.isHidden = false
    collectionView.topEdgeEffect.style = .soft
    collectionView.bottomEdgeEffect.isHidden = true
    collectionView.leftEdgeEffect.isHidden = true
    collectionView.rightEdgeEffect.isHidden = true
  }
}
