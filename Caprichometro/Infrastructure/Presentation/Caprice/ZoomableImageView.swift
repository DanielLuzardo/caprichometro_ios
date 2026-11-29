import SwiftUI
import UIKit

struct ZoomableImageView: UIViewRepresentable {
    let image: UIImage
    @Binding var zoomScale: CGFloat
    let onClose: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(zoomScale: $zoomScale) }

    func makeUIView(context: Context) -> ImageZoomScrollView {
        let view = ImageZoomScrollView(frame: .zero)
        view.delegate = context.coordinator
        view.onClose = onClose
        view.setImage(image)
        return view
    }

    func updateUIView(_ view: ImageZoomScrollView, context: Context) {
        context.coordinator.zoomScale = $zoomScale
        view.onClose = onClose
        view.setImage(image)
        // Una actualización de SwiftUI no debe restablecer el gesto en curso.
    }

    static func dismantleUIView(_ view: ImageZoomScrollView, coordinator: Coordinator) {
        coordinator.isActive = false
        view.delegate = nil
        view.onClose = nil
    }

    final class Coordinator: NSObject, UIScrollViewDelegate {
        var zoomScale: Binding<CGFloat>
        var isActive = true

        init(zoomScale: Binding<CGFloat>) { self.zoomScale = zoomScale }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? {
            (scrollView as? ImageZoomScrollView)?.imageView
        }

        func scrollViewDidZoom(_ scrollView: UIScrollView) {
            (scrollView as? ImageZoomScrollView)?.centerImage()
            let scale = scrollView.zoomScale
            guard abs(zoomScale.wrappedValue - scale) > 0.001 else { return }
            // El delegado también puede ejecutarse durante el layout de UIKit.
            DispatchQueue.main.async { [weak self] in
                guard let self, self.isActive else { return }
                self.zoomScale.wrappedValue = scale
            }
        }
    }
}

final class ImageZoomScrollView: UIScrollView {
    let imageView = UIImageView()
    var onClose: (() -> Void)?
    private var fittedViewport = CGSize.zero
    private var isFittingImage = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        minimumZoomScale = 1
        maximumZoomScale = 4.5
        bouncesZoom = false
        bounces = false
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        backgroundColor = .clear
        clipsToBounds = true
        imageView.contentMode = .scaleAspectFit
        imageView.isAccessibilityElement = true
        imageView.accessibilityLabel = "Foto ampliada del capricho"
        addSubview(imageView)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(toggleZoom(_:)))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)
        let singleTap = UITapGestureRecognizer(target: self, action: #selector(closeAtMinimumZoom))
        singleTap.require(toFail: doubleTap)
        addGestureRecognizer(singleTap)
    }

    required init?(coder: NSCoder) { return nil }

    func setImage(_ image: UIImage) {
        guard imageView.image !== image else { return }
        imageView.image = image
        fittedViewport = .zero
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard !isFittingImage, bounds.width > 0, bounds.height > 0 else { return }
        if fittedViewport != bounds.size, let image = imageView.image,
           image.size.width > 0, image.size.height > 0 {
            isFittingImage = true
            fittedViewport = bounds.size
            setZoomScale(minimumZoomScale, animated: false)
            let fit = min(bounds.width / image.size.width, bounds.height / image.size.height)
            let size = CGSize(width: image.size.width * fit, height: image.size.height * fit)
            imageView.frame = CGRect(origin: .zero, size: size)
            contentSize = size
            centerImage()
            contentOffset = CGPoint(x: -contentInset.left, y: -contentInset.top)
            isFittingImage = false
        } else {
            centerImage()
        }
    }

    func centerImage() {
        let horizontal = max(0, (bounds.width - imageView.frame.width) / 2)
        let vertical = max(0, (bounds.height - imageView.frame.height) / 2)
        let insets = UIEdgeInsets(top: vertical, left: horizontal, bottom: vertical, right: horizontal)
        if contentInset != insets { contentInset = insets }
    }

    @objc private func toggleZoom(_ gesture: UITapGestureRecognizer) {
        if zoomScale > minimumZoomScale + 0.01 {
            setZoomScale(minimumZoomScale, animated: true)
        } else {
            let scale = min(2.5, maximumZoomScale)
            let point = gesture.location(in: imageView)
            let size = CGSize(width: bounds.width / scale, height: bounds.height / scale)
            zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2,
                            width: size.width, height: size.height), animated: true)
        }
    }

    @objc private func closeAtMinimumZoom() {
        if zoomScale <= minimumZoomScale + 0.01 { onClose?() }
    }
}
