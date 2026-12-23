import AVFoundation
import CoreImage
import ImageIO
import Vision
import PhotographyCore

enum NativeDepthMask {
    static func foreground(original: URL, image: CIImage) throws -> CIImage? {
        guard let source = CGImageSourceCreateWithURL(original as CFURL,nil) else { return nil }
        let dictionary = CGImageSourceCopyAuxiliaryDataInfoAtIndex(source,0,kCGImageAuxiliaryDataTypeDepth)
            ?? CGImageSourceCopyAuxiliaryDataInfoAtIndex(source,0,kCGImageAuxiliaryDataTypeDisparity)
        guard let dictionary = dictionary as? [AnyHashable:Any] else { return nil }
        let raw = try AVDepthData(fromDictionaryRepresentation:dictionary)
        guard raw.depthDataAccuracy == .absolute, raw.depthDataQuality == .high else { return nil }
        let properties = CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [String:Any]
        let orientation = CGImagePropertyOrientation(rawValue:(properties?[kCGImagePropertyOrientation as String] as? NSNumber)?.uint32Value ?? 1) ?? .up
        let depth = raw.applyingExifOrientation(orientation).converting(toDepthDataType:kCVPixelFormatType_DepthFloat32)
        let scale = min(1,1200/max(image.extent.width,image.extent.height))
        let observations = try VisionAnalysis.analyze(image.transformed(by:CGAffineTransform(scaleX:scale,y:scale)),classify:false,hands:false)
        guard let subject = observations.subjects.max(by: { $0.region.area < $1.region.area }), subject.confidence > 0.75 else { return nil }
        let metrics = DepthIntelligenceService.measure(depth,subject:subject.region)
        guard let focus = metrics.subjectMeters, let background = metrics.backgroundMeters, background > focus + 0.25 else { return nil }
        let map = CIImage(cvPixelBuffer:depth.depthDataMap,options:[.colorSpace:NSNull()])
        guard abs(map.extent.width/map.extent.height - image.extent.width/image.extent.height) < 0.03 else { return nil }
        let ramp = max(0.2,min(1.5,(background-focus)*0.5)), slope = -1/ramp, bias = (focus+ramp)/ramp
        let vector = CIVector(x:slope,y:0,z:0,w:0)
        return map.applyingFilter("CIColorMatrix",parameters:["inputRVector":vector,"inputGVector":vector,"inputBVector":vector,"inputBiasVector":CIVector(x:bias,y:bias,z:bias,w:0)])
            .applyingFilter("CIColorClamp",parameters:["inputMinComponents":CIVector(x:0,y:0,z:0,w:1),"inputMaxComponents":CIVector(x:1,y:1,z:1,w:1)])
            .transformed(by:CGAffineTransform(scaleX:image.extent.width/map.extent.width,y:image.extent.height/map.extent.height))
    }
}
