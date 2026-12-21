import SwiftUI
import UIKit

/// A photo that fits the screen and zooms like in Photos: pinch, double tap to zoom in at the
/// tapped point and back out, and a single tap for `onTap`.
struct ZoomableImageView: UIViewRepresentable {
  let image: UIImage
  /// Whether this is the photo on screen. A photo zooms back out when it isn't anymore.
  var isCurrent = true
  var onTap: () -> Void = {}
  var onZoomChange: (Bool) -> Void = { _ in }

  func makeUIView(context: Context) -> ImageScrollView {
    let view = ImageScrollView()
    view.display(image)
    return view
  }

  func updateUIView(_ view: ImageScrollView, context: Context) {
    view.onTap = onTap
    view.onZoomChange = onZoomChange
    if view.imageView.image !== image { view.display(image) }
    if !isCurrent, view.isZoomed { view.setZoomScale(view.minimumZoomScale, animated: false) }
  }
}

final class ImageScrollView: UIScrollView, UIScrollViewDelegate {
  let imageView = UIImageView()
  var onTap: () -> Void = {}
  var onZoomChange: (Bool) -> Void = { _ in }
  private var lastBoundsSize = CGSize.zero
  private var reportedZoom = false

  var isZoomed: Bool { zoomScale > minimumZoomScale + 0.001 }

  override init(frame: CGRect) {
    super.init(frame: frame)
    delegate = self
    showsVerticalScrollIndicator = false
    showsHorizontalScrollIndicator = false
    contentInsetAdjustmentBehavior = .never
    decelerationRate = .fast
    imageView.contentMode = .scaleAspectFit
    addSubview(imageView)

    let doubleTap = UITapGestureRecognizer(target: self, action: #selector(doubleTapped))
    doubleTap.numberOfTapsRequired = 2
    addGestureRecognizer(doubleTap)
    let singleTap = UITapGestureRecognizer(target: self, action: #selector(singleTapped))
    singleTap.require(toFail: doubleTap)
    addGestureRecognizer(singleTap)
  }

  required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

  func display(_ image: UIImage) {
    imageView.image = image
    lastBoundsSize = .zero
    setNeedsLayout()
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    // Fit the photo again when the screen size changes, for example on rotation.
    if bounds.size != lastBoundsSize, bounds.width > 0, bounds.height > 0 {
      lastBoundsSize = bounds.size
      fitImage()
    }
    centerImage()
  }

  private func fitImage() {
    guard let size = imageView.image?.size, size.width > 0, size.height > 0 else { return }
    zoomScale = 1
    imageView.frame = CGRect(origin: .zero, size: size)
    contentSize = size
    let fit = min(bounds.width / size.width, bounds.height / size.height)
    minimumZoomScale = fit
    // Up to 3× the photo's own pixels, and always at least 4× the fitted size.
    maximumZoomScale = max(fit * 4, 3 / max(traitCollection.displayScale, 1))
    zoomScale = fit
    reportZoom()
  }

  /// Keeps a photo smaller than the screen in its middle.
  private func centerImage() {
    let horizontal = max((bounds.width - imageView.frame.width) / 2, 0)
    let vertical = max((bounds.height - imageView.frame.height) / 2, 0)
    contentInset = UIEdgeInsets(
      top: vertical, left: horizontal, bottom: vertical, right: horizontal)
  }

  private func reportZoom() {
    guard isZoomed != reportedZoom else { return }
    reportedZoom = isZoomed
    onZoomChange(reportedZoom)
  }

  func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

  func scrollViewDidZoom(_ scrollView: UIScrollView) {
    centerImage()
    reportZoom()
  }

  @objc private func singleTapped() { onTap() }

  @objc private func doubleTapped(_ gesture: UITapGestureRecognizer) {
    if isZoomed {
      setZoomScale(minimumZoomScale, animated: true)
      return
    }
    let scale = min(minimumZoomScale * 2.5, maximumZoomScale)
    let point = gesture.location(in: imageView)
    let size = CGSize(width: bounds.width / scale, height: bounds.height / scale)
    zoom(
      to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width,
        height: size.height),
      animated: true)
  }
}
