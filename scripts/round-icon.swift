// SPDX-License-Identifier: GPL-3.0-or-later
// Prepare the icon from the original portrait without redrawing the artwork.
import Foundation
import CoreGraphics
import ImageIO

func fail(_ message: String) -> Never {
    fputs(message + "\n", stderr)
    exit(1)
}

guard CommandLine.arguments.count == 3 else {
    fail("Usage: round-icon INPUT.png OUTPUT.png")
}
let inputURL = URL(fileURLWithPath: CommandLine.arguments[1]).standardizedFileURL
let outputURL = URL(fileURLWithPath: CommandLine.arguments[2]).standardizedFileURL
guard inputURL != outputURL else { fail("Use a separate output file to preserve the source.") }
guard let source = CGImageSourceCreateWithURL(inputURL as CFURL, nil),
      let original = CGImageSourceCreateImageAtIndex(source, 0, nil),
      original.width == original.height else { fail("Input must be a square image.") }

let size = 1024
let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
guard let context = CGContext(data: nil, width: size, height: size,
                              bitsPerComponent: 8, bytesPerRow: size * 4,
                              space: colorSpace, bitmapInfo: bitmapInfo) else {
    fail("Could not create the icon canvas.")
}
let canvas = CGRect(x: 0, y: 0, width: size, height: size)
let tile = canvas.insetBy(dx: 64, dy: 64)
// Leave room for the entire head inside the rounded corners.
let portrait = canvas.insetBy(dx: 112, dy: 112)
context.clear(canvas)
context.setAllowsAntialiasing(true)
context.setShouldAntialias(true)
context.addPath(CGPath(roundedRect: tile, cornerWidth: tile.width * 0.20,
                      cornerHeight: tile.height * 0.20, transform: nil))
context.clip()
context.setFillColor(CGColor(gray: 1, alpha: 1))
context.fill(tile)
context.interpolationQuality = .high
context.draw(original, in: portrait)

guard let image = context.makeImage(),
      let destination = CGImageDestinationCreateWithURL(outputURL as CFURL, "public.png" as CFString, 1, nil) else {
    fail("Could not create the output PNG.")
}
CGImageDestinationAddImage(destination, image, nil)
guard CGImageDestinationFinalize(destination) else { fail("Could not write the output PNG.") }
print("Icon: \(outputURL.path)")
