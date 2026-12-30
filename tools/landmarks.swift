// Face points in a picture, from Apple's Vision: swift tools/landmarks.swift <image> -> JSON {name: [[x, y]...]}, pixels, y down.
import AppKit
import Vision

let img = NSImage(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
let req = VNDetectFaceLandmarksRequest()
try VNImageRequestHandler(cgImage: img).perform([req])
guard let m = req.results?.first?.landmarks else { fputs("no face\n", stderr); exit(1) }
let size = CGSize(width: img.width, height: img.height)
let parts: [(String, VNFaceLandmarkRegion2D?)] = [("contour", m.faceContour), ("eyeL", m.leftEye), ("eyeR", m.rightEye), ("browL", m.leftEyebrow), ("browR", m.rightEyebrow),
    ("nose", m.nose), ("crest", m.noseCrest), ("outer", m.outerLips), ("inner", m.innerLips), ("pupilL", m.leftPupil), ("pupilR", m.rightPupil)]
var out: [String: [[Double]]] = [:]
for (name, region) in parts { out[name] = region?.pointsInImage(imageSize: size).map { [Double($0.x), Double(size.height - $0.y)] } ?? [] }
print(String(data: try JSONSerialization.data(withJSONObject: out, options: .sortedKeys), encoding: .utf8)!)
