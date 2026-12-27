import AVFoundation
import Foundation

/// Native iOS Apple Live Photo capture coordinator (`AVCapturePhotoOutput`).
/// Provides true system-level 1-tap Live Photo buffering (~1.5s pre + ~1.5s post)
/// with paired still JPEG/HEIC + companion `.mov` when compiled on macOS/Xcode.
@available(iOS 13.0, *)
final class JotlookLivePhotoBridge: NSObject, AVCapturePhotoCaptureDelegate {
    private var activePhotoOutput: AVCapturePhotoOutput?
    private var completionHandler: ((_ photoPath: String?, _ moviePath: String?, _ error: Error?) -> Void)?
    private var capturedStillPath: String?
    private var capturedMoviePath: String?

    func configure(photoOutput: AVCapturePhotoOutput) {
        activePhotoOutput = photoOutput
        if photoOutput.isLivePhotoCaptureSupported {
            photoOutput.isLivePhotoCaptureEnabled = true
        }
    }

    func captureOneTapLivePhoto(
        stillOutputURL: URL,
        movieOutputURL: URL,
        flashMode: AVCaptureDevice.FlashMode,
        completion: @escaping (_ photoPath: String?, _ moviePath: String?, _ error: Error?) -> Void
    ) {
        guard let output = activePhotoOutput else {
            completion(nil, nil, NSError(domain: "JotlookLivePhoto", code: -1))
            return
        }
        let settings = AVCapturePhotoSettings()
        if output.supportedFlashModes.contains(flashMode) {
            settings.flashMode = flashMode
        }
        if output.isLivePhotoCaptureSupported && output.isLivePhotoCaptureEnabled {
            try? FileManager.default.removeItem(at: movieOutputURL)
            settings.livePhotoMovieFileURL = movieOutputURL
        }
        capturedStillPath = stillOutputURL.path
        capturedMoviePath = nil
        completionHandler = completion
        output.capturePhoto(with: settings, delegate: self)
    }

    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        guard error == nil, let data = photo.fileDataRepresentation(), let path = capturedStillPath else {
            return
        }
        try? data.write(to: URL(fileURLWithPath: path), options: .atomic)
    }

    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingLivePhotoToMovieFileAt outputFileURL: URL,
        duration: CMTime,
        photoDisplayTime: CMTime,
        resolvedSettings: AVCaptureResolvedPhotoSettings,
        error: Error?
    ) {
        if error == nil && FileManager.default.fileExists(atPath: outputFileURL.path) {
            capturedMoviePath = outputFileURL.path
        }
    }

    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings,
        error: Error?
    ) {
        let cb = completionHandler
        completionHandler = nil
        cb?(capturedStillPath, capturedMoviePath, error)
    }
}
