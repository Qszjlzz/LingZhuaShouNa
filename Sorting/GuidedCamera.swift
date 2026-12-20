import SwiftUI
import AVKit
import Vision

struct GuidedCamera: UIViewControllerRepresentable {
    var subject = "书桌"
    var finish: (UIImage?) -> Void
    func makeUIViewController(context: Context) -> GuidedCaptureController {
        GuidedCaptureController(subject:subject,finish:finish)
    }
    func updateUIViewController(_ vc: GuidedCaptureController, context: Context) {}
}

private final class PhotoPipe: NSObject, AVCapturePhotoCaptureDelegate, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    let session = AVCaptureSession()
    let output = AVCapturePhotoOutput()
    let queue = DispatchQueue(label:"nest.guide")
    var callback: (@MainActor (Data?) -> Void)?
    var hint: (@MainActor (String) -> Void)?
    private var last = 0.0
    private var previous = [Int]()
    private var configured = false
    private var edges = ""
    func start() {
        queue.async { [self] in
            if !configured {
                guard let device = AVCaptureDevice.default(.builtInWideAngleCamera,for:.video,position:.back),
                      let input = try? AVCaptureDeviceInput(device:device),session.canAddInput(input) else { fail();return }
                session.sessionPreset = .photo
                session.addInput(input)
                guard session.canAddOutput(output) else { fail();return }
                session.addOutput(output)
                let video = AVCaptureVideoDataOutput()
                video.alwaysDiscardsLateVideoFrames = true
                video.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
                video.setSampleBufferDelegate(self,queue:queue)
                if session.canAddOutput(video) { session.addOutput(video) }
                configured = true
            }
            session.startRunning()
        }
    }
    func stop() { queue.async { [self] in session.stopRunning() } }
    func shoot(angle:CGFloat) {
        queue.async { [self] in
            guard session.isRunning,let c = output.connection(with:.video) else { fail();return }
            if c.isVideoRotationAngleSupported(angle) { c.videoRotationAngle = angle }
            output.capturePhoto(with:AVCapturePhotoSettings(),delegate:self)
        }
    }
    func fail() { Task { @MainActor in self.callback?(nil) } }
    func photoOutput(_ output:AVCapturePhotoOutput,didFinishProcessingPhoto photo:AVCapturePhoto,error:Error?) {
        let data = photo.fileDataRepresentation()
        Task { @MainActor in self.callback?(data) }
    }
    func captureOutput(_ output: AVCaptureOutput,didOutput sampleBuffer:CMSampleBuffer,from connection:AVCaptureConnection) {
        let t = CACurrentMediaTime()
        guard t-last > 0.15,let b = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        last = t
        CVPixelBufferLockBaseAddress(b,.readOnly)
        defer { CVPixelBufferUnlockBaseAddress(b,.readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(b,0)?.assumingMemoryBound(to:UInt8.self) else { return }
        let w = CVPixelBufferGetWidthOfPlane(b,0),h = CVPixelBufferGetHeightOfPlane(b,0)
        let stride = CVPixelBufferGetBytesPerRowOfPlane(b,0)
        var current = [Int](),detail = 0
        for y in 1..<24 {
            for x in 1..<32 {
                let i = y*h/24*stride+x*w/32
                current.append(Int(base[i]))
                detail += abs(Int(base[i])-Int(base[i+3]))
            }
        }
        let n = current.count
        let motion = zip(current,previous).reduce(0) { $0 + abs($1.0-$1.1) } / n
        previous = current
        let message: String
        if current.reduce(0,+)/n < 52 { message = "有点暗，打开灯试试" }
        else if motion > 20 { message = "稳住手机再拍" }
        else if detail < n*2 { message = "对准物品，等画面清晰" }
        else {
            if Int(t*6)%4 == 0 {
                let r = VNDetectRectanglesRequest()
                r.maximumObservations = 1
                r.minimumSize = 0.35
                try? VNImageRequestHandler(cvPixelBuffer:b).perform([r])
                edges = ""
                if let box = r.results?.first?.boundingBox {
                    if box.minX < 0.02 || box.minY < 0.02 || box.maxX > 0.98 || box.maxY > 0.98 { edges = "后退一点，拍全四周" }
                    else if box.width > 4*box.height || box.height > 4*box.width { edges = "调整角度，让四边清晰可见" }
                }
            }
            message = edges.isEmpty ? "画面稳定，可以拍了" : edges
        }
        Task { @MainActor in self.hint?(message) }
    }
}

final class GuidedCaptureController: UIViewController {
    private let pipe = PhotoPipe()
    private let shutter = UIButton(type:.system)
    private let subject:String
    private let finish:(UIImage?) -> Void
    private lazy var preview = AVCaptureVideoPreviewLayer(session:pipe.session)
    private var rotation:AVCaptureDevice.RotationCoordinator?
    init(subject:String,finish:@escaping (UIImage?) -> Void) {
        self.subject=subject;self.finish=finish
        super.init(nibName:nil,bundle:nil)
    }
    required init?(coder:NSCoder) { nil }
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        preview.videoGravity = .resizeAspect
        view.layer.addSublayer(preview)
        if let device = AVCaptureDevice.default(.builtInWideAngleCamera,for:.video,position:.back) {
            rotation = .init(device:device,previewLayer:preview)
        }
        let close = UIButton(type:.close)
        close.addAction(UIAction { [weak self] _ in self?.finish(nil) },for:.touchUpInside)
        let hint = UILabel(), intro = UILabel()
        for l in [hint,intro] {
            l.textColor = .white; l.backgroundColor = UIColor.black.withAlphaComponent(0.65)
            l.font = .preferredFont(forTextStyle:.headline);l.numberOfLines = 0
            l.textAlignment = .center;l.layer.cornerRadius = 14;l.clipsToBounds = true
        }
        intro.text = subject == "完成照" ? "回到原来的角度，拍全整理后的桌面" : subject == "抽屉" ? "拉开抽屉，从上方拍全内部" : subject == "单件" ? "让物品居中，和背景留出距离" : "稍微向下拍，留出桌面四边\n拍柜子时正对柜门"
        hint.text = "正在对焦…"
        let guide = UIView()
        guide.layer.borderWidth = 1.5;guide.layer.borderColor = UIColor.white.withAlphaComponent(0.72).cgColor;guide.layer.cornerRadius = 18
        shutter.setImage(UIImage(systemName:"circle.inset.filled",withConfiguration:UIImage.SymbolConfiguration(pointSize:68)),for:.normal)
        shutter.tintColor = .white;shutter.accessibilityLabel = "拍照"
        shutter.addAction(UIAction { [weak self] _ in self?.shoot() },for:.touchUpInside)
        view.addInteraction(AVCaptureEventInteraction { [weak self] event in if event.phase == .ended { self?.shoot() } })
        for v in [guide,close,shutter,hint,intro] { v.translatesAutoresizingMaskIntoConstraints=false; view.addSubview(v) }
        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            close.leadingAnchor.constraint(equalTo:safe.leadingAnchor,constant:12),close.topAnchor.constraint(equalTo:safe.topAnchor,constant:6),
            shutter.centerXAnchor.constraint(equalTo:view.centerXAnchor),shutter.bottomAnchor.constraint(equalTo:safe.bottomAnchor,constant:-10),
            intro.centerXAnchor.constraint(equalTo:view.centerXAnchor),intro.topAnchor.constraint(equalTo:safe.topAnchor,constant:6),
            intro.widthAnchor.constraint(equalTo:view.widthAnchor,multiplier:0.68),intro.heightAnchor.constraint(greaterThanOrEqualToConstant:56),
            hint.centerXAnchor.constraint(equalTo:view.centerXAnchor),hint.bottomAnchor.constraint(equalTo:shutter.topAnchor,constant:-12),
            hint.widthAnchor.constraint(equalTo:view.widthAnchor,multiplier:0.78),hint.heightAnchor.constraint(greaterThanOrEqualToConstant:44),
            guide.leadingAnchor.constraint(equalTo:safe.leadingAnchor,constant:20),guide.trailingAnchor.constraint(equalTo:safe.trailingAnchor,constant:-20),
            guide.topAnchor.constraint(equalTo:intro.bottomAnchor,constant:14),guide.bottomAnchor.constraint(equalTo:hint.topAnchor,constant:-14)
        ])
        pipe.hint = { [weak hint] msg in if hint?.text != msg { hint?.text = msg } }
        pipe.callback = { [weak self] data in
            guard let self else { return }
            if let data,let image = UIImage(data:data) { self.finish(image) }
            else { self.shutter.isEnabled = true; intro.text = "拍摄失败，请重试或从相册选" }
        }
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews(); preview.frame = view.bounds
        let a = rotation?.videoRotationAngleForHorizonLevelPreview ?? 90
        if let c = preview.connection,c.isVideoRotationAngleSupported(a) { c.videoRotationAngle = a }
    }
    override func viewDidAppear(_ animated:Bool) { super.viewDidAppear(animated);pipe.start() }
    override func viewDidDisappear(_ animated:Bool) { super.viewDidDisappear(animated);pipe.stop() }
    private func shoot() {
        guard shutter.isEnabled else { return }
        shutter.isEnabled = false
        pipe.shoot(angle:rotation?.videoRotationAngleForHorizonLevelCapture ?? 90)
    }
}
