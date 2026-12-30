import CoreMedia
import CoreVideo
import os
import VideoToolbox

/// What keeps the chip's shared voltage up: a hardware video encoder that's open, with next to nothing
/// to encode.
///
/// The memory fabric runs at that voltage. A fast 5K display asks for the middle one, macOS leaves it at
/// the lowest whenever the Mac isn't busy, and then many frames aren't done in time. An encoder that has
/// had a frame asks for the highest for as long as it's open, and is given it. The CPU and the GPU can
/// have it raised, too, but only by running at full speed themselves.
///
/// It's a ProRes one, as that's a part of the chip of its own. The one for HEVC and H.264 does as well,
/// but only until another app uses it: what it asks for is up to whoever had the last frame.
///
/// It can all be seen in IOReport, under "SoC Stats", "Events": `DISP_EXT_VNOM` is what the display asks
/// for, and `SOC_VMIN`, `SOC_VNOM` and `SOC_VMAX` are what there is.
public final class Flame {
    public struct Failure: Error, CustomStringConvertible {
        var step: String
        var status: OSStatus

        public var description: String { "the video encoder couldn't \(step) (\(status))" }
    }

    /// In pixels, each way. The size makes no difference.
    private static let size = 256

    private var session: VTCompressionSession?
    private var frame: CVPixelBuffer?
    private var frames: Int64 = 0

    public init() {}

    deinit { putOut() }

    /// Call it every second or so for as long as it should be lit. One frame is enough, but another costs
    /// next to nothing, and lights it again if it went out. If the encoder's process dies, that takes
    /// VideoToolbox some 9 seconds, which this waits for.
    public func light() throws {
        do {
            let session = try session ?? Self.open()
            self.session = session
            try encode(in: session)
        } catch {
            // For the next one to start over.
            putOut()
            throw error
        }
    }

    public func putOut() {
        guard let session else { return }
        VTCompressionSessionInvalidate(session)
        self.session = nil
    }

    private static func open() throws -> VTCompressionSession {
        var session: VTCompressionSession?
        let hardware = [kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder: true] as CFDictionary
        try check("open", VTCompressionSessionCreate(
            allocator: nil, width: Int32(size), height: Int32(size), codecType: kCMVideoCodecType_AppleProRes422Proxy,
            encoderSpecification: hardware, imageBufferAttributes: nil, compressedDataAllocator: nil,
            outputCallback: nil, refcon: nil, compressionSessionOut: &session
        ))
        guard let session else { throw Failure(step: "open", status: noErr) }
        // This is what makes it ask. Without it, or when it only has to keep up with real time, it doesn't.
        try check("be set up", VTSessionSetProperty(session, key: kVTCompressionPropertyKey_RealTime, value: kCFBooleanFalse))
        return session
    }

    private func encode(in session: VTCompressionSession) throws {
        let frame = try frame ?? Self.makeFrame()
        self.frame = frame
        frames += 1
        let result = OSAllocatedUnfairLock(initialState: noErr)
        try Self.check("take a frame", VTCompressionSessionEncodeFrame(
            session, imageBuffer: frame, presentationTimeStamp: CMTime(value: frames, timescale: 1),
            duration: .invalid, frameProperties: nil, infoFlagsOut: nil
        ) { status, _, _ in result.withLock { $0 = status } })
        // Waits for the frame, which takes a few milliseconds.
        try Self.check("finish a frame", VTCompressionSessionCompleteFrames(session, untilPresentationTimeStamp: .invalid))
        try Self.check("encode a frame", result.withLock { $0 })
    }

    private static func makeFrame() throws -> CVPixelBuffer {
        var frame: CVPixelBuffer?
        let attributes = [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary
        try check("have a frame", CVPixelBufferCreate(
            nil, size, size, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, attributes, &frame
        ))
        guard let frame else { throw Failure(step: "have a frame", status: noErr) }
        return frame
    }

    private static func check(_ step: String, _ status: OSStatus) throws {
        guard status == noErr else { throw Failure(step: step, status: status) }
    }
}
