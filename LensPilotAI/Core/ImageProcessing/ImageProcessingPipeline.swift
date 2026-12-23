import CoreImage
import CoreImage.CIFilterBuiltins
import ImageIO
import Metal
import UniformTypeIdentifiers
import Vision
import PhotographyCore

enum ProcessingError: LocalizedError {
    case unreadable, render, encoding
    var errorDescription: String? {
        switch self { case .unreadable: return "The original image could not be decoded."
        case .render: return "The image could not be rendered. Try a smaller crop or simpler edits."
        case .encoding: return "The photograph could not be written. Your original is preserved." }
    }
}

actor ImageProcessingPipeline {
    func suggestCrop(original: URL) throws -> Region? {
        guard let image = CIImage(contentsOf:original,options:[.applyOrientationProperty:true]) else { throw ProcessingError.unreadable }
        let observation = try VisionAnalysis.analyze(scaled(image,maximum:1200),hands:false)
        return CropSuggestionEngine.suggest(subjects:observation.subjects)
    }
    func featurePrint(url: URL) throws -> FeaturePrintHandle? {
        guard let image = CIImage(contentsOf:url,options:[.applyOrientationProperty:true]) else { throw ProcessingError.unreadable }
        return try FeaturePrintHandle.make(image:scaled(image,maximum:1000))
    }
    private let pixels = PixelMeasurements()
    private var context: CIContext { pixels.context }
    private let space = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()

    func score(url: URL, mode: PhotographyMode, style: CompositionStyle) async throws -> PhotoQualityScore {
        guard let image = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]) else { throw ProcessingError.unreadable }
        let thumbnail = scaled(image, maximum: 1200)
        let vision = try VisionAnalysis.analyze(thumbnail, classify: true, hands: false)
        guard let metrics = pixels.measure(thumbnail, subject: vision.subjects.first?.region) else { throw ProcessingError.render }
        // Capture-time motion is not inferred from a still; omit it rather than awarding perfect stability.
        let frame = FrameAnalysis(timestamp: 0, scene: SceneClassification(mode: mode, confidence: vision.scene.confidence),
            subjects: vision.subjects, measurements: metrics, horizon: vision.horizon, width: Int(image.extent.width), height: Int(image.extent.height))
        var result = PhotoQualityEngine.evaluate(frame, style: style)
        result.blockers.removeAll { $0 == "Stability measurement unavailable" }
        // A native aesthetics observation supplements measured signals only after capture.
        if mode != .document, let observation = try? await CalculateImageAestheticsScoresRequest().perform(on: thumbnail) {
            let metric = QualityMetric("Aesthetics", value: (Double(observation.overallScore) + 1) / 2, confidence: 0.75, weight: 0.1)
            result = PhotoQualityEngine.aggregate(result.metrics + [metric], expectedWeight: result.metrics.reduce(0) { $0 + $1.weight } + 0.1, blockers: result.blockers)
        }
        return result
    }
    func reference(url: URL) throws -> ReferencePhotoTemplate {
        guard let image = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]) else { throw ProcessingError.unreadable }
        let thumbnail = scaled(image, maximum: 1200), v = try VisionAnalysis.analyze(thumbnail, hands: false)
        let primary = v.subjects.max { $0.region.area < $1.region.area }
        guard let m = pixels.measure(thumbnail, subject: primary?.region) else { throw ProcessingError.render }
        return ReferencePhotoTemplate(subject: primary?.region, landmarks: primary?.landmarks ?? [:], lighting: m.lighting.mean,
            palette: [m.red, m.green, m.blue], aspect: image.extent.width / image.extent.height)
    }
    func thumbnail(original: URL, output: URL, maximum: CGFloat = 600) throws {
        guard let image = CIImage(contentsOf: original, options: [.applyOrientationProperty: true]) else { throw ProcessingError.unreadable }
        try encode(scaled(image, maximum: maximum), to: output, heif: false, properties: [:], quality: 0.9)
    }
    func render(original: URL, adjustment: PhotoAdjustment, output: URL, preview: Bool = false,
                baseOverride: URL? = nil, heif: Bool = false) throws {
        try Task.checkCancellation()
        let source: CIImage
        if adjustment.developRAW {
            let rawURL = original.deletingLastPathComponent().appendingPathComponent("original.dng")
            guard let decoder = CIRAWFilter(imageURL: rawURL) else { throw CameraError.capture("This RAW file cannot be developed by the installed on-device decoder. Turn RAW development off to edit the processed companion.") }
            if decoder.isLensCorrectionSupported { decoder.isLensCorrectionEnabled = true }
            if preview { decoder.scaleFactor = Float(min(1, 1600 / max(decoder.nativeSize.width, decoder.nativeSize.height))) }
            guard let rawImage = decoder.outputImage else { throw ProcessingError.unreadable }
            source = rawImage
        } else {
            guard let decoded = CIImage(contentsOf: baseOverride ?? original, options: [.applyOrientationProperty: true]) else { throw ProcessingError.unreadable }
            source = decoded
        }
        let image = preview ? scaled(source, maximum: 1600) : source
        let a = adjustment.validated()
        let filtered = try apply(image, adjustment: a, original: original)
        try Task.checkCancellation()
        var properties = source.properties
        properties[kCGImagePropertyOrientation as String] = 1
        properties.removeValue(forKey: kCGImagePropertyPixelWidth as String)
        properties.removeValue(forKey: kCGImagePropertyPixelHeight as String)
        // Location is never requested or introduced. If present in an imported source, strip GPS on derivative.
        properties.removeValue(forKey: kCGImagePropertyGPSDictionary as String)
        try encode(filtered, to: output, heif: heif, properties: properties)
    }
    private func apply(_ source: CIImage, adjustment a: PhotoAdjustment, original: URL) throws -> CIImage {
        var image = source
        let extent = source.extent
        let s = a.strength
        let portrait = a.profile == .portrait
        let exposure: Double = a.profile == .night ? 0.18 * s : 0
        image = image.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: a.exposure + exposure])
        image = image.applyingFilter("CIHighlightShadowAdjust", parameters: ["inputHighlightAmount": max(0.3, a.highlights - 0.18 * s), "inputShadowAmount": min(1, a.shadows + 0.12 * s)])
        let saturation: Double = a.profile == .vibrant || a.profile == .food || a.profile == .landscape ? 0.15 * s : 0
        image = image.applyingFilter("CIColorControls", parameters: [kCIInputContrastKey: a.contrast + (a.profile == .cinematic ? 0.12 : 0.04) * s,
            kCIInputSaturationKey: a.profile == .monochrome ? a.saturation * (1 - s) : portrait ? min(1.8 - 0.65 * s, a.saturation + saturation) : a.saturation + saturation])
        let warm = a.profile == .warm || a.profile == .food ? 600 * s : a.profile == .cool ? -600 * s : 0
        image = image.applyingFilter("CITemperatureAndTint", parameters: ["inputNeutral": CIVector(x: CGFloat(a.temperature + warm), y: CGFloat(a.tint)),
            "inputTargetNeutral": CIVector(x: 6500, y: 0)])
        image = image.applyingFilter("CIVibrance", parameters: ["inputAmount": (portrait ? 0.08 : 0.15) * s])
        image = image.applyingFilter("CINoiseReduction", parameters: ["inputNoiseLevel": (a.profile == .night ? 0.025 : 0.008) * s, "inputSharpness": 0.15 * s])
        // Luminance sharpening avoids large color halos; intentionally conservative.
        image = image.applyingFilter("CISharpenLuminance", parameters: [kCIInputSharpnessKey: a.sharpness * s, "inputRadius": 1.2])
        if a.profile == .cinematic || a.profile == .professional {
            image = image.applyingFilter("CIToneCurve", parameters: ["inputPoint0": CIVector(x: 0, y: a.profile == .cinematic ? 0.025 * s : 0),
                "inputPoint1": CIVector(x: 0.25, y: 0.25 - 0.025 * s), "inputPoint2": CIVector(x: 0.5, y: 0.5),
                "inputPoint3": CIVector(x: 0.75, y: 0.75 + 0.025 * s), "inputPoint4": CIVector(x: 1, y: 1)])
        }
        if a.blur > 0 {
            let segmentation = VNGeneratePersonSegmentationRequest(); segmentation.qualityLevel = .accurate
            segmentation.outputPixelFormat = kCVPixelFormatType_OneComponent8
            try VNImageRequestHandler(ciImage: scaled(source, maximum: 1600), orientation: .up, options: [:]).perform([segmentation])
            guard let buffer = segmentation.results?.first?.pixelBuffer else { throw CameraError.capture("No reliable person mask is available. Reduce background blur to zero.") }
            let small = CIImage(cvPixelBuffer: buffer)
            var mask = small.transformed(by: CGAffineTransform(scaleX: extent.width / small.extent.width, y: extent.height / small.extent.height))
                .transformed(by: CGAffineTransform(translationX: extent.minX, y: extent.minY))
                .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: max(0.5, extent.width / 3000)])
            if a.useNativeDepth, let native = try? NativeDepthMask.foreground(original:original,image:source) {
                mask = mask.applyingFilter("CIMaximumCompositing",parameters:[kCIInputBackgroundImageKey:native]).cropped(to:extent)
            }
            let blurred = image.clampedToExtent().applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: a.blur * extent.width / 1500]).cropped(to: extent)
            image = image.applyingFilter("CIBlendWithMask", parameters: [kCIInputBackgroundImageKey: blurred, kCIInputMaskImageKey: mask])
        }
        if a.profile == .cinematic { image = image.applyingFilter("CIVignette", parameters: [kCIInputIntensityKey: 0.25 * s, kCIInputRadiusKey: extent.width * 0.65]) }
        image = image.cropped(to: extent)
        if a.correctDocumentPerspective {
            let request = VNDetectRectanglesRequest(); request.maximumObservations = 1; request.minimumConfidence = 0.85
            request.minimumAspectRatio = 0.3; request.minimumSize = 0.2
            try VNImageRequestHandler(ciImage: scaled(source, maximum: 1200), options: [:]).perform([request])
            guard let rect = request.results?.first else { throw CameraError.capture("No confident document boundary was found. Turn document perspective correction off to continue.") }
            func vector(_ p: CGPoint) -> CIVector { CIVector(x: extent.minX + p.x * extent.width, y: extent.minY + p.y * extent.height) }
            image = image.applyingFilter("CIPerspectiveCorrection", parameters: ["inputTopLeft": vector(rect.topLeft), "inputTopRight": vector(rect.topRight),
                "inputBottomLeft": vector(rect.bottomLeft), "inputBottomRight": vector(rect.bottomRight)])
        }
        if abs(a.straighten) > 0.0001 {
            let extent = image.extent
            let center = CGPoint(x: extent.midX, y: extent.midY)
            let t = CGAffineTransform(translationX: center.x, y: center.y).rotated(by: a.straighten).translatedBy(x: -center.x, y: -center.y)
            let factor = 1 / (abs(cos(a.straighten)) + max(extent.width / extent.height, extent.height / extent.width) * abs(sin(a.straighten)))
            image = image.transformed(by: t).cropped(to: CGRect(x: center.x - extent.width * factor / 2, y: center.y - extent.height * factor / 2,
                width: extent.width * factor, height: extent.height * factor))
        }
        if let crop = a.cropRegion {
            let e = image.extent
            image = image.cropped(to:CGRect(x:e.minX+crop.x*e.width,y:e.minY+(1-crop.y-crop.height)*e.height,width:crop.width*e.width,height:crop.height*e.height))
        }
        if a.cropAspect > 0 {
            let e = image.extent, target = CGFloat(a.cropAspect)
            let w = min(e.width, e.height * target), h = min(e.height, e.width / target)
            image = image.cropped(to: CGRect(x: e.midX - w / 2, y: e.midY - h / 2, width: w, height: h))
        }
        return image.transformed(by: CGAffineTransform(translationX: -image.extent.minX, y: -image.extent.minY))
    }
    private func scaled(_ image: CIImage, maximum: CGFloat) -> CIImage {
        let scale = min(1, maximum / max(image.extent.width, image.extent.height))
        return image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
    }
    private func encode(_ image: CIImage, to url: URL, heif: Bool, properties: [String: Any], quality: Double = 0.98) throws {
        guard let cg = context.createCGImage(image, from: image.extent, format: .RGBA8, colorSpace: space) else { throw ProcessingError.render }
        let staging = url.deletingLastPathComponent().appendingPathComponent(UUID().uuidString + ".render")
        defer { try? FileManager.default.removeItem(at: staging) }
        guard let destination = CGImageDestinationCreateWithURL(staging as CFURL, (heif ? UTType.heic.identifier : UTType.jpeg.identifier) as CFString, 1, nil) else { throw ProcessingError.encoding }
        var props = properties
        props[kCGImagePropertyOrientation as String] = 1
        props[kCGImagePropertyPixelWidth as String] = cg.width
        props[kCGImagePropertyPixelHeight as String] = cg.height
        props.removeValue(forKey: kCGImagePropertyGPSDictionary as String)
        if var tiff = props[kCGImagePropertyTIFFDictionary as String] as? [String: Any] {
            tiff[kCGImagePropertyTIFFOrientation as String] = 1; props[kCGImagePropertyTIFFDictionary as String] = tiff
        }
        if var exif = props[kCGImagePropertyExifDictionary as String] as? [String: Any] {
            exif[kCGImagePropertyExifPixelXDimension as String] = cg.width
            exif[kCGImagePropertyExifPixelYDimension as String] = cg.height
            props[kCGImagePropertyExifDictionary as String] = exif
        }
        props[kCGImageDestinationLossyCompressionQuality as String] = quality
        CGImageDestinationAddImage(destination, cg, props as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw ProcessingError.encoding }
        if FileManager.default.fileExists(atPath: url.path) { _ = try FileManager.default.replaceItemAt(url, withItemAt: staging) }
        else { try FileManager.default.moveItem(at: staging, to: url) }
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: url.path)
    }

    /// Conservative registered merge. Rejects motion / large transforms and retains a single-image fallback.
    func merge(urls: [URL], output: URL, exposureBracket: Bool) throws -> Bool {
        guard urls.count >= 3, urls.count <= 5 else { return false }
        let center = urls.count / 2
        guard let base = CIImage(contentsOf: urls[center], options: [.applyOrientationProperty: true]) else { return false }
        var aligned: [CIImage] = []
        var weightImages: [CIImage] = []
        var sampleMeans: [Double] = [], relativeEV: [Double] = []
        func exposure(_ image: CIImage) -> Double? {
            guard let exif = image.properties[kCGImagePropertyExifDictionary as String] as? [String:Any],
                  let duration = (exif[kCGImagePropertyExifExposureTime as String] as? NSNumber)?.doubleValue,
                  let iso = (exif[kCGImagePropertyExifISOSpeedRatings as String] as? [NSNumber])?.first?.doubleValue,
                  duration > 0,iso > 0 else { return nil }
            return duration*iso
        }
        let baseExposure = exposure(base)
        for url in urls {
            try Task.checkCancellation()
            guard let image = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]), image.extent == base.extent else { return false }
            let smallBase = scaled(base, maximum: 800), small = scaled(image, maximum: 800)
            let request = VNTranslationalImageRegistrationRequest(targetedCIImage: smallBase, options: [:])
            try VNImageRequestHandler(ciImage: small, options: [:]).perform([request])
            guard let observation = request.results?.first else { return false }
            let transform = observation.alignmentTransform
            guard abs(transform.tx) < 8, abs(transform.ty) < 8 else { return false }
            let scale = base.extent.width / small.extent.width
            let registered = image.transformed(by: CGAffineTransform(translationX: transform.tx * scale, y: transform.ty * scale)).composited(over:base).cropped(to: base.extent)
            var normalized = registered
            sampleMeans.append(pixels.measure(registered,subject:nil)?.lighting.mean ?? 0)
            var currentEV = 0.0
            if exposureBracket {
                guard let baseExposure, let actualExposure = exposure(image) else { return false }
                let ev = bounded(log2(baseExposure/actualExposure),-4...4)
                currentEV = -ev
                normalized = registered.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: ev])
            }
            relativeEV.append(currentEV)
            // Compare normalized low-resolution images, not just global histograms, to reject ghosting.
            let difference = normalized.applyingFilter("CIDifferenceBlendMode", parameters: [kCIInputBackgroundImageKey: base])
            guard let residual = pixels.measure(difference, subject: nil), residual.lighting.mean < 0.045 else { return false }
            aligned.append(normalized)
            let luma = registered.applyingFilter("CIColorMatrix",parameters:["inputRVector":CIVector(x:0.2126,y:0.7152,z:0.0722,w:0),"inputGVector":CIVector(x:0.2126,y:0.7152,z:0.0722,w:0),"inputBVector":CIVector(x:0.2126,y:0.7152,z:0.0722,w:0)])
            let coefficients = CIVector(x:0,y:4,z:-4,w:0)
            weightImages.append(luma.applyingFilter("CIColorPolynomial",parameters:["inputRedCoefficients":coefficients,"inputGreenCoefficients":coefficients,"inputBlueCoefficients":coefficients])
                .applyingFilter("CIColorClamp",parameters:["inputMinComponents":CIVector(x:0.01,y:0.01,z:0.01,w:1),"inputMaxComponents":CIVector(x:1,y:1,z:1,w:1)]))
        }
        guard let first = aligned.first, let firstWeight = weightImages.first,
              RadiometricBlend.combine(samples:sampleMeans,exposureEV:relativeEV) != nil else { return false }
        var sum = first.applyingFilter("CIMultiplyBlendMode",parameters:[kCIInputBackgroundImageKey:firstWeight])
        var weightSum = firstWeight
        for index in 1..<aligned.count {
            let weighted = aligned[index].applyingFilter("CIMultiplyBlendMode",parameters:[kCIInputBackgroundImageKey:weightImages[index]])
            sum = weighted.applyingFilter("CIAdditionCompositing",parameters:[kCIInputBackgroundImageKey:sum])
            weightSum = weightImages[index].applyingFilter("CIAdditionCompositing",parameters:[kCIInputBackgroundImageKey:weightSum])
        }
        let result = weightSum.applyingFilter("CIDivideBlendMode",parameters:[kCIInputBackgroundImageKey:sum])
            .applyingFilter("CIHighlightShadowAdjust",parameters:["inputHighlightAmount":0.8,"inputShadowAmount":0.05])
        try encode(result.cropped(to: base.extent), to: output, heif: false, properties: base.properties)
        return true
    }
}
