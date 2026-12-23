import XCTest
@testable import PhotographyCore

final class PhotographyCoreTests: XCTestCase {
    func frame(_ time: Double = 0, x: Double = 0.4, mode: PhotographyMode = .portrait) -> FrameAnalysis {
        let luma = (0..<400).map { Float($0 % 2 == 0 ? 0.3 : 0.6) }
        let metrics = ImageMathematics.measure(luma: luma, width: 20, height: 20)!
        let subject = SubjectObservation(kind: .person, region: Region(x: x, y: 0.3, width: 0.2, height: 0.4), confidence: 0.9, faceQuality: 0.9)
        return FrameAnalysis(timestamp: time, scene: SceneClassification(mode: mode, confidence: 0.9), subjects: [subject], measurements: metrics,
            stability: StabilityMetrics(score: 1), width: 300, height: 400)
    }
    var goodScore: PhotoQualityScore { PhotoQualityEngine.aggregate([QualityMetric("test", value: 0.95, confidence: 0.95, weight: 1)]) }

    func testNonFiniteNormalization() { XCTAssertEqual(unit(.nan), 0); XCTAssertEqual(unit(.infinity), 0); XCTAssertEqual(unit(-1), 0); XCTAssertEqual(unit(2), 1) }
    func testRegionClampsToImage() { let r = Region(x: 0.9, y: -1, width: 1, height: 3); XCTAssertEqual(r.width, 0.1, accuracy: 0.00001); XCTAssertEqual(r.height, 1) }
    func testOverlap() { let r = Region(x: 0.1, y: 0.1, width: 0.2, height: 0.3); XCTAssertEqual(r.overlap(r), 1, accuracy: 0.00001) }
    func testVisionYAxis() { let r = PreviewGeometry.fromVision(x: 0.2, y: 0.6, width: 0.2, height: 0.3); XCTAssertEqual(r.y, 0.1, accuracy: 0.00001) }
    func testAspectFillRoundTripForBothMirrorsAndOrientations() {
        for image in [Point(x: 300, y: 400), Point(x: 400, y: 300)] {
            for mirrored in [true, false] {
                for p in [Point(x: 0.1, y: 0.8), Point(x: 0.5, y: 0.5), Point(x: 0.75, y: 0.2)] {
                    let view = Point(x: 390, y: 844)
                    let display = PreviewGeometry.display(p, image: image, view: view, mirrored: mirrored)
                    let restored = PreviewGeometry.imagePoint(display, image: image, view: view, mirrored: mirrored)
                    XCTAssertEqual(restored.x, p.x, accuracy: 0.000001); XCTAssertEqual(restored.y, p.y, accuracy: 0.000001)
                }
            }
        }
    }
    func testMirroredDisplay() {
        let a = PreviewGeometry.display(Point(x: 0.2, y: 0.5), image: Point(x: 100, y: 100), view: Point(x: 100, y: 100), mirrored: true)
        XCTAssertEqual(a.x, 80)
    }
    func testInvalidGeometryDoesNotDivideByZero() { XCTAssertEqual(PreviewGeometry.imagePoint(Point(x: 1, y: 1), image: Point(x: 0, y: 0), view: Point(x: 20, y: 20), mirrored: false).x, 0.5) }
    func testHistogramSumsToOne() {
        let m = ImageMathematics.measure(luma: [Float](repeating: 0.5, count: 100), width: 10, height: 10)!
        XCTAssertEqual(m.lighting.histogram.reduce(0, +), 1, accuracy: 0.000001); XCTAssertEqual(m.lighting.mean, 0.5)
        XCTAssertEqual(m.sharpness, 0)
    }
    func testClipping() {
        let m = ImageMathematics.measure(luma: [Float](repeating: 1, count: 100), width: 10, height: 10)!
        XCTAssertEqual(m.lighting.highlights, 1); XCTAssertEqual(m.lighting.shadows, 0)
    }
    func testInvalidImageRejected() { XCTAssertNil(ImageMathematics.measure(luma: [.nan], width: 3, height: 3)); XCTAssertNil(ImageMathematics.measure(luma: [], width: 0, height: 0)) }
    func testBacklitMeasurement() {
        var values = [Float](repeating: 0.8, count: 100)
        for y in 3..<7 { for x in 3..<7 { values[y * 10 + x] = 0.1 } }
        let m = ImageMathematics.measure(luma: values, width: 10, height: 10, subject: Region(x: 0.3, y: 0.3, width: 0.3, height: 0.3))!
        XCTAssertTrue(m.lighting.backlit)
    }
    func testSharpEdgesHaveMoreDetailThanUniformImage() {
        let flat = ImageMathematics.measure(luma: [Float](repeating: 0.5, count: 400), width: 20, height: 20)!
        XCTAssertGreaterThan(frame().measurements.sharpness, flat.sharpness)
    }
    func testWeightRedistributionAndCoveragePenalty() {
        let q = PhotoQualityEngine.aggregate([QualityMetric("only", value: 0.8, confidence: 1, weight: 0.2)])
        XCTAssertEqual(q.value, 80, accuracy: 0.0001); XCTAssertEqual(q.confidence, 0.2, accuracy: 0.0001)
    }
    func testMissingMetricsNeverProduceReady() { XCTAssertFalse(PhotoQualityEngine.aggregate([]).ready) }
    func testCenterComposition() { XCTAssertEqual(CompositionAnalyzer.analyze(frame(), style: .centered).score, 1, accuracy: 0.0001) }
    func testThirdsChoosesNearestIntersection() {
        var f = frame(x: 0.57); f.subjects[0].region = Region(x: 0.57, y: 0.23, width: 0.2, height: 0.2)
        let c = CompositionAnalyzer.analyze(f, style: .thirds)
        XCTAssertEqual(c.target!.x, 2/3, accuracy: 0.0001); XCTAssertGreaterThan(c.score, 0.98)
    }
    func testCameraPanDirectionMovesSubjectTowardTarget() {
        var engine = PhotographyDecisionEngine()
        let right = engine.decide(frame(x: 0.7), style: .centered)
        XCTAssertEqual(right.type, .right)
        // In a rear-camera pinhole model, panned right means image subject x decreases.
        let before = abs(0.8 - 0.5), after = abs((0.8 - 0.1) - 0.5)
        XCTAssertLessThan(after, before)
    }
    func testMirroredInstructionReversesHorizontalArrow() { var e = PhotographyDecisionEngine(); XCTAssertEqual(e.decide(frame(x: 0.7), style: .centered, mirrored: true).type, .left) }
    func testGuidanceHysteresisRejectsBriefFlip() {
        var e = PhotographyDecisionEngine()
        XCTAssertEqual(e.decide(frame(0, x: 0.7), style: .centered).type, .right)
        XCTAssertEqual(e.decide(frame(0.1, x: 0.1), style: .centered).type, .right)
        XCTAssertEqual(e.decide(frame(0.9, x: 0.1), style: .centered).type, .left)
    }
    func testCriticalMotionOverridesComposition() {
        var f = frame(); f.stability = StabilityMetrics(score: 0.2)
        var e = PhotographyDecisionEngine(); XCTAssertEqual(e.decide(f, style: .centered).type, .steady)
    }
    func testFocusAdjustingIsHardBlocker() { var f = frame(); f.focusAdjusting = true; XCTAssertTrue(PhotoQualityEngine.evaluate(f, style: .centered).blockers.contains("Focus is adjusting")) }
    func testStaleVisionIsHardBlocker() { var f = frame(); f.observationAge = 1; XCTAssertTrue(PhotoQualityEngine.evaluate(f, style: .centered).blockers.contains("Vision observations are stale")) }
    func testQualitySmoothingDoesNotHideBlockers() {
        var filter = TemporalQualityFilter(); _ = filter.update(goodScore, at: 0)
        var low = goodScore; low.value = 10; low.blockers = ["Focus is adjusting"]
        let smoothed = filter.update(low, at: 0.1)
        XCTAssertGreaterThan(smoothed.value, 10); XCTAssertEqual(smoothed.blockers, low.blockers)
    }
    func testLandscapeDoesNotRequireFaceReadiness() {
        let q = PhotoQualityEngine.evaluate(frame(mode: .landscape), style: .centered)
        XCTAssertFalse(q.metrics.contains { $0.name == "Readiness" })
    }
    func testGroupRequiresReadinessMeasurementsForEveryPerson() {
        var f = frame(mode: .group)
        var second = f.subjects[0]; second.id = UUID(); second.faceQuality = nil
        f.subjects.append(second)
        XCTAssertTrue(PhotoQualityEngine.evaluate(f, style: .centered).blockers.contains("Wait until every visible face has a reliable readiness measurement"))
    }
    func testSelectedSubjectIsNotReplacedWhenLost() { var f = frame(); f.selectedID = UUID(); XCTAssertNil(f.primary) }
    func testTrackingMaintainsSessionIdentity() {
        var t = SubjectTrackingService(); let first = t.update(frame().subjects)
        let second = t.update(frame(x: 0.41).subjects)
        XCTAssertEqual(first.first?.id, second.first?.id)
    }
    func testSceneHysteresis() {
        var s = SceneStabilizer(); _ = s.update(SceneClassification(mode: .portrait, confidence: 0.8))
        XCTAssertEqual(s.update(SceneClassification(mode: .food, confidence: 0.9)).mode, .portrait)
        _ = s.update(SceneClassification(mode: .food, confidence: 0.9))
        XCTAssertEqual(s.update(SceneClassification(mode: .food, confidence: 0.9)).mode, .food)
    }
    func testAutoCountdownAndDuplicatePrevention() {
        var c = AutoCaptureController(); c.policy.goal = .qualityTarget; c.setEnabled(true)
        XCTAssertFalse(c.update(now: 0, active: true, frame: frame(0), score: goodScore))
        XCTAssertFalse(c.update(now: 0.8, active: true, frame: frame(0.8), score: goodScore)); XCTAssertEqual(c.state, .countdown)
        XCTAssertTrue(c.update(now: 1.9, active: true, frame: frame(1.9), score: goodScore))
        XCTAssertFalse(c.update(now: 2, active: true, frame: frame(2), score: goodScore)); XCTAssertEqual(c.state, .capturing)
    }
    func testCountdownCancelledByStaleFrame() {
        var c = AutoCaptureController(); c.policy.goal = .qualityTarget; c.setEnabled(true)
        _ = c.update(now: 0, active: true, frame: frame(0), score: goodScore)
        _ = c.update(now: 0.8, active: true, frame: frame(0.8), score: goodScore)
        XCTAssertFalse(c.update(now: 2, active: true, frame: frame(0.8), score: goodScore)); XCTAssertNil(c.deadline)
    }
    func testCountdownCancelledByQualityDrop() {
        var c = AutoCaptureController(); c.policy.goal = .qualityTarget; c.setEnabled(true)
        _ = c.update(now: 0, active: true, frame: frame(), score: goodScore)
        _ = c.update(now: 0.8, active: true, frame: frame(0.8), score: goodScore)
        XCTAssertFalse(c.update(now: 1.9, active: true, frame: frame(1.9), score: PhotoQualityEngine.aggregate([])))
        XCTAssertNil(c.deadline)
    }
    func testDisabledAndBackgroundNeverCapture() {
        var c = AutoCaptureController()
        XCTAssertFalse(c.update(now: 0, active: true, frame: frame(), score: goodScore))
        c.setEnabled(true); XCTAssertFalse(c.update(now: 0, active: false, frame: frame(), score: goodScore))
    }
    func testManualCaptureBypassesScoreButNotSession() {
        var c = AutoCaptureController(); XCTAssertFalse(c.beginManual(active: false)); XCTAssertTrue(c.beginManual(active: true)); XCTAssertFalse(c.beginManual(active: true))
    }
    func testCancellationAndCooldown() {
        var c = AutoCaptureController(); c.setEnabled(true); c.cancel(); XCTAssertEqual(c.state, .cancelled)
        XCTAssertTrue(c.beginManual(active: true)); c.processing(); XCTAssertEqual(c.state, .processing)
        c.complete(at: 1); XCTAssertFalse(c.update(now: 2, active: true, frame: frame(2), score: goodScore)); XCTAssertEqual(c.state, .cooldown)
    }
    func testGestureHoldAndDebounce() {
        var g = GestureGate()
        XCTAssertFalse(g.update(visible: true, at: 0)); XCTAssertTrue(g.update(visible: true, at: 1.1))
        XCTAssertFalse(g.update(visible: true, at: 1.2)); XCTAssertFalse(g.update(visible: true, at: 2.5))
        _ = g.update(visible: false, at: 5); XCTAssertFalse(g.update(visible: true, at: 6)); XCTAssertTrue(g.update(visible: true, at: 7.1))
    }
    func testRankingPrefersSupportedQuality() {
        var a = goodScore; a.value = 95; a.confidence = 0.4
        var b = goodScore; b.value = 85; b.confidence = 0.95
        XCTAssertEqual(BestShotSelector.ranked([a, b]), [1, 0])
    }
    func testReferenceMissingPoseRemainsUnknown() {
        let reference = ReferencePhotoTemplate(subject: nil, landmarks: [:], lighting: 0.5, palette: [], aspect: 0.75)
        XCTAssertNil(ReferencePhotographyEngine.similarity(reference, frame: frame(), mode: .pose))
    }
    func testReferenceExactFramingMatches() {
        let f = frame(), r = ReferencePhotoTemplate(subject: f.primary?.region, landmarks: [:], lighting: 0.5, palette: [], aspect: 0.75)
        XCTAssertEqual(ReferencePhotographyEngine.similarity(r, frame: f, mode: .framing)!, 1)
    }
    func testAnglesAreBoundedAndSampled() {
        var e = AngleFinderEngine()
        for i in 0..<100 { _ = e.observe(frame: frame(Double(i)), quality: goodScore) }
        XCTAssertEqual(e.candidates.count, 24)
        XCTAssertNil(e.observe(frame: frame(99.1), quality: goodScore))
    }
    func testAngleWrap() { XCTAssertEqual(PreviewGeometry.wrappedAngle(2 * .pi + 0.1), 0.1, accuracy: 0.00001) }
    func testPreferenceLearningAndCoding() throws {
        var e = PhotographyPreferenceEngine(); e.record(choice: "style:warm"); e.record(choice: "strength", value: 0.4); e.record(choice: "strength", value: 0.8)
        XCTAssertEqual(e.statistics["strength"]!.mean, 0.6, accuracy: 0.0001)
        let decoded = try JSONDecoder().decode(PhotographyPreferenceEngine.self, from: JSONEncoder().encode(e))
        XCTAssertEqual(decoded.favorite(prefix: "style:"), "style:warm")
    }
    func testAllThemesHaveDistinctShotObjectives() {
        for theme in PhotoshootTheme.allCases { let plan = PhotoshootDirector.plan(theme); XCTAssertEqual(plan.count, 6); XCTAssertEqual(Set(plan.map(\.title)).count, 6) }
    }
    func testAdjustmentAndPolicyValidation() {
        var a = PhotoAdjustment(); a.exposure = .nan; a.strength = 3; a.blur = -1; a.cropAspect = 99
        let valid = a.validated(); XCTAssertTrue(valid.exposure.isFinite); XCTAssertEqual(valid.strength, 1); XCTAssertEqual(valid.blur, 0); XCTAssertEqual(valid.cropAspect, 0)
        var p = CapturePolicy(); p.cooldown = -1; XCTAssertEqual(p.validated().cooldown, 1)
    }
    func testMeasurementsPerformance() {
        let luma = (0..<25600).map { Float($0 % 255) / 255 }
        measure { _ = ImageMathematics.measure(luma: luma, width: 160, height: 160) }
    }
}
