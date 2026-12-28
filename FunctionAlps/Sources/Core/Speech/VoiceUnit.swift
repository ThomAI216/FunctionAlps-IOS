import AudioToolbox
import AVFoundation

/// The phone's own voice processing, as in a call: the voice close by is kept, a fan, a street or the next table is taken out. It is the unit behind an
/// `AVAudioEngine` input with voice processing on, asked for directly: each step answers with a number, where the engine raises an exception Swift cannot catch
/// (`MicSource`). It plays nothing. `start()` throws when this phone cannot, and `MicSource` goes on without it.
final class VoiceUnit: @unchecked Sendable {
    enum Failure: Error { case missing, refused(OSStatus) }

    private let onSound: @Sendable (AVAudioPCMBuffer) -> Void
    /// What the transcribers work with; the unit converts from the microphone, whichever it is.
    private let format: AVAudioFormat
    private var unit: AudioUnit?

    private static let microphone: AudioUnitElement = 1, speaker: AudioUnitElement = 0

    /// `onSound` is called on the sound's own thread: it only hands the piece on.
    init(onSound: @escaping @Sendable (AVAudioPCMBuffer) -> Void) throws {
        guard let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false) else { throw Failure.missing }
        self.format = format
        self.onSound = onSound
    }

    deinit { stop() }

    func start() throws {
        var wanted = AudioComponentDescription(componentType: kAudioUnitType_Output, componentSubType: kAudioUnitSubType_VoiceProcessingIO,
                                               componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0)
        guard let component = AudioComponentFindNext(nil, &wanted) else { throw Failure.missing }
        var made: AudioUnit?
        try Self.check(AudioComponentInstanceNew(component, &made))
        guard let unit = made else { throw Failure.missing }
        self.unit = unit
        do {
            try prepare(unit)
            try Self.check(AudioUnitInitialize(unit))
            // A voice far away is not lifted. Not every phone lets one say so.
            var lift: UInt32 = 0
            _ = AudioUnitSetProperty(unit, kAUVoiceIOProperty_VoiceProcessingEnableAGC, kAudioUnitScope_Global, Self.microphone, &lift, UInt32(MemoryLayout<UInt32>.size))
            try Self.check(AudioOutputUnitStart(unit))
        } catch {
            stop()
            throw error
        }
    }

    /// After this no more sound comes.
    func stop() {
        guard let unit else { return }
        AudioOutputUnitStop(unit)
        AudioUnitUninitialize(unit)
        AudioComponentInstanceDispose(unit)
        self.unit = nil
    }

    private func prepare(_ unit: AudioUnit) throws {
        var on: UInt32 = 1
        try Self.check(AudioUnitSetProperty(unit, kAudioOutputUnitProperty_EnableIO, kAudioUnitScope_Input, Self.microphone, &on, UInt32(MemoryLayout<UInt32>.size)))
        var shape: AudioStreamBasicDescription = format.streamDescription.pointee
        let size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        try Self.check(AudioUnitSetProperty(unit, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Output, Self.microphone, &shape, size))
        try Self.check(AudioUnitSetProperty(unit, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, Self.speaker, &shape, size))
        var hears = AURenderCallbackStruct(inputProc: voiceUnitHears, inputProcRefCon: Unmanaged.passUnretained(self).toOpaque())
        var says = AURenderCallbackStruct(inputProc: voiceUnitSaysNothing, inputProcRefCon: nil)
        let link = UInt32(MemoryLayout<AURenderCallbackStruct>.size)
        try Self.check(AudioUnitSetProperty(unit, kAudioOutputUnitProperty_SetInputCallback, kAudioUnitScope_Global, Self.microphone, &hears, link))
        try Self.check(AudioUnitSetProperty(unit, kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input, Self.speaker, &says, link))
    }

    fileprivate func take(_ flags: UnsafeMutablePointer<AudioUnitRenderActionFlags>, _ time: UnsafePointer<AudioTimeStamp>, _ bus: UInt32, _ frames: UInt32) -> OSStatus {
        guard let unit, frames > 0, let piece = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return noErr }
        piece.frameLength = frames
        let status = AudioUnitRender(unit, flags, time, bus, frames, piece.mutableAudioBufferList)
        if status == noErr { onSound(piece) }
        return status
    }

    private static func check(_ status: OSStatus) throws {
        if status != noErr { throw Failure.refused(status) }
    }
}

private func voiceUnitHears(_ me: UnsafeMutableRawPointer, _ flags: UnsafeMutablePointer<AudioUnitRenderActionFlags>, _ time: UnsafePointer<AudioTimeStamp>, _ bus: UInt32, _ frames: UInt32,
                            _ data: UnsafeMutablePointer<AudioBufferList>?) -> OSStatus {
    Unmanaged<VoiceUnit>.fromOpaque(me).takeUnretainedValue().take(flags, time, bus, frames)
}

private func voiceUnitSaysNothing(_ me: UnsafeMutableRawPointer, _ flags: UnsafeMutablePointer<AudioUnitRenderActionFlags>, _ time: UnsafePointer<AudioTimeStamp>, _ bus: UInt32, _ frames: UInt32,
                                  _ data: UnsafeMutablePointer<AudioBufferList>?) -> OSStatus {
    guard let data else { return noErr }
    for piece in UnsafeMutableAudioBufferListPointer(data) {
        if let sound = piece.mData { memset(sound, 0, Int(piece.mDataByteSize)) }
    }
    flags.pointee.insert(.unitRenderAction_OutputIsSilence)
    return noErr
}
