import ARKit
import CoreLocation
import Flutter
import UIKit

enum QiblaARSignal { case location, heading, fair, good }

final class QiblaCompass: NSObject, FlutterStreamHandler, CLLocationManagerDelegate {
    private lazy var manager: CLLocationManager = {
        let manager = CLLocationManager()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.headingFilter = kCLHeadingFilterNone
        return manager
    }()
    private var output: FlutterEventSink?
    private var fix: CLLocation?
    private var heading: CLHeading?
    private var headingSample: CLHeading?
    private var suspended = false
    private var state = "permission"

    override init() {
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(pause),
            name: UIApplication.willResignActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(resume),
            name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
        output = events
        suspended = UIApplication.shared.applicationState != .active
        refresh()
        return nil
    }

    func onCancel(withArguments arguments: Any?) -> FlutterError? {
        output = nil
        pause()
        return nil
    }

    @objc private func pause() {
        suspended = true
        manager.stopUpdatingHeading()
        manager.stopUpdatingLocation()
        fix = nil
        heading = nil
        headingSample = nil
        publish()
    }

    @objc private func resume() {
        suspended = false
        refresh()
    }

    func requestLocation() {
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        } else if manager.authorizationStatus == .denied,
                  let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        } else {
            refresh()
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        refresh()
    }

    private func refresh() {
        guard output != nil, !suspended else { return }
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            state = "searching"
            manager.startUpdatingLocation()
            if CLLocationManager.headingAvailable() {
                updateOrientation()
                manager.startUpdatingHeading()
            }
        case .denied, .restricted:
            state = "denied"
            manager.stopUpdatingHeading()
            manager.stopUpdatingLocation()
            fix = nil
            heading = nil
            headingSample = nil
        default:
            state = "permission"
        }
        publish()
    }

    private func updateOrientation() {
        let orientation = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }?.interfaceOrientation
        let deviceOrientation: CLDeviceOrientation
        switch orientation {
        case .landscapeLeft: deviceOrientation = .landscapeRight
        case .landscapeRight: deviceOrientation = .landscapeLeft
        case .portraitUpsideDown: deviceOrientation = .portraitUpsideDown
        default: deviceOrientation = .portrait
        }
        if manager.headingOrientation != deviceOrientation {
            manager.headingOrientation = deviceOrientation
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard !suspended, let latest = locations.last, latest.horizontalAccuracy >= 0,
              abs(latest.timestamp.timeIntervalSinceNow) <= 120,
              fix.map({ $0.timestamp <= latest.timestamp }) ?? true else { return }
        fix = latest
        state = "available"
        publish()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading estimate: CLHeading) {
        guard !suspended else { return }
        let previousOrientation = manager.headingOrientation
        updateOrientation()
        headingSample = estimate
        heading = previousOrientation == manager.headingOrientation &&
            estimate.headingAccuracy >= 0 && estimate.trueHeading >= 0 ? estimate : nil
        publish()
    }

    func locationManagerShouldDisplayHeadingCalibration(_ manager: CLLocationManager) -> Bool {
        return false // Qibla shows its own calibration guidance.
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        if fix == nil { state = "searching" }
        publish()
    }

    func supportsAR() -> Bool {
        return ARWorldTrackingConfiguration.isSupported && CLLocationManager.headingAvailable()
    }

    func hasRecentARLocation(near origin: CLLocation) -> Bool {
        guard !suspended, let fix,
              abs(fix.timestamp.timeIntervalSinceNow) < 120,
              fix.horizontalAccuracy >= 0 else { return false }
        return fix.distance(from: origin) <= max(30, fix.horizontalAccuracy)
    }

    func arSignal(near origin: CLLocation) -> QiblaARSignal {
        guard hasRecentARLocation(near: origin), let fix,
              fix.horizontalAccuracy <= 1000 else { return .location }
        guard let heading, abs(heading.timestamp.timeIntervalSinceNow) < 2,
              heading.trueHeading >= 0, heading.headingAccuracy >= 0,
              heading.headingAccuracy <= 15 else { return .heading }
        return heading.headingAccuracy <= 5 && fix.horizontalAccuracy <= 100 ? .good : .fair
    }

    private func publish() {
        var reading: [String: Any] = [
            "locationState": state,
            "headingAvailable": CLLocationManager.headingAvailable(),
        ]
        if let fix {
            reading["latitude"] = fix.coordinate.latitude
            reading["longitude"] = fix.coordinate.longitude
            reading["locationAccuracy"] = fix.horizontalAccuracy
            reading["locationTime"] = fix.timestamp.timeIntervalSince1970 * 1000
        }
        if let headingSample {
            reading["headingAccuracy"] = headingSample.headingAccuracy
            reading["headingTime"] = headingSample.timestamp.timeIntervalSince1970 * 1000
        }
        reading["heading"] = heading?.trueHeading
        output?(reading)
    }
}

/// The SceneKit object represents a direction only. The AR world origin and
/// the marker's rendering distance have no geographic significance.
final class QiblaARController: UIViewController, ARSessionDelegate {
    private let scene = ARSCNView()
    private let label = UILabel()
    private let arrow = UIImageView()
    private let arrowBadge = UIView()
    private let marker = SCNNode()
    private let bearing: Double
    private let signal: () -> QiblaARSignal
    private let language: String
    private let haptics: Bool
    private var lastUpdate: TimeInterval = 0
    private var settled: TimeInterval?
    private var running = false
    private var latestFrameArrival: TimeInterval = 0
    private var watchdog: Timer?

    init(bearing: Double, language: String, haptics: Bool, signal: @escaping () -> QiblaARSignal) {
        self.bearing = bearing
        self.signal = signal
        self.language = language
        self.haptics = haptics
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
    }

    required init?(coder: NSCoder) { fatalError("Use init(bearing:language:haptics:signal:)") }

    private func text(_ en: String, _ ar: String, _ ur: String) -> String {
        switch language {
        case "ar": return ar
        case "ur": return ur
        default: return en
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        let backSwipe = UIScreenEdgePanGestureRecognizer(target: self, action: #selector(handleBackSwipe(_:)))
        backSwipe.edges = .left
        view.addGestureRecognizer(backSwipe)
        view.backgroundColor = .black
        scene.translatesAutoresizingMaskIntoConstraints = false
        scene.session.delegate = self
        scene.session.delegateQueue = .main
        scene.scene = SCNScene()
        scene.scene.rootNode.addChildNode(marker)
        marker.isHidden = true
        makeMarker()
        view.addSubview(scene)

        label.translatesAutoresizingMaskIntoConstraints = false
        label.textColor = .white
        label.textAlignment = .center
        label.numberOfLines = 0
        label.font = .preferredFont(forTextStyle: .headline)
        label.adjustsFontForContentSizeCategory = true
        label.backgroundColor = UIColor.black.withAlphaComponent(0.76)
        label.layer.cornerRadius = 14
        label.layer.masksToBounds = true
        label.text = text("Finding your direction", "جارٍ تحديد الاتجاه", "آپ کی سمت معلوم کی جا رہی ہے")
        view.addSubview(label)

        let close = UIButton(type: .system)
        close.translatesAutoresizingMaskIntoConstraints = false
        close.setTitle(text("Compass", "البوصلة", "قبلہ نما"), for: .normal)
        close.setTitleColor(.white, for: .normal)
        close.backgroundColor = UIColor.black.withAlphaComponent(0.76)
        close.layer.cornerRadius = 14
        close.titleLabel?.font = .preferredFont(forTextStyle: .headline)
        close.titleLabel?.adjustsFontForContentSizeCategory = true
        close.addTarget(self, action: #selector(closeAR), for: .touchUpInside)
        view.addSubview(close)
        let bearingLabel = UILabel()
        bearingLabel.translatesAutoresizingMaskIntoConstraints = false
        bearingLabel.textColor = .white
        bearingLabel.font = .preferredFont(forTextStyle: .subheadline)
        bearingLabel.adjustsFontForContentSizeCategory = true
        bearingLabel.numberOfLines = 0
        bearingLabel.textAlignment = .center
        bearingLabel.backgroundColor = UIColor.black.withAlphaComponent(0.76)
        bearingLabel.layer.cornerRadius = 14
        bearingLabel.layer.masksToBounds = true
        let degrees = Int(bearing.rounded()) % 360
        bearingLabel.text = text("Qibla · \(degrees)° true north",
                                 "القبلة · \(degrees)° من الشمال الحقيقي",
                                 "قبلہ · حقیقی شمال سے \(degrees)°")
        view.addSubview(bearingLabel)

        arrowBadge.translatesAutoresizingMaskIntoConstraints = false
        arrowBadge.backgroundColor = UIColor.black.withAlphaComponent(0.82)
        arrowBadge.layer.cornerRadius = 31
        arrowBadge.isHidden = true
        arrowBadge.isAccessibilityElement = false
        view.addSubview(arrowBadge)
        arrow.translatesAutoresizingMaskIntoConstraints = false
        arrow.image = UIImage(systemName: "arrow.up", withConfiguration:
            UIImage.SymbolConfiguration(pointSize: 29, weight: .semibold))
        arrow.contentMode = .center
        arrow.tintColor = UIColor(red: 1, green: 0.82, blue: 0.46, alpha: 1)
        arrowBadge.addSubview(arrow)

        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            scene.topAnchor.constraint(equalTo: view.topAnchor),
            scene.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scene.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scene.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            close.topAnchor.constraint(equalTo: safe.topAnchor, constant: 12),
            close.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 16),
            close.widthAnchor.constraint(greaterThanOrEqualToConstant: 112),
            close.heightAnchor.constraint(greaterThanOrEqualToConstant: 48),
            label.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -24),
            label.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 20),
            label.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -20),
            label.heightAnchor.constraint(greaterThanOrEqualToConstant: 64),
            bearingLabel.topAnchor.constraint(equalTo: close.bottomAnchor, constant: 9),
            bearingLabel.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 20),
            bearingLabel.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -20),
            bearingLabel.heightAnchor.constraint(greaterThanOrEqualToConstant: 40),
            arrowBadge.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            arrowBadge.bottomAnchor.constraint(equalTo: label.topAnchor, constant: -10),
            arrowBadge.widthAnchor.constraint(equalToConstant: 62),
            arrowBadge.heightAnchor.constraint(equalToConstant: 62),
            arrow.centerXAnchor.constraint(equalTo: arrowBadge.centerXAnchor),
            arrow.centerYAnchor.constraint(equalTo: arrowBadge.centerYAnchor),
        ])
        NotificationCenter.default.addObserver(self, selector: #selector(stopSession),
            name: UIApplication.willResignActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(startSession),
            name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        startSession()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        stopSession()
    }

    @objc private func closeAR() { dismiss(animated: true) }

    @objc private func handleBackSwipe(_ gesture: UIScreenEdgePanGestureRecognizer) {
        guard gesture.state == .ended,
              gesture.translation(in: view).x > 68 || gesture.velocity(in: view).x > 450 else { return }
        closeAR()
    }

    @objc private func startSession() {
        guard !running, viewIfLoaded?.window != nil, !isBeingDismissed,
              UIApplication.shared.applicationState == .active else { return }
        let configuration = ARWorldTrackingConfiguration()
        configuration.worldAlignment = .gravityAndHeading
        running = true
        lastUpdate = 0
        latestFrameArrival = ProcessInfo.processInfo.systemUptime
        watchdog = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self, self.running else { return }
            if ProcessInfo.processInfo.systemUptime - self.latestFrameArrival > 0.5 {
                self.loseTracking()
            }
        }
        scene.session.run(configuration, options: [.resetTracking, .removeExistingAnchors])
    }

    @objc private func stopSession() {
        running = false
        watchdog?.invalidate()
        watchdog = nil
        scene.session.pause()
        loseTracking()
    }

    private func hideMarker() {
        marker.isHidden = true
        settled = nil
    }

    private func loseTracking() {
        arrowBadge.isHidden = true
        hideMarker()
        setStatus(text("Finding camera tracking • move slowly in good light",
                       "جارٍ تهيئة تتبّع الكاميرا • تحرّك ببطء في إضاءة جيدة",
                       "کیمرے کی ٹریکنگ جاری ہے • اچھی روشنی میں آہستہ حرکت کریں"))
    }

    private func setStatus(_ status: String, announce: Bool = false) {
        guard status != label.text else { return }
        label.text = status
        if announce {
            if haptics { UISelectionFeedbackGenerator().selectionChanged() }
            UIAccessibility.post(notification: .announcement, argument: status)
        }
    }

    private func makeMarker() {
        let body = SCNBox(width: 0.94, height: 1.05, length: 0.80, chamferRadius: 0.006)
        body.firstMaterial?.diffuse.contents = UIColor(white: 0.10, alpha: 1)
        body.firstMaterial?.lightingModel = .constant
        marker.addChildNode(SCNNode(geometry: body))
        let band = SCNBox(width: 0.945, height: 0.07, length: 0.805, chamferRadius: 0)
        band.firstMaterial?.diffuse.contents = UIColor(red: 0.78, green: 0.59, blue: 0.28, alpha: 1)
        band.firstMaterial?.lightingModel = .constant
        let bandNode = SCNNode(geometry: band)
        bandNode.position.y = 0.25
        marker.addChildNode(bandNode)
    }

    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        guard running else { return }
        latestFrameArrival = ProcessInfo.processInfo.systemUptime
        guard case .normal = frame.camera.trackingState else {
            loseTracking()
            return
        }
        guard frame.timestamp - lastUpdate >= 0.09 else { return }
        lastUpdate = frame.timestamp
        let transform = frame.camera.transform
        let forward = -transform.columns.2
        guard hypot(forward.x, forward.z) >= 0.35 else {
            arrowBadge.isHidden = true
            hideMarker()
            setStatus(text("Point the camera toward the horizon",
                           "وجّه الكاميرا نحو الأفق",
                           "کیمرہ افق کی طرف کریں"))
            return
        }
        let quality = signal()
        switch quality {
        case .location:
            arrowBadge.isHidden = true
            hideMarker()
            setStatus(text("Updating location • try an open area or enable Precise Location",
                           "جارٍ تحديث الموقع • جرّب مكانًا مفتوحًا أو فعّل الموقع الدقيق",
                           "مقام تازہ ہو رہا ہے • کھلی جگہ آزمائیں یا درست مقام فعال کریں"))
            return
        case .heading:
            arrowBadge.isHidden = true
            hideMarker()
            setStatus(text("Calibrating compass • move away from metal and magnets, then turn slowly",
                           "جارٍ ضبط البوصلة • ابتعد عن المعادن والمغناطيس ثم استدر ببطء",
                           "کمپاس کیلیبریٹ ہو رہا ہے • دھات اور مقناطیس سے دور ہو کر آہستہ گھومیں"))
            return
        case .fair, .good: break
        }
        let azimuth = atan2(Double(forward.x), Double(-forward.z)) * 180 / .pi
        let delta = (bearing - azimuth + 540).truncatingRemainder(dividingBy: 360) - 180
        arrowBadge.isHidden = false
        arrowBadge.alpha = quality == .fair ? 0.8 : 1
        arrow.transform = CGAffineTransform(rotationAngle: CGFloat(delta * .pi / 180))
        if quality == .fair {
            hideMarker()
            let angle = Int(abs(delta).rounded())
            if angle <= 3 {
                setStatus(text("Approximate direction • improve compass accuracy",
                               "اتجاه تقريبي • حسّن دقة البوصلة",
                               "اندازاً سمت • کمپاس کی درستگی بہتر کریں"))
            } else if delta > 0 {
                setStatus(text("Approximate • turn right \(angle)°",
                               "تقريبي • استدر يمينًا \(angle)°",
                               "اندازاً • \(angle)° دائیں مڑیں"))
            } else {
                setStatus(text("Approximate • turn left \(angle)°",
                               "تقريبي • استدر يسارًا \(angle)°",
                               "اندازاً • \(angle)° بائیں مڑیں"))
            }
            return
        }
        let target = bearing * .pi / 180
        let origin = transform.columns.3
        // Keep this marker on a directional ray from the current camera, so
        // translation never changes the indicated azimuth.
        marker.simdPosition = SIMD3(origin.x + Float(sin(target) * 5),
                                    origin.y - 0.25,
                                    origin.z - Float(cos(target) * 5))
        if marker.isHidden {
            marker.opacity = UIAccessibility.isReduceMotionEnabled ? 1 : 0
            marker.isHidden = false
            SCNTransaction.begin()
            SCNTransaction.animationDuration = UIAccessibility.isReduceMotionEnabled ? 0 : 0.25
            marker.opacity = 1
            SCNTransaction.commit()
        }

        if abs(delta) <= 3 {
            if settled == nil { settled = frame.timestamp }
            if let settled, frame.timestamp - settled >= 1 {
                setStatus(text("Facing Qibla", "أنت باتجاه القبلة", "آپ کا رخ قبلے کی طرف ہے"), announce: true)
                return
            }
            setStatus(text("Hold still • good signal", "اثبت الهاتف • إشارة جيدة", "فون ساکن رکھیں • اچھا سگنل"))
        } else {
            settled = nil
            let angle = Int(abs(delta).rounded())
            if delta > 0 {
                setStatus(text("Turn right \(angle)°", "استدر يمينًا \(angle)°", "\(angle)° دائیں مڑیں"))
            } else {
                setStatus(text("Turn left \(angle)°", "استدر يسارًا \(angle)°", "\(angle)° بائیں مڑیں"))
            }
        }
    }

    func sessionWasInterrupted(_ session: ARSession) { loseTracking() }

    func sessionInterruptionEnded(_ session: ARSession) {
        stopSession()
        startSession()
    }

    func session(_ session: ARSession, didFailWithError error: Error) { stopSession() }
}
