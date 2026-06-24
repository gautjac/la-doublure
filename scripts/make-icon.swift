#!/usr/bin/env swift

// Generates La Doublure's app icon: a charcoal squircle holding a warm film-amber
// speech bubble whose "tail" doubles as the hinge of a film clapperboard. The diagonal
// clapper stripes read as a slate; the rounded bubble reads as "a voice". Together:
// "re-voice the clip." The whole concept of the app in one glyph.
//
// Run from the project root: `swift scripts/make-icon.swift`
// Writes icon-1024.png into LaDoublure/Resources/Assets.xcassets/AppIcon.appiconset.

import AppKit
import CoreGraphics
import Foundation

// MARK: - Palette (matches Theme.swift)

let charTop = CGColor(srgbRed: 0.106, green: 0.102, blue: 0.094, alpha: 1)  // warm charcoal
let charBot = CGColor(srgbRed: 0.043, green: 0.043, blue: 0.039, alpha: 1)  // near-black
let amber   = CGColor(srgbRed: 0.949, green: 0.659, blue: 0.235, alpha: 1)  // #F2A83C
let amberHi = CGColor(srgbRed: 0.984, green: 0.792, blue: 0.451, alpha: 1)  // lighter amber
let cream   = CGColor(srgbRed: 0.965, green: 0.945, blue: 0.906, alpha: 1)  // cream

func renderIcon(pixelSize: Int) -> Data {
    let size = CGFloat(pixelSize)
    let rect = CGRect(x: 0, y: 0, width: size, height: size)
    let cs = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil, width: pixelSize, height: pixelSize,
        bitsPerComponent: 8, bytesPerRow: 0, space: cs,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { fatalError("CGContext init failed") }

    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    // Background squircle.
    let corner = size * 0.2237
    let bg = CGPath(roundedRect: rect, cornerWidth: corner, cornerHeight: corner, transform: nil)
    ctx.saveGState()
    ctx.addPath(bg); ctx.clip()
    ctx.setFillColor(charBot); ctx.fill(rect)
    if let grad = CGGradient(colorsSpace: cs, colors: [charTop, charBot] as CFArray, locations: [0, 1]) {
        ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: size), end: CGPoint(x: 0, y: 0), options: [])
    }

    // Speech bubble — a rounded rect with a tail at lower-left.
    let bubbleRect = CGRect(x: size * 0.20, y: size * 0.34, width: size * 0.60, height: size * 0.40)
    let bubbleCorner = size * 0.10
    let bubble = CGMutablePath()
    bubble.addRoundedRect(in: bubbleRect, cornerWidth: bubbleCorner, cornerHeight: bubbleCorner)
    // Tail.
    let tail = CGMutablePath()
    tail.move(to: CGPoint(x: bubbleRect.minX + size * 0.10, y: bubbleRect.minY + size * 0.02))
    tail.addLine(to: CGPoint(x: bubbleRect.minX + size * 0.04, y: bubbleRect.minY - size * 0.10))
    tail.addLine(to: CGPoint(x: bubbleRect.minX + size * 0.22, y: bubbleRect.minY + size * 0.02))
    tail.closeSubpath()

    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: size * 0.05, color: amber.copy(alpha: 0.45))
    ctx.addPath(bubble); ctx.addPath(tail)
    if let grad = CGGradient(colorsSpace: cs, colors: [amberHi, amber] as CFArray, locations: [0, 1]) {
        ctx.addPath(bubble); ctx.addPath(tail); ctx.clip()
        ctx.drawLinearGradient(grad,
                               start: CGPoint(x: 0, y: bubbleRect.maxY),
                               end: CGPoint(x: 0, y: bubbleRect.minY),
                               options: [])
    }
    ctx.restoreGState()

    // Clapper slate — a dark band across the top of the bubble with diagonal stripes,
    // reading as both the clapper sticks and a film slate.
    ctx.saveGState()
    ctx.addPath(bubble); ctx.clip()
    let slateRect = CGRect(x: bubbleRect.minX, y: bubbleRect.maxY - size * 0.13,
                           width: bubbleRect.width, height: size * 0.13)
    ctx.setFillColor(charTop); ctx.fill(slateRect)
    // Diagonal stripes.
    ctx.setFillColor(cream)
    let stripeW = size * 0.055
    var x = bubbleRect.minX - size * 0.15
    while x < bubbleRect.maxX {
        let stripe = CGMutablePath()
        stripe.move(to: CGPoint(x: x, y: slateRect.minY))
        stripe.addLine(to: CGPoint(x: x + stripeW, y: slateRect.minY))
        stripe.addLine(to: CGPoint(x: x + stripeW + size * 0.05, y: slateRect.maxY))
        stripe.addLine(to: CGPoint(x: x + size * 0.05, y: slateRect.maxY))
        stripe.closeSubpath()
        ctx.addPath(stripe); ctx.fillPath()
        x += stripeW * 2
    }
    ctx.restoreGState()

    // VU bars inside the bubble — three rounded amber-on-charcoal bars suggesting "voice".
    let barColor = charTop
    let barAreaY = bubbleRect.minY + size * 0.045
    let barH: [CGFloat] = [0.085, 0.135, 0.10]
    let barW = size * 0.055
    let gap = size * 0.035
    let totalW = barW * 3 + gap * 2
    var bx = bubbleRect.midX - totalW / 2
    for h in barH {
        let bh = size * h
        let r = CGRect(x: bx, y: barAreaY, width: barW, height: bh)
        let p = CGPath(roundedRect: r, cornerWidth: barW / 2, cornerHeight: barW / 2, transform: nil)
        ctx.setFillColor(barColor); ctx.addPath(p); ctx.fillPath()
        bx += barW + gap
    }

    ctx.restoreGState()  // un-clip background squircle

    guard let cg = ctx.makeImage() else { fatalError("makeImage failed") }
    let rep = NSBitmapImageRep(cgImage: cg)
    guard let png = rep.representation(using: .png, properties: [:]) else { fatalError("PNG encode failed") }
    return png
}

// MARK: - Write

let scriptURL = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
let projectRoot = scriptURL.deletingLastPathComponent()
let outDir = projectRoot
    .appendingPathComponent("LaDoublure/Resources/Assets.xcassets/AppIcon.appiconset")
try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
let outURL = outDir.appendingPathComponent("icon-1024.png")
let data = renderIcon(pixelSize: 1024)
try data.write(to: outURL)
print("Wrote \(outURL.path) (\(data.count) bytes)")
