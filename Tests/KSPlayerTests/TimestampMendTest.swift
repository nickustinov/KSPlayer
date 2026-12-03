@testable import KSPlayer
import XCTest

/// A live stream's timestamps carried on across a step back in its packager's clock – af-play's
/// BBC Two HD on 2026-12-02: picture and sound stepping back about 3.8 s at a join.
class TimestampMendTest: XCTestCase {
    private let video: Int32 = 0
    private let audio: Int32 = 1
    private let frame: Int64 = 20000 // 50 a second
    private let sound: Int64 = 21333 // AAC at 48 kHz

    func testARunningStreamIsLeftAlone() {
        var mend = TimestampMend()
        for index in 0 ..< 500 {
            XCTAssertEqual(mend.offset(stream: video, time: Int64(index) * frame, duration: frame), 0)
            XCTAssertEqual(mend.offset(stream: audio, time: Int64(index) * sound, duration: sound), 0)
        }
    }

    func testAJoinOverlappingByAFrameIsLeftAlone() {
        var mend = TimestampMend()
        _ = mend.offset(stream: video, time: 0, duration: frame)
        XCTAssertEqual(mend.offset(stream: video, time: frame - 25000, duration: frame), 0)
    }

    func testAStepForwardIsLeftAlone() {
        var mend = TimestampMend()
        _ = mend.offset(stream: video, time: 0, duration: frame)
        XCTAssertEqual(mend.offset(stream: video, time: 16_240_000, duration: frame), 0)
    }

    func testPictureAndSoundSteppingBackTogetherAreCarriedOnByTheFirstStep() {
        var mend = TimestampMend()
        _ = mend.offset(stream: video, time: 10_000_000, duration: frame)
        _ = mend.offset(stream: audio, time: 10_000_000, duration: sound)
        // The picture steps 3.845 s back, the sound 3.880 s a few packets later.
        let picture = mend.offset(stream: video, time: 10_020_000 - 3_845_000, duration: frame)
        XCTAssertEqual(picture, 3_845_000)
        XCTAssertEqual(mend.offset(stream: video, time: 10_040_000 - 3_845_000, duration: frame), picture)
        XCTAssertEqual(mend.offset(stream: audio, time: 10_021_333 - 3_880_000, duration: sound), picture)
        XCTAssertEqual(mend.offset(stream: audio, time: 10_042_666 - 3_880_000, duration: sound), picture)
    }

    func testStepsAddUp() {
        var mend = TimestampMend()
        _ = mend.offset(stream: video, time: 10_000_000, duration: frame)
        _ = mend.offset(stream: video, time: 6_200_000, duration: frame)
        XCTAssertEqual(mend.offset(stream: video, time: 0, duration: frame), 3_820_000 + 6_220_000)
    }

    func testStepsTooUnlikeToBeOneCarryEachStreamOnByItsOwn() {
        var mend = TimestampMend()
        _ = mend.offset(stream: video, time: 10_000_000, duration: frame)
        _ = mend.offset(stream: audio, time: 10_000_000, duration: sound)
        XCTAssertEqual(mend.offset(stream: video, time: 10_020_000 - 3_500_000, duration: frame), 3_500_000)
        XCTAssertEqual(mend.offset(stream: audio, time: 10_021_333 - 10_600_000, duration: sound), 10_600_000)
    }

    func testAStepLongAfterTheOtherStreamsIsItsOwn() {
        var mend = TimestampMend()
        _ = mend.offset(stream: video, time: 10_000_000, duration: frame)
        _ = mend.offset(stream: audio, time: 10_000_000, duration: sound)
        // Only the picture stepped; the sound runs on and steps alike only half a minute later.
        XCTAssertEqual(mend.offset(stream: video, time: 6_180_000, duration: frame), 3_840_000)
        XCTAssertEqual(mend.offset(stream: audio, time: 40_000_000, duration: sound), 0)
        XCTAssertEqual(mend.offset(stream: audio, time: 36_200_000, duration: sound), 3_821_333)
    }

    func testAStreamStartingAfterAStepTakesItsOffset() {
        var mend = TimestampMend()
        _ = mend.offset(stream: video, time: 10_000_000, duration: frame)
        _ = mend.offset(stream: video, time: 6_180_000, duration: frame)
        XCTAssertEqual(mend.offset(stream: audio, time: 6_190_000, duration: sound), 3_840_000)
        XCTAssertEqual(mend.latest, 3_840_000)
    }

    func testASeekBackIsNoStep() {
        var mend = TimestampMend()
        _ = mend.offset(stream: video, time: 10_000_000, duration: frame)
        _ = mend.offset(stream: video, time: 6_180_000, duration: frame)
        mend.seeked()
        XCTAssertEqual(mend.offset(stream: video, time: 1_000_000, duration: frame), 3_840_000)
        XCTAssertEqual(mend.offset(stream: video, time: 1_020_000, duration: frame), 3_840_000)
    }
}
