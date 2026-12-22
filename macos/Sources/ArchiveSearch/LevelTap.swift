import AVFoundation
import MediaToolbox
import os

/// Lit la crête du son qui passe dans l'AVPlayer, avant le réglage de volume.
/// Le fil audio tente le verrou et n'attend jamais.
final class LevelTap: @unchecked Sendable {
    private let lock = OSAllocatedUnfairLock(initialState: Float(0))
    private var isFloat = false

    /// Crête depuis la dernière lecture, 0…1.
    func read() -> Double { lock.withLock { p in let v = p; p = 0; return Double(v) } }

    /// Le mixage à poser sur l'item ; nil si la piste ne se laisse pas mesurer.
    func mix(for track: AVAssetTrack) -> AVAudioMix? {
        var calls = MTAudioProcessingTapCallbacks(
            version: kMTAudioProcessingTapCallbacksVersion_0,
            clientInfo: UnsafeMutableRawPointer(Unmanaged.passRetained(self).toOpaque()),
            init: { _, info, storage in storage.pointee = info },
            finalize: { tap in Unmanaged<LevelTap>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).release() },
            prepare: { tap, _, format in
                let f = format.pointee
                Unmanaged<LevelTap>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).takeUnretainedValue().isFloat =
                    f.mFormatFlags & kAudioFormatFlagIsFloat != 0 && f.mBitsPerChannel == 32
            },
            unprepare: nil,
            process: { tap, frames, _, buffers, framesOut, flagsOut in
                guard MTAudioProcessingTapGetSourceAudio(tap, frames, buffers, flagsOut, nil, framesOut) == noErr else { return }
                Unmanaged<LevelTap>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).takeUnretainedValue().measure(buffers)
            })
        var tap: MTAudioProcessingTap?
        guard MTAudioProcessingTapCreate(kCFAllocatorDefault, &calls, kMTAudioProcessingTapCreationFlag_PreEffects, &tap) == noErr,
              let tap else { return nil }
        let input = AVMutableAudioMixInputParameters(track: track)
        input.audioTapProcessor = tap
        let mix = AVMutableAudioMix()
        mix.inputParameters = [input]
        return mix
    }

    private func measure(_ buffers: UnsafeMutablePointer<AudioBufferList>) {
        guard isFloat else { return }
        var top: Float = 0
        for b in UnsafeMutableAudioBufferListPointer(buffers) {
            guard let p = b.mData?.assumingMemoryBound(to: Float.self) else { continue }
            for i in 0..<Int(b.mDataByteSize) / 4 { top = max(top, abs(p[i])) }
        }
        let peak = top
        lock.withLockIfAvailable { $0 = max($0, peak) }
    }
}
