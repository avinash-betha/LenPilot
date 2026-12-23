import XCTest
@testable import PhotographyCore

final class AdvancedFeaturesTests: XCTestCase {
    func referenceFrame(x: Double) throws -> FrameAnalysis {
        let metrics = try XCTUnwrap(ImageMathematics.measure(luma:[Float](repeating:0.45,count:400),width:20,height:20))
        return FrameAnalysis(timestamp:0,scene:SceneClassification(mode:.portrait,confidence:0.9),subjects:[SubjectObservation(kind:.person,region:Region(x:x,y:0.3,width:0.2,height:0.4),confidence:0.9)],measurements:metrics,stability:StabilityMetrics(score:1),width:300,height:400)
    }
    func testReferenceTargetOverridesOrdinaryComposition() throws {
        let frame = try referenceFrame(x:0.1)
        let reference = ReferencePhotoTemplate(subject:frame.primary?.region,landmarks:[:],lighting:0.45,palette:[],aspect:0.75)
        var engine = PhotographyDecisionEngine()
        let guidance = engine.decide(frame,style:.centered,reference:reference)
        XCTAssertNotEqual(guidance.type,.left); XCTAssertNotEqual(guidance.type,.right)
        let quality = PhotoQualityEngine.evaluate(frame,style:.centered,compositionTarget:reference.subject?.center)
        XCTAssertEqual(try XCTUnwrap(quality.metrics.first { $0.name == "Composition" }).value,1,accuracy:0.0001)
    }
    func testIncompatibleReferenceAspectAbstainsFromFramingScore() throws {
        let frame = try referenceFrame(x:0.4)
        let reference = ReferencePhotoTemplate(subject:frame.primary?.region,landmarks:[:],lighting:0.45,palette:[],aspect:16/9)
        XCTAssertFalse(ReferencePhotographyEngine.compatibleAspect(reference,frame:frame))
        XCTAssertNil(ReferencePhotographyEngine.similarity(reference,frame:frame,mode:.framing))
    }
    func testCropKeepsAllConfidentSubjectsAndAbstainsForUnknowns() throws {
        let a = SubjectObservation(kind:.person,region:Region(x:0.2,y:0.2,width:0.2,height:0.6),confidence:0.9)
        let b = SubjectObservation(kind:.person,region:Region(x:0.6,y:0.3,width:0.2,height:0.5),confidence:0.9)
        let crop = try XCTUnwrap(CropSuggestionEngine.suggest(subjects:[a,b]))
        XCTAssertTrue(crop.contains(a.region.center)); XCTAssertGreaterThanOrEqual(crop.x+crop.width,b.region.x+b.region.width)
        var unknown = b; unknown.confidence = 0.2
        XCTAssertNil(CropSuggestionEngine.suggest(subjects:[a,unknown])); XCTAssertNil(CropSuggestionEngine.suggest(subjects:[]))
    }
    func testHoughFindsRealVerticalLine() throws {
        var pixels = [Float](repeating:0,count:10000)
        for y in 0..<100 { for x in 29...32 { pixels[y*100+x] = 1 } }
        let result = try XCTUnwrap(SceneGeometryAnalyzer.analyze(luma:pixels,width:100,height:100,subject:nil))
        XCTAssertTrue(result.lines.contains { abs($0.start.x-$0.end.x) < 0.05 && $0.length > 0.8 })
        XCTAssertEqual(try XCTUnwrap(result.verticalTilt),0,accuracy:0.1)
    }
    func testUniformImageDoesNotInventLines() throws {
        let result = try XCTUnwrap(SceneGeometryAnalyzer.analyze(luma:[Float](repeating:0.5,count:10000),width:100,height:100,subject:nil))
        XCTAssertTrue(result.lines.isEmpty); XCTAssertNil(result.convergence); XCTAssertEqual(result.framingEvidence,0)
    }
    func testInvalidGeometryPixelsRejected() { XCTAssertNil(SceneGeometryAnalyzer.analyze(luma:[.nan],width:100,height:100,subject:nil)) }
    func testGroupOverlapNeedsCorrection() {
        let a = SubjectObservation(kind:.person,region:Region(x:0.2,y:0.2,width:0.4,height:0.6),confidence:0.9)
        let b = SubjectObservation(kind:.person,region:Region(x:0.3,y:0.2,width:0.4,height:0.6),confidence:0.9)
        XCTAssertNotNil(SceneGeometryAnalyzer.groupCorrection([a,b]))
        XCTAssertNil(SceneGeometryAnalyzer.groupCorrection([a]))
    }
    func person(smile: Bool = true, eyes: Bool = true) -> SubjectObservation {
        var s = SubjectObservation(kind:.face,region:Region(x:0.2,y:0.2,width:0.2,height:0.2),confidence:0.9)
        s.expression = FaceExpression(smiling:smile,eyesOpen:eyes,confidence:0.8); return s
    }
    func testSmileRequiresContinuousConfirmationAndResetsOnBlink() {
        var gate = ExpressionConfirmation()
        XCTAssertFalse(gate.update(subjects:[person()],trigger:.smile,now:0))
        XCTAssertFalse(gate.update(subjects:[person(eyes:false)],trigger:.smile,now:0.5))
        XCTAssertFalse(gate.update(subjects:[person()],trigger:.smile,now:0.8))
        XCTAssertTrue(gate.update(subjects:[person()],trigger:.smile,now:1.6))
        XCTAssertFalse(gate.update(subjects:[person(smile:false)],trigger:.smile,now:1.7))
    }
    func testUnknownExpressionsCannotArmCapture() {
        var gate = ExpressionConfirmation(), p = person(); p.expression = nil
        XCTAssertFalse(gate.update(subjects:[p],trigger:.smile,now:10)); XCTAssertFalse(gate.update(subjects:[],trigger:.smile,now:11))
    }
    func testGroupRequiresEveryPersonsOpenEyes() {
        var gate = ExpressionConfirmation()
        XCTAssertFalse(gate.update(subjects:[person()],trigger:.groupReady,now:0))
        XCTAssertFalse(gate.update(subjects:[person(),person(eyes:false)],trigger:.groupReady,now:1))
        XCTAssertFalse(gate.update(subjects:[person(),person()],trigger:.groupReady,now:2))
        XCTAssertTrue(gate.update(subjects:[person(),person()],trigger:.groupReady,now:2.8))
    }
    func pose(x: Double = 0, reliable: Bool = true) -> SpatialPose {
        SpatialPose(position:Vector3(x:x,y:0,z:0),right:Vector3(x:1,y:0,z:0),up:Vector3(x:0,y:1,z:0),backward:Vector3(x:0,y:0,z:1),reliable:reliable)
    }
    func testSpatialDirectionsRespectCameraBasis() {
        XCTAssertEqual(pose().guidance(toward:pose(x:1)),"Move right toward the saved position")
        XCTAssertEqual(pose().guidance(toward:pose(x:-1)),"Move left toward the saved position")
        XCTAssertEqual(pose().guidance(toward:pose(x:0.05)),"Position and orientation match the observed viewpoint")
        XCTAssertNil(pose(reliable:false).guidance(toward:pose(x:1)))
    }
    func testDepthCoordinateRotation() {
        let p = Point(x:0.2,y:0.3)
        XCTAssertEqual(PreviewGeometry.uprightFromSensor(p,clockwiseDegrees:90),Point(x:0.7,y:0.2))
        XCTAssertEqual(PreviewGeometry.uprightFromSensor(p,clockwiseDegrees:270),Point(x:0.3,y:0.8))
    }
    func testExposureNormalizationReconstructsKnownRadiance() throws {
        func srgb(_ x: Double) -> Double { x <= 0.0031308 ? 12.92*x : 1.055*pow(x,1/2.4)-0.055 }
        let value = try XCTUnwrap(RadiometricBlend.combine(samples:[srgb(0.1),srgb(0.2),srgb(0.4)],exposureEV:[-1,0,1]))
        XCTAssertEqual(value,0.2,accuracy:0.00001)
        XCTAssertNil(RadiometricBlend.combine(samples:[0,1],exposureEV:[-1,1]))
        XCTAssertNil(RadiometricBlend.combine(samples:[.nan],exposureEV:[0]))
    }
    func testOlderEditsRetainValuesWhenNewFieldsAreAdded() throws {
        let data = Data("{\"exposure\":1.2,\"profile\":\"warm\"}".utf8)
        let edit = try decodePreservingDefaults(PhotoAdjustment.self,data:data,defaults:PhotoAdjustment())
        XCTAssertEqual(edit.exposure,1.2); XCTAssertEqual(edit.profile,.warm); XCTAssertTrue(edit.useNativeDepth)
    }
    func testCreativeValidationRejectsDuplicateUnsafeAndUnknownPlans() {
        let valid = PhotoshootDirector.plan(.travel)
        XCTAssertTrue(CreativePlanValidation.valid(valid))
        XCTAssertFalse(CreativePlanValidation.valid([valid[0],valid[0],valid[0]]))
        XCTAssertFalse(CreativePlanValidation.safeText("Climb onto a cliff for the photograph"))
        XCTAssertFalse(CreativePlanValidation.safeText("https://example.com/upload"))
    }
}
