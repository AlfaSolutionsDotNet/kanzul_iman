import AVFoundation
import CoreHaptics
import CoreLocation
import Flutter
import Photos
import UIKit

final class NativePlatform {
    private let channel: FlutterMethodChannel
    private let compassChannel: FlutterEventChannel
    private let storageQueue = DispatchQueue(label: "com.urdu.quran.kanzul.iman.storage")
    private let store = QuranStore()
    private let compass = QiblaCompass()
    private var player: AVPlayer?
    private var recitationToken: Int?
    private var recitationPaused = false
    private var hasRecitationAudioSession = false
    private var playbackStatus: NSKeyValueObservation?
    private var playbackEnd: NSObjectProtocol?
    private var playbackFailure: NSObjectProtocol?
    private var goalHapticEngine: CHHapticEngine?
    private var tick: AVAudioPlayer?

    init(messenger: FlutterBinaryMessenger) {
        channel = FlutterMethodChannel(name: "kanzul_iman/platform", binaryMessenger: messenger)
        compassChannel = FlutterEventChannel(name: "kanzul_iman/compass", binaryMessenger: messenger)
        compassChannel.setStreamHandler(compass)
        channel.setMethodCallHandler { [weak self] call, result in
            self?.handle(call, result: result)
        }
    }

    deinit { stop() }

    private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        let arguments = call.arguments as? [String: Any] ?? [:]
        switch call.method {
        case "bootstrap", "verses", "searchCorpus", "verseLocation", "addBookmark", "deleteBookmark",
             "saveSetting", "saveLastRead", "setTasbih", "setTasbihStone", "saveQuickAccess", "saveAppLanguage", "saveAyahNote":
            storageQueue.async { [store] in
                do {
                    let response = try store.handle(call.method, arguments: arguments)
                    DispatchQueue.main.async { result(response) }
                } catch {
                    NSLog("Quran storage failed: %@", String(describing: error))
                    DispatchQueue.main.async {
                        result(FlutterError(code: "reader_storage", message: "Could not access saved app data.", details: nil))
                    }
                }
            }
        case "loadPrayerSettings":
            result(UserDefaults.standard.string(forKey: "prayer.settings"))
        case "savePrayerSettings":
            UserDefaults.standard.set(arguments["settings"] as? String, forKey: "prayer.settings")
            result(nil)
        case "appIcon":
            let icons = ["AppIcon-Parchment": "parchment", "AppIcon-Lavender": "lavender",
                         "AppIcon-Midnight": "midnight"]
            result(UIApplication.shared.alternateIconName.flatMap { icons[$0] } ?? "classic")
        case "setAppIcon":
            let icons = ["parchment": "AppIcon-Parchment", "lavender": "AppIcon-Lavender",
                         "midnight": "AppIcon-Midnight"]
            let application = UIApplication.shared
            guard application.supportsAlternateIcons, let key = arguments["icon"] as? String,
                  key == "classic" || icons[key] != nil else {
                result(actionError("Could not change the app icon."))
                return
            }
            let target = icons[key]
            if application.alternateIconName == target {
                result(nil)
                return
            }
            application.setAlternateIconName(target) { error in
                DispatchQueue.main.async {
                    if error != nil {
                        result(self.actionError("Could not change the app icon."))
                    } else {
                        result(nil)
                    }
                }
            }
        case "promotion", "refreshPromotion":
            // The Android promotion uses the existing Android Firebase registration.
            result([String: String]())
        case "qiblaARSupported":
            result(compass.supportsAR())
        case "openQiblaAR":
            guard compass.supportsAR(),
                  let bearing = arguments["bearing"] as? Double, (0..<360).contains(bearing),
                  let latitude = arguments["latitude"] as? Double,
                  let longitude = arguments["longitude"] as? Double else {
                result("unavailable")
                return
            }
            let origin = CLLocation(latitude: latitude, longitude: longitude)
            let language = arguments["language"] as? String ?? "en"
            let haptics = arguments["haptics"] as? Bool ?? false
            guard compass.hasRecentARLocation(near: origin) else {
                result("uncertain")
                return
            }
            AVCaptureDevice.requestAccess(for: .video) { [weak self] allowed in
                DispatchQueue.main.async {
                    guard allowed else { result("denied"); return }
                    guard let self, let presenter = self.presentingController() else {
                        result("uncertain")
                        return
                    }
                    let controller = QiblaARController(bearing: bearing, language: language, haptics: haptics) { [weak self] in
                        self?.compass.arSignal(near: origin) ?? .location
                    }
                    presenter.present(controller, animated: true)
                    result(nil)
                }
            }
        case "requestLocation":
            compass.requestLocation()
            result(nil)
        case "openLink":
            guard let link = arguments["url"] as? String, let url = URL(string: link) else {
                result(actionError("The link is invalid."))
                return
            }
            UIApplication.shared.open(url) { opened in
                result(opened ? nil : self.actionError("No app could open the link."))
            }
        case "share":
            guard let text = arguments["text"] as? String else {
                result(actionError("Could not open sharing."))
                return
            }
            share([text], result: result)
        case "shareAyahPoster":
            guard let png = arguments["png"] as? FlutterStandardTypedData,
                  let image = UIImage(data: png.data) else {
                result(actionError("Could not open the poster."))
                return
            }
            share([image], result: result)
        case "saveAyahPoster":
            guard let png = arguments["png"] as? FlutterStandardTypedData, !png.data.isEmpty else {
                result(actionError("Could not open the poster."))
                return
            }
            saveAyahPoster(png.data, result: result)
        case "recitationDirectory":
            do {
                var directory = try recitationDirectory()
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                var resources = URLResourceValues()
                resources.isExcludedFromBackup = true
                try directory.setResourceValues(resources)
                result(directory.path)
            } catch {
                result(actionError("Could not open offline recitation storage."))
            }
        case "play":
            guard let address = arguments["url"] as? String, let url = URL(string: address),
                  let token = arguments["token"] as? Int,
                  let allowed = playbackURL(url) else {
                result(actionError("The audio could not be opened."))
                return
            }
            play(allowed, token: token, paused: arguments["paused"] as? Bool ?? false,
                 keepSession: arguments["keepSession"] as? Bool ?? false)
            result(nil)
        case "setRecitationPaused":
            if let token = arguments["token"] as? Int, token == recitationToken,
               let paused = arguments["paused"] as? Bool, let player {
                recitationPaused = paused
                if paused {
                    player.pause()
                } else if player.currentItem?.status == .readyToPlay {
                    startRecitation(player, token: token, reactivate: true)
                }
            }
            result(nil)
        case "stop":
            stop()
            result(nil)
        case "tasbihGoalHaptic":
            do {
                let engine = try goalHapticEngine ?? CHHapticEngine()
                engine.playsHapticsOnly = true
                engine.isAutoShutdownEnabled = true
                goalHapticEngine = engine
                try engine.start()
                let event = CHHapticEvent(
                    eventType: .hapticContinuous,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.9),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.38)
                    ],
                    relativeTime: 0,
                    duration: 0.6
                )
                let pattern = try CHHapticPattern(events: [event], parameters: [])
                try engine.makePlayer(with: pattern).start(atTime: CHHapticTimeImmediate)
                result(nil)
            } catch {
                goalHapticEngine = nil
                result(actionError("The Tasbih goal vibration is unavailable."))
            }
        case "tick":
            do {
                if tick == nil, let asset = Bundle.main.url(forResource: "tick", withExtension: "mp3") {
                    tick = try AVAudioPlayer(contentsOf: asset)
                }
                tick?.currentTime = 0
                tick?.play()
                result(nil)
            } catch {
                result(actionError("The Tasbih sound is unavailable."))
            }
        default:
            result(FlutterMethodNotImplemented)
        }
    }

    private func recitationDirectory() throws -> URL {
        try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                    appropriateFor: nil, create: true).appendingPathComponent("Recitation", isDirectory: true)
    }

    private func playbackURL(_ url: URL) -> URL? {
        if url.scheme == "https" { return url }
        guard url.isFileURL, let root = try? recitationDirectory().resolvingSymlinksInPath() else { return nil }
        let local = url.resolvingSymlinksInPath().standardizedFileURL
        var directory: ObjCBool = false
        guard local.path.hasPrefix(root.path + "/"), local.pathExtension == "mp3",
              FileManager.default.fileExists(atPath: local.path, isDirectory: &directory), !directory.boolValue else { return nil }
        return local
    }

    private func play(_ url: URL, token: Int, paused: Bool, keepSession: Bool) {
        stop(releaseSession: false)
        let item = AVPlayerItem(url: url)
        let nextPlayer = AVPlayer(playerItem: item)
        player = nextPlayer
        recitationToken = token
        recitationPaused = paused
        playbackStatus = item.observe(\.status, options: [.initial, .new]) { [weak self, weak nextPlayer] item, _ in
            DispatchQueue.main.async {
                guard let self, let nextPlayer, self.player === nextPlayer else { return }
                switch item.status {
                case .readyToPlay:
                    if !self.recitationPaused { self.startRecitation(nextPlayer, token: token) }
                case .failed:
                    self.stop()
                    self.sendAudioStatus("error", token: token)
                default:
                    break
                }
            }
        }
        playbackEnd = observePlayback(.AVPlayerItemDidPlayToEndTime, item: item, state: "ended", token: token,
                                      releaseSession: !keepSession)
        playbackFailure = observePlayback(.AVPlayerItemFailedToPlayToEndTime, item: item, state: "error", token: token)
    }

    private func startRecitation(_ player: AVPlayer, token: Int, reactivate: Bool = false) {
        do {
            let session = AVAudioSession.sharedInstance()
            if !hasRecitationAudioSession {
                try session.setCategory(.playback)
                hasRecitationAudioSession = true
                try session.setActive(true)
            } else if reactivate {
                try session.setActive(true)
            }
            player.play()
            sendAudioStatus("playing", token: token)
        } catch {
            stop()
            sendAudioStatus("error", token: token)
        }
    }

    private func observePlayback(
        _ name: Notification.Name, item: AVPlayerItem, state: String, token: Int, releaseSession: Bool = true
    ) -> NSObjectProtocol {
        NotificationCenter.default.addObserver(forName: name, object: item, queue: .main) { [weak self, weak item] _ in
            guard let self, let item, self.player?.currentItem === item else { return }
            self.stop(releaseSession: releaseSession)
            self.sendAudioStatus(state, token: token)
        }
    }

    private func sendAudioStatus(_ state: String, token: Int) {
        channel.invokeMethod("audioStatus", arguments: ["token": token, "state": state])
    }

    private func stop(releaseSession: Bool = true) {
        recitationToken = nil
        recitationPaused = false
        playbackStatus?.invalidate()
        playbackStatus = nil
        if let playbackEnd { NotificationCenter.default.removeObserver(playbackEnd) }
        if let playbackFailure { NotificationCenter.default.removeObserver(playbackFailure) }
        playbackEnd = nil
        playbackFailure = nil
        player?.pause()
        player = nil
        if releaseSession && hasRecitationAudioSession {
            hasRecitationAudioSession = false
            let session = AVAudioSession.sharedInstance()
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            try? session.setCategory(.soloAmbient)
        }
    }

    private func saveAyahPoster(_ data: Data, result: @escaping FlutterResult) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                DispatchQueue.main.async {
                    result(FlutterError(code: "photo_access_denied", message: nil, details: nil))
                }
                return
            }
            PHPhotoLibrary.shared().performChanges({
                let options = PHAssetResourceCreationOptions()
                options.originalFilename = "Kanzul-Iman-Ayah.png"
                PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: options)
            }) { saved, error in
                DispatchQueue.main.async {
                    if saved {
                        result(true)
                    } else {
                        result(FlutterError(code: "save_poster", message: error?.localizedDescription, details: nil))
                    }
                }
            }
        }
    }

    private func share(_ items: [Any], result: FlutterResult) {
        guard let presenter = presentingController() else {
            result(actionError("Could not open sharing."))
            return
        }
        let sheet = UIActivityViewController(activityItems: items, applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = presenter.view
        sheet.popoverPresentationController?.sourceRect = CGRect(
            x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 1, height: 1)
        presenter.present(sheet, animated: true)
        result(nil)
    }

    private func presentingController() -> UIViewController? {
        let foregroundScene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        var presenter = foregroundScene?.windows.first { $0.isKeyWindow }?.rootViewController
        while let next = presenter?.presentedViewController { presenter = next }
        return presenter
    }

    private func actionError(_ message: String) -> FlutterError {
        FlutterError(code: "ios_action", message: message, details: nil)
    }
}
