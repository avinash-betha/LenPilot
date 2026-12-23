import XCTest
import CoreImage
import SwiftData
import SwiftUI
import PhotographyCore
@testable import LensPilotAI

final class AppleIntegrationTests: XCTestCase {
    @MainActor func testDirectSettingsBindingsWriteAndPersist() throws {
        let suiteName = "LensPilot.SettingsBindings." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let object = AppSettings(defaults: defaults)
        @Bindable var settings = object
        $settings.values.voice.wrappedValue = true
        $settings.values.language.wrappedValue = "te"
        $settings.values.capturePolicy.threshold.wrappedValue = 92
        $settings.values.format.wrappedValue = .jpeg
        let restored = AppSettings(defaults: defaults)
        XCTAssertTrue(restored.values.voice)
        XCTAssertEqual(restored.values.language, "te")
        XCTAssertEqual(restored.values.capturePolicy.threshold, 92)
        XCTAssertEqual(restored.values.format, .jpeg)
    }
    func fixture(_ name: String) throws -> URL {
        try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "png"))
    }
    func testCoreImageMeasurementOfAnnotatedClippingFixture() throws {
        let image = try XCTUnwrap(CIImage(contentsOf: fixture("highlight-clipping")))
        let m = try XCTUnwrap(PixelMeasurements().measure(image, subject: nil))
        XCTAssertGreaterThan(m.lighting.highlights, 0.99)
    }
    func testNativeFeaturePrintDistanceOfSameImage() throws {
        let image = try XCTUnwrap(CIImage(contentsOf:fixture("sharp-checkerboard")))
        let handle = try XCTUnwrap(FeaturePrintHandle.make(image:image))
        XCTAssertEqual(try XCTUnwrap(handle.distance(to:image)),0,accuracy:0.0001)
    }
    func testRegisteredFusionPreservesStaticImageBrightness() async throws {
        let original = try fixture("sharp-checkerboard")
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:directory) }
        let output = directory.appendingPathComponent("merged.jpg")
        let accepted = try await ImageProcessingPipeline().merge(urls:[original,original,original],output:output,exposureBracket:false)
        XCTAssertTrue(accepted)
        let pixels = PixelMeasurements()
        let before = try XCTUnwrap(pixels.measure(XCTUnwrap(CIImage(contentsOf:original)),subject:nil))
        let after = try XCTUnwrap(pixels.measure(XCTUnwrap(CIImage(contentsOf:output)),subject:nil))
        XCTAssertEqual(before.lighting.mean,after.lighting.mean,accuracy:0.08)
    }
    func testSharpnessRelativeToUniformFixture() throws {
        let p = PixelMeasurements()
        let sharp = try XCTUnwrap(CIImage(contentsOf: fixture("sharp-checkerboard")))
        let flat = try XCTUnwrap(CIImage(contentsOf: fixture("flat-midgray")))
        XCTAssertGreaterThan(try XCTUnwrap(p.measure(sharp, subject: nil)).sharpness, try XCTUnwrap(p.measure(flat, subject: nil)).sharpness)
    }
    func testCoreImageYAxisMatchesTopLeftSubjectRegions() throws {
        let black = CIImage(color: .black).cropped(to: CGRect(x: 0, y: 0, width: 100, height: 100))
        let whiteTop = CIImage(color: .white).cropped(to: CGRect(x: 0, y: 50, width: 100, height: 50)).composited(over: black)
        let metrics = try XCTUnwrap(PixelMeasurements().measure(whiteTop, subject: Region(x: 0.1, y: 0.1, width: 0.8, height: 0.3)))
        XCTAssertGreaterThan(try XCTUnwrap(metrics.lighting.subjectMean), 0.95)
    }
    func testNonDestructiveRenderingAndOutputDimensions() async throws {
        let original = try fixture("sharp-checkerboard")
        let before = try Data(contentsOf: original)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("edited.jpg")
        var a = PhotoAdjustment(); a.profile = .warm; a.exposure = 0.2
        try await ImageProcessingPipeline().render(original: original, adjustment: a, output: url)
        XCTAssertEqual(try Data(contentsOf: original), before)
        let image = try XCTUnwrap(CIImage(contentsOf: url))
        XCTAssertEqual(image.extent.width, 160); XCTAssertEqual(image.extent.height, 160)
    }
    @MainActor func testSwiftDataRoundTripAndPreferenceReset() throws {
        let schema = Schema([CaptureRecord.self, PreferenceRecord.self, ShootRecord.self])
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)])
        let model = CameraViewModel(context: container.mainContext, settings: AppSettings(defaults: UserDefaults(suiteName: UUID().uuidString)!))
        container.mainContext.insert(PreferenceRecord(data: try JSONEncoder().encode(PhotographyPreferenceEngine())))
        try container.mainContext.save()
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<PreferenceRecord>()), 1)
        try model.resetPreferences()
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<PreferenceRecord>()), 0)
    }
    func testStoragePreservesRawAndOriginalBytes() async throws {
        let bytes = try Data(contentsOf: fixture("flat-midgray"))
        let store = CaptureFileStore()
        let staged = try await store.stage(PhotoPayload(processed: bytes, processedExtension: "png", raw: Data([1,2,3]), metadata: [:]))
        XCTAssertEqual(try Data(contentsOf: staged.original), bytes)
        XCTAssertEqual(try Data(contentsOf: CapturePaths.directory(staged.id).appendingPathComponent("original.dng")), Data([1,2,3]))
        try await store.remove(staged.id)
    }
    func testLowResolutionAnalysisPerformance() throws {
        let image = try XCTUnwrap(CIImage(contentsOf: fixture("sharp-checkerboard")))
        let pixels = PixelMeasurements()
        measure { _ = pixels.measure(image, subject: nil) }
    }
}
