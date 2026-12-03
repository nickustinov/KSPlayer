//
//  TimestampMend.swift
//  KSPlayer
//

/// Carries a live stream's timestamps on where its packager's clock steps back.
///
/// A stream's decode times never go back, but a live packager's sometimes do between two
/// segments: af-play's BBC Two HD stepped back 3.8 to 6.1 s at six joins in five minutes on
/// 2026-12-02, five of them with no `EXT-X-DISCONTINUITY` – which FFmpeg's HLS demuxer passes by
/// anyway. Raw, a step leaves the picture's timestamps behind the sound's clock, and
/// `KSOptions.videoClockSync` drops frames to catch up – past a second behind with more than one
/// frame queued, every decoded picture: a second's stop at each step on Sky Cinema that night.
///
/// Every packet after a step is moved on by it, so the timeline runs on. The first stream to step
/// sets the offset, and another stepping by about as much soon after takes the same one, so
/// sound and picture keep the sync the source gave them; a step too unlike, or long after, is the
/// stream's own. A step forward – time passed with nothing in it – is left alone: it is true, and
/// a sparse stream's next packet looks the same. Times are microseconds.
struct TimestampMend {
    /// Further back than this from where a stream's last packet ended is a step: a join
    /// overlaps by a frame or two at most (25 ms on af-play).
    static let step: Int64 = 500_000
    /// Another stream's step this close in size to the last is the same one…
    static let alike: Int64 = 1_000_000
    /// …landing this close to where it landed.
    static let near: Int64 = 10_000_000

    private struct Stream {
        /// Where its last packet ended, raw.
        var end: Int64
        var offset: Int64
        /// The number of the last step it took.
        var step: Int
    }

    private struct Step {
        var number: Int
        /// How far it went: negative.
        var size: Int64
        /// Where it landed, raw.
        var time: Int64
        var offset: Int64
    }

    private var streams = [Int32: Stream]()
    private var last: Step?
    /// The offset of the last step: a stream starting takes it, and a stream not checked for steps.
    private(set) var latest: Int64 = 0

    /// What to add to the timestamps of a stream's packet decoded at `time` and lasting `duration`.
    mutating func offset(stream index: Int32, time: Int64, duration: Int64) -> Int64 {
        guard var stream = streams[index] else {
            streams[index] = Stream(end: time + duration, offset: latest, step: last?.number ?? 0)
            return latest
        }
        let size = time - stream.end
        if size < -Self.step {
            if let last, last.number > stream.step, abs(size - last.size) <= Self.alike, abs(time - last.time) <= Self.near {
                stream.offset = last.offset
                stream.step = last.number
            } else {
                stream.offset -= size
                stream.step = (last?.number ?? 0) + 1
                last = Step(number: stream.step, size: size, time: time, offset: stream.offset)
                latest = stream.offset
                KSLog("[timestamps] stream \(index) stepped back \(Double(-size) / 1_000_000) s, carried on")
            }
        }
        stream.end = time + duration
        streams[index] = stream
        return stream.offset
    }

    /// After a seek the streams start again from where it landed, at the latest offset.
    mutating func seeked() {
        streams.removeAll()
    }
}
