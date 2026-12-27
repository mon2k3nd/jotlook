import AVFoundation
import Foundation

/// Native iOS ambient audio bite bridge matching Android `JotlookAudioBridge.kt`
/// (`com.phd.jotlook/audio`: 44.1kHz AAC .m4a recording, 5.5s hard ceiling,
/// amplitude metering, ducking playback, and clean session deactivation).
final class JotlookAudioBridge: NSObject, AVAudioPlayerDelegate {
  static let shared = JotlookAudioBridge()

  private var recorder: AVAudioRecorder?
  private var player: AVAudioPlayer?
  private var activeOutputPath: String?
  private var onPlaybackComplete: (() -> Void)?

  private func deactivateAudioSessionSafely() {
    try? AVAudioSession.sharedInstance().setActive(
      false,
      options: [.notifyOthersOnDeactivation]
    )
  }

  func startRecording(outputPath: String) -> Bool {
    stopPlayback()
    let session = AVAudioSession.sharedInstance()
    do {
      try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
      try session.setActive(true)
      let url = URL(fileURLWithPath: outputPath)
      try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(),
        withIntermediateDirectories: true
      )
      let settings: [String: Any] = [
        AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
        AVSampleRateKey: 44100,
        AVNumberOfChannelsKey: 1,
        AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
        AVEncoderBitRateKey: 64000,
      ]
      let rec = try AVAudioRecorder(url: url, settings: settings)
      rec.isMeteringEnabled = true
      guard rec.record(forDuration: 5.5) else {
        deactivateAudioSessionSafely()
        return false
      }
      recorder = rec
      activeOutputPath = outputPath
      return true
    } catch {
      deactivateAudioSessionSafely()
      return false
    }
  }

  func stopRecording() -> String? {
    guard let rec = recorder else { return nil }
    rec.stop()
    recorder = nil
    let path = activeOutputPath
    activeOutputPath = nil
    deactivateAudioSessionSafely()
    if let p = path, FileManager.default.fileExists(atPath: p) {
      return p
    }
    return nil
  }

  func getAmplitudeNormalized() -> Double {
    guard let rec = recorder, rec.isRecording else { return 0.0 }
    rec.updateMeters()
    let db = Double(rec.averagePower(forChannel: 0)) // -160..0 dB
    let normalized = (db + 55.0) / 55.0
    return max(0.0, min(1.0, normalized))
  }

  func playFile(filePath: String, onComplete: @escaping () -> Void) -> Bool {
    stopPlayback()
    let url = URL(fileURLWithPath: filePath)
    guard FileManager.default.fileExists(atPath: filePath) else { return false }
    do {
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(
        .playback,
        mode: .default,
        options: [.mixWithOthers, .duckOthers]
      )
      try session.setActive(true)
      let p = try AVAudioPlayer(contentsOf: url)
      p.delegate = self
      onPlaybackComplete = onComplete
      guard p.play() else {
        deactivateAudioSessionSafely()
        return false
      }
      player = p
      return true
    } catch {
      deactivateAudioSessionSafely()
      return false
    }
  }

  func stopPlayback() {
    let wasPlaying = player != nil
    player?.stop()
    player = nil
    onPlaybackComplete = nil
    if wasPlaying {
      deactivateAudioSessionSafely()
    }
  }

  func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    let cb = onPlaybackComplete
    self.player = nil
    onPlaybackComplete = nil
    deactivateAudioSessionSafely()
    cb?()
  }
}
