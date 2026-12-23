import XCTest
@testable import PhotographyCore

final class AutoCaptureRegressionTests: XCTestCase {
    /// Labeled synthetic low-contrast texture: passes detail checks without a perfect quality score.
    private func frame(_ time: Double = 0, mode: PhotographyMode = .portrait) -> FrameAnalysis {
        let pixels = (0..<400).map { Float(0.46 + 0.06 * sin(Double($0 % 20) * 2 * .pi / 5)) }
        let box = Region(x: 0.4, y: 0.3, width: 0.2, height: 0.4)
        let measured = ImageMathematics.measure(luma: pixels, width: 20, height: 20, subject: box)!
        return FrameAnalysis(timestamp: time, scene: SceneClassification(mode: mode, confidence: 0.9),
            subjects: [SubjectObservation(kind: .person, region: box, confidence: 0.9, faceQuality: 0.25)],
            measurements: measured, stability: StabilityMetrics(score: 0.95), width: 300, height: 400)
    }
    private func score(_ f: FrameAnalysis) -> PhotoQualityScore { PhotoQualityEngine.evaluate(f, style: .thirds) }
    private func reason(_ f: FrameAnalysis, now: Double? = nil, policy: CapturePolicy = CapturePolicy()) -> String? {
        CaptureReadiness.waitingReason(now: now ?? f.timestamp, frame: f, score: score(f), policy: policy)
    }
    private func tilted(_ time: Double = 0, mode: PhotographyMode = .landscape) -> FrameAnalysis {
        var f = frame(time, mode: mode)
        f.horizon = 0.1; f.horizonConfidence = 0.95; f.stability?.levelRoll = 0.09
        return f
    }
    func testBalancedCapturesUsableMeasuredPhotoBelowIdealScore() {
        let f = frame(), quality = score(f)
        XCTAssertGreaterThan(f.measurements.sharpness, 0.2)
        XCTAssertLessThan(quality.value, 85)
        XCTAssertFalse(quality.ready)
        XCTAssertTrue(quality.blockers.isEmpty)
        XCTAssertNil(reason(f))
        var c = AutoCaptureController(); c.setEnabled(true)
        XCTAssertFalse(c.update(now: 0, active: true, frame: f, score: quality))
        let next = frame(0.8)
        XCTAssertFalse(c.update(now: 0.8, active: true, frame: next, score: score(next)))
        XCTAssertEqual(c.state, .countdown)
        XCTAssertNil(c.waitingReason)
        let last = frame(1.9)
        XCTAssertTrue(c.update(now: 1.9, active: true, frame: last, score: score(last)))
        XCTAssertFalse(c.update(now: 2, active: true, frame: frame(2), score: score(frame(2))))
    }
    func testStrictTargetStillWaitsAndExplainsWhy() {
        var p = CapturePolicy(); p.goal = .qualityTarget; p.threshold = 90
        let f = frame()
        XCTAssertTrue(reason(f, policy: p)?.contains("below your target") == true)
        var c = AutoCaptureController(); c.policy = p; c.setEnabled(true)
        for t in [0.0, 1, 3, 10, 60] {
            let f = frame(t)
            XCTAssertFalse(c.update(now: t, active: true, frame: f, score: score(f)))
            XCTAssertNil(c.deadline)
        }
        XCTAssertTrue(c.waitingReason?.contains("below your target") == true)
    }
    func testFocusLightingMotionAndLostPersonContinueToBlock() {
        var f = frame(); f.focusAdjusting = true
        XCTAssertEqual(reason(f), "Focus is adjusting")
        f = frame(); f.measurements.sharpness = 0.1
        XCTAssertEqual(reason(f), "Insufficient visible detail to confirm focus")
        f = frame(); f.measurements.lighting.mean = 0.05
        XCTAssertEqual(reason(f), "Extreme exposure")
        f = frame(); f.measurements.lighting.subjectMean = 0.2; f.measurements.lighting.backgroundMean = 0.8
        XCTAssertEqual(reason(f), "Turn the subject toward the light")
        f = frame(); f.stability?.score = 0.6
        XCTAssertEqual(reason(f), "Hold steady")
        f = frame(); f.stability?.subjectSpeed = 0.2
        XCTAssertEqual(reason(f), "Subject is moving")
        f = frame(); f.subjects = []
        XCTAssertEqual(reason(f), "Person not detected")
        f = frame(); f.selectedID = UUID()
        XCTAssertNotNil(reason(f))
    }
    func testMissingOrUnreliableMeasurementsNeverAuthorizeBalancedCapture() {
        var f = frame(); f.stability = nil
        XCTAssertEqual(reason(f), "Stability measurement unavailable")
        f = frame(); f.subjects[0].confidence = 0.55
        XCTAssertEqual(reason(f), "Waiting for a reliable subject detection")
        var q = score(frame()); q.metrics.removeAll { $0.name == "Focus" }
        XCTAssertEqual(CaptureReadiness.waitingReason(now: 0, frame: frame(), score: q, policy: CapturePolicy()), "Waiting for camera measurements")
        q = score(frame()); q.metrics = q.metrics.map { QualityMetric($0.name, value: $0.value, confidence: 0.1, weight: $0.weight) }
        XCTAssertNotNil(CaptureReadiness.waitingReason(now: 0, frame: frame(), score: q, policy: CapturePolicy()))
    }
    func testObservationAgeIncludesTimeSinceFrameDuringCountdown() {
        var f = frame(); f.observationAge = 0.6
        XCTAssertNil(reason(f))
        XCTAssertEqual(reason(f, now: 0.25), "Vision observations are stale")
        XCTAssertEqual(reason(f, now: 0.5), "Waiting for a fresh camera frame")
    }
    func testCountdownCancelsOnEssentialFailureAndRequiresNewStableWindow() {
        var c = AutoCaptureController(); c.setEnabled(true)
        for t in [0.0, 0.8] { let f = frame(t); _ = c.update(now: t, active: true, frame: f, score: score(f)) }
        XCTAssertNotNil(c.deadline)
        var f = frame(1.9); f.focusAdjusting = true
        XCTAssertFalse(c.update(now: 1.9, active: true, frame: f, score: score(f)))
        XCTAssertNil(c.deadline); XCTAssertEqual(c.waitingReason, "Focus is adjusting")
        let recovered = frame(2)
        XCTAssertFalse(c.update(now: 2, active: true, frame: recovered, score: score(recovered)))
        XCTAssertNil(c.deadline)
    }
    func testExplicitWholeSceneCanCaptureWithoutSaliencyOrFakeHorizon() {
        var f = frame(mode: .landscape); f.subjects = []
        XCTAssertNil(f.horizon)
        XCTAssertFalse(score(f).metrics.contains { $0.name == "Composition" })
        XCTAssertNil(reason(f))
        f.scene.mode = .generic
        XCTAssertNotNil(reason(f))
    }
    func testExtraExpressionAndReferenceBlockersCannotBeBypassed() {
        for blocker in ["Waiting for a confirmed smile or open-eye group readiness", "Reference aspect ratio differs; use matching framing or manual capture"] {
            var q = score(frame()); q.blockers.append(blocker)
            XCTAssertEqual(CaptureReadiness.waitingReason(now: 0, frame: frame(), score: q, policy: CapturePolicy()), blocker)
        }
    }
    func testNativeFaceRankingDoesNotRequireAnUncalibratedProbabilityCutoff() {
        var f = frame(mode: .group); var second = f.subjects[0]
        second.id = UUID(); second.region = Region(x: 0.65, y: 0.3, width: 0.2, height: 0.4)
        f.subjects.append(second)
        XCTAssertFalse(score(f).blockers.contains("Wait until every visible face has a reliable readiness measurement"))
        f.subjects[1].faceQuality = nil
        XCTAssertTrue(score(f).blockers.contains("Wait until every visible face has a reliable readiness measurement"))
    }
    func testLegacyPoliciesDecodeWithoutLosingCustomizedValues() throws {
        let old = Data(#"{"threshold":85,"stableDuration":1.2,"countdown":3,"cooldown":5}"#.utf8)
        let p = try JSONDecoder().decode(CapturePolicy.self, from: old)
        XCTAssertEqual(p.goal, .clearAndSteady); XCTAssertEqual(p.stableDuration, 1.2); XCTAssertEqual(p.countdown, 3); XCTAssertEqual(p.cooldown, 5)
        let customized = try JSONDecoder().decode(CapturePolicy.self, from: Data(#"{"threshold":92}"#.utf8))
        XCTAssertEqual(customized.goal, .qualityTarget); XCTAssertEqual(customized.threshold, 92)
        let roundTrip = try JSONDecoder().decode(CapturePolicy.self, from: JSONEncoder().encode(p))
        XCTAssertEqual(roundTrip.goal, p.goal)
    }
    func testPortraitIndoorAndProductNeverReceiveHorizonNag() {
        for mode: PhotographyMode in [.portrait, .selfie, .indoor, .product, .food, .generic] {
            var e = PhotographyDecisionEngine()
            for t in [0.0, 0.4, 0.9, 1.3, 3, 20] {
                XCTAssertNotEqual(e.decide(tilted(t, mode: mode), style: .centered).metric, "Horizon")
            }
        }
    }
    func testHorizonNeedsConfidenceGravityAgreementAndPersistentTilt() {
        var e = PhotographyDecisionEngine()
        XCTAssertNotEqual(e.decide(tilted(), style: .centered).metric, "Horizon")
        _ = e.decide(tilted(0.4), style: .centered)
        _ = e.decide(tilted(0.9), style: .centered)
        XCTAssertEqual(e.decide(tilted(1.3), style: .centered).metric, "Horizon")
        // Stop the old instruction immediately on scene change.
        XCTAssertNotEqual(e.decide(tilted(1.4, mode: .portrait), style: .centered).metric, "Horizon")
        var f = tilted(); f.horizonConfidence = 0.7
        XCTAssertNil(HorizonEvidence.confirmedAngle(f))
        f = tilted(); f.stability?.levelRoll = 0
        XCTAssertNil(HorizonEvidence.confirmedAngle(f))
        f = tilted(); f.stability?.levelRoll = nil
        XCTAssertNil(HorizonEvidence.confirmedAngle(f))
        f = tilted(); f.observationAge = 1
        XCTAssertNil(HorizonEvidence.confirmedAngle(f))
    }
    func testLevelWorksInPortraitLandscapeAndAbstainsWhenFlat() {
        XCTAssertEqual(HorizonEvidence.level(gravityX: 0, gravityY: -1)!, 0, accuracy: 0.0001)
        XCTAssertEqual(HorizonEvidence.level(gravityX: 1, gravityY: 0)!, 0, accuracy: 0.0001)
        XCTAssertEqual(HorizonEvidence.level(gravityX: -1, gravityY: 0)!, 0, accuracy: 0.0001)
        XCTAssertEqual(HorizonEvidence.level(gravityX: sin(0.1), gravityY: -cos(0.1))!, 0.1, accuracy: 0.0001)
        XCTAssertNil(HorizonEvidence.level(gravityX: 0, gravityY: 0.1))
        XCTAssertNil(HorizonEvidence.level(gravityX: .nan, gravityY: 1))
    }
    func testChangingOrSmallHorizonTiltsDoNotBecomePersistentPrompts() {
        var e = PhotographyDecisionEngine()
        for i in 0..<30 {
            var f = tilted(Double(i) * 0.1)
            f.horizon = i.isMultiple(of: 2) ? 0.1 : -0.1
            XCTAssertNotEqual(e.decide(f, style: .centered).metric, "Horizon")
        }
        e.reset()
        for t in [0.0, 0.4, 0.9, 1.3, 3] {
            var f = tilted(t); f.horizon = 0.03; f.stability?.levelRoll = 0.03
            XCTAssertNotEqual(e.decide(f, style: .centered).metric, "Horizon")
        }
    }
    func testAutomaticCountdownRemainsVisibleEvenForInvalidStoredZero() {
        var p = CapturePolicy(); p.countdown = 0
        XCTAssertEqual(p.validated().countdown, 1)
    }
    func testOptionalHorizonTipDoesNotBlockBalancedCountdown() {
        var c = AutoCaptureController(); c.setEnabled(true)
        for t in [0.0, 0.8] { let f = tilted(t); _ = c.update(now: t, active: true, frame: f, score: score(f)) }
        XCTAssertEqual(c.state, .countdown); XCTAssertNil(c.waitingReason)
        let f = tilted(1.9)
        XCTAssertTrue(c.update(now: 1.9, active: true, frame: f, score: score(f)))
    }
}
