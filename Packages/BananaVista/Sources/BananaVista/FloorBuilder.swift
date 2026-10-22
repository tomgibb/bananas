import AppKit
import SceneKit

struct VistaFloorStyle: Equatable {
    var seed: UInt64
    var colorA: NSColor
    var colorB: NSColor

    static func == (lhs: VistaFloorStyle, rhs: VistaFloorStyle) -> Bool {
        let la = VistaPalette.components(lhs.colorA)
        let lb = VistaPalette.components(lhs.colorB)
        let ra = VistaPalette.components(rhs.colorA)
        let rb = VistaPalette.components(rhs.colorB)
        return lhs.seed == rhs.seed
            && la == ra
            && lb == rb
    }
}

enum FloorBuilder {
    static func makeFloor(kind: VistaFloorKind, style: VistaFloorStyle) -> SCNNode {
        let root = SCNNode()
        root.name = "floorRoot"
        let a = style.colorA
        // style.colorB is sky Bottom — do not paint the floor with it.

        // Floor accents follow sky Top (a) only.
        switch kind {
        case .neonGrid:
            root.addChildNode(plane(size: 42, y: 0, material: neonPerspective(
                bg: NSColor(calibratedRed: 0.03, green: 0.01, blue: 0.1, alpha: 1),
                line: a,
                accent: a.blended(withFraction: 0.35, of: .white) ?? a,
                seed: style.seed
            )))
        case .vapor:
            root.addChildNode(plane(size: 42, y: 0, material: neonPerspective(
                bg: darkMix(a, amount: 0.85),
                line: a,
                accent: a.blended(withFraction: 0.4, of: .white) ?? a,
                seed: style.seed
            )))
            root.addChildNode(plane(size: 42, y: 0.02, material: sunStripeMaterial(tint: a)))
        case .sunset:
            root.addChildNode(plane(size: 40, y: 0, material: sunsetBandMaterial(
                top: a,
                bottom: a.blended(withFraction: 0.45, of: .black) ?? a
            )))
        case .pool:
            root.addChildNode(plane(size: 28, y: 0, material: deckTileMaterial()))
            root.addChildNode(plane(size: 22, y: -0.15, material: poolTileMaterial(tint: a)))
            root.addChildNode(plane(size: 22, y: 0.05, material: waterMaterial(a.withAlphaComponent(0.38))))
        case .checker:
            let dark = a.blended(withFraction: 0.45, of: .black) ?? a
            root.addChildNode(plane(size: 28, y: 0, material: checkerMaterial(a: a, b: dark)))
        case .mirror:
            root.addChildNode(plane(size: 30, y: 0, material: mirrorMaterial()))
        case .chrome:
            root.addChildNode(plane(size: 30, y: 0, material: chromeFloorMaterial(emission: a)))
        case .acid:
            let dark = a.blended(withFraction: 0.35, of: .black) ?? a
            root.addChildNode(plane(size: 40, y: 0, material: acidSplatMaterial(seed: style.seed, a: a, b: dark)))
        case .lagoon:
            root.addChildNode(plane(size: 32, y: 0, material: lagoonSandMaterial(tint: a)))
            root.addChildNode(plane(size: 28, y: 0.08, material: waterMaterial(a.withAlphaComponent(0.42))))
        case .sand:
            root.addChildNode(plane(size: 30, y: 0, material: duneMaterial(tint: a)))
        case .concrete:
            root.addChildNode(plane(size: 30, y: 0, material: marbleSlabMaterial(vein: a)))
        case .void:
            let core = a.blended(withFraction: 0.5, of: .black) ?? a
            root.addChildNode(plane(size: 36, y: 0, material: voidRingsMaterial(ring: a, core: core)))
        case .math:
            let topOnly = VistaFloorStyle(seed: style.seed, colorA: a, colorB: a)
            root.addChildNode(plane(size: 40, y: 0, material: mathLineMaterial(style: topOnly)))
            root.addChildNode(plane(size: 40, y: 0.03, material: mathOverlayLines(style: topOnly)))
        }
        return root
    }

    private static func darkMix(_ c: NSColor, amount: CGFloat) -> NSColor {
        c.blended(withFraction: amount, of: .black) ?? c
    }

    private static func plane(size: CGFloat, y: Float, material: SCNMaterial) -> SCNNode {
        let geo = SCNPlane(width: size, height: size)
        geo.firstMaterial = material
        let node = SCNNode(geometry: geo)
        node.eulerAngles.x = -.pi / 2
        node.position.y = CGFloat(y)
        node.name = "ground"
        return node
    }

    // MARK: - Materials

    /// Fake perspective grid + seed-driven Fourier strokes.
    private static func neonPerspective(bg: NSColor, line: NSColor, accent: NSColor, seed: UInt64) -> SCNMaterial {
        let w = 256
        let h = 256
        let img = NSImage(size: NSSize(width: w, height: h))
        img.lockFocus()
        bg.setFill()
        NSRect(x: 0, y: 0, width: w, height: h).fill()

        NSGradient(colors: [
            accent.withAlphaComponent(0),
            accent.withAlphaComponent(0.55),
            accent.withAlphaComponent(0),
        ])?.draw(in: NSRect(x: 0, y: CGFloat(h) * 0.72, width: CGFloat(w), height: CGFloat(h) * 0.12), angle: 0)

        let wf = CGFloat(w)
        let hf = CGFloat(h)
        line.setStroke()
        for i in -12...12 {
            let t = CGFloat(i) / 12
            let path = NSBezierPath()
            path.lineWidth = i == 0 ? 2.2 : 1.1
            path.move(to: NSPoint(x: wf * 0.5 + t * wf * 0.55, y: 0))
            path.line(to: NSPoint(x: wf * 0.5 + t * wf * 0.08, y: hf))
            path.stroke()
        }
        for i in 0..<18 {
            let v = pow(CGFloat(i) / 17, 1.55)
            let y = v * hf
            let path = NSBezierPath()
            path.lineWidth = 1
            path.move(to: NSPoint(x: 0, y: y))
            path.line(to: NSPoint(x: wf, y: y))
            path.stroke()
        }
        strokeFourierLines(in: NSSize(width: w, height: h), seed: seed, color: accent.withAlphaComponent(0.55))
        img.unlockFocus()
        return textured(img, tiles: 1, emission: line.withAlphaComponent(0.4), shininess: 0.85)
    }

    private static func sunStripeMaterial(tint: NSColor) -> SCNMaterial {
        let w = 128
        let h = 128
        let img = NSImage(size: NSSize(width: w, height: h))
        img.lockFocus()
        NSColor.clear.setFill()
        NSRect(x: 0, y: 0, width: w, height: h).fill()
        (tint.withAlphaComponent(0.35)).setFill()
        for i in 0..<7 {
            let y = CGFloat(h) * 0.55 + CGFloat(i) * 8
            NSRect(x: 0, y: y, width: CGFloat(w), height: 3).fill()
        }
        img.unlockFocus()
        let m = SCNMaterial()
        m.diffuse.contents = img
        m.transparent.contents = img
        m.transparency = 0.55
        m.lightingModel = .constant
        m.writesToDepthBuffer = false
        return m
    }

    private static func sunsetBandMaterial(top: NSColor, bottom: NSColor) -> SCNMaterial {
        let w = 256
        let h = 256
        let img = NSImage(size: NSSize(width: w, height: h))
        img.lockFocus()
        NSGradient(colorsAndLocations:
            (top.blended(withFraction: 0.6, of: .black) ?? top, 0),
            (top, 0.35),
            (bottom, 0.55),
            (bottom.blended(withFraction: 0.3, of: .white) ?? bottom, 0.72),
            (top.blended(withFraction: 0.5, of: .black) ?? top, 1)
        )?.draw(in: NSRect(x: 0, y: 0, width: w, height: h), angle: 90)
        // Soft checker overlay
        NSColor(calibratedWhite: 0, alpha: 0.12).setFill()
        let cell = 16
        for y in stride(from: 0, to: h, by: cell) {
            for x in stride(from: 0, to: w, by: cell) where ((x / cell) + (y / cell)) % 2 == 0 {
                NSRect(x: x, y: y, width: cell, height: cell).fill()
            }
        }
        img.unlockFocus()
        return textured(img, tiles: 1, emission: NSColor(calibratedRed: 1, green: 0.4, blue: 0.2, alpha: 0.2), shininess: 0.5)
    }

    private static func deckTileMaterial() -> SCNMaterial {
        let size = 64
        let img = NSImage(size: NSSize(width: size, height: size))
        img.lockFocus()
        NSColor(calibratedRed: 0.82, green: 0.86, blue: 0.88, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: size, height: size).fill()
        NSColor(calibratedRed: 0.45, green: 0.5, blue: 0.55, alpha: 1).setStroke()
        let path = NSBezierPath()
        path.lineWidth = 2
        path.move(to: .zero)
        path.line(to: NSPoint(x: size, y: 0))
        path.move(to: .zero)
        path.line(to: NSPoint(x: 0, y: size))
        path.stroke()
        NSColor(calibratedWhite: 1, alpha: 0.25).setFill()
        NSRect(x: 2, y: size / 2, width: size - 4, height: 1).fill()
        img.unlockFocus()
        return textured(img, tiles: 14, emission: nil, shininess: 0.35)
    }

    private static func poolTileMaterial(tint: NSColor = NSColor(calibratedRed: 0.45, green: 0.88, blue: 0.95, alpha: 1)) -> SCNMaterial {
        let size = 64
        let img = NSImage(size: NSSize(width: size, height: size))
        img.lockFocus()
        tint.setFill()
        NSRect(x: 0, y: 0, width: size, height: size).fill()
        NSColor(calibratedWhite: 1, alpha: 0.35).setFill()
        NSRect(x: 4, y: size / 2 + 4, width: size / 2, height: size / 3).fill()
        (tint.blended(withFraction: 0.55, of: .black) ?? .black).setStroke()
        let path = NSBezierPath()
        path.lineWidth = 2.5
        path.move(to: .zero)
        path.line(to: NSPoint(x: size, y: 0))
        path.move(to: .zero)
        path.line(to: NSPoint(x: 0, y: size))
        path.stroke()
        img.unlockFocus()
        return textured(img, tiles: 16, emission: tint.withAlphaComponent(0.15), shininess: 0.75)
    }

    private static func checkerMaterial(a: NSColor, b: NSColor) -> SCNMaterial {
        let size = 32
        let img = NSImage(size: NSSize(width: size, height: size))
        img.lockFocus()
        let half = size / 2
        a.setFill(); NSRect(x: 0, y: 0, width: half, height: half).fill()
        b.setFill(); NSRect(x: half, y: 0, width: half, height: half).fill()
        b.setFill(); NSRect(x: 0, y: half, width: half, height: half).fill()
        a.setFill(); NSRect(x: half, y: half, width: half, height: half).fill()
        img.unlockFocus()
        return textured(img, tiles: 10, emission: a.withAlphaComponent(0.12), shininess: 0.45)
    }

    private static func acidSplatMaterial(seed: UInt64, a: NSColor, b: NSColor) -> SCNMaterial {
        let w = 256
        let h = 256
        let img = NSImage(size: NSSize(width: w, height: h))
        img.lockFocus()
        darkMix(a, amount: 0.9).setFill()
        NSRect(x: 0, y: 0, width: w, height: h).fill()
        var rng = VistaRNG(seed: seed == 0 ? 0xAC1D_F100 : seed)
        for i in 0..<40 {
            let c = (i % 2 == 0 ? a : b).withAlphaComponent(CGFloat(rng.next(0.35, 0.85)))
            c.setFill()
            let r = CGFloat(rng.next(8, 48))
            let x = CGFloat(rng.next(0, Float(w)))
            let y = CGFloat(rng.next(0, Float(h)))
            NSBezierPath(ovalIn: NSRect(x: x - r, y: y - r, width: r * 2, height: r * 2)).fill()
        }
        b.withAlphaComponent(0.7).setStroke()
        let grid = NSBezierPath()
        grid.lineWidth = 1
        for i in stride(from: 0, through: w, by: 32) {
            grid.move(to: NSPoint(x: i, y: 0)); grid.line(to: NSPoint(x: i, y: h))
            grid.move(to: NSPoint(x: 0, y: i)); grid.line(to: NSPoint(x: w, y: i))
        }
        grid.stroke()
        strokeFourierLines(in: NSSize(width: w, height: h), seed: seed &+ 17, color: a.withAlphaComponent(0.65))
        img.unlockFocus()
        return textured(img, tiles: 2, emission: a.withAlphaComponent(0.35), shininess: 0.6)
    }

    private static func lagoonSandMaterial(tint: NSColor) -> SCNMaterial {
        let w = 128
        let h = 128
        let img = NSImage(size: NSSize(width: w, height: h))
        img.lockFocus()
        NSGradient(
            starting: tint.blended(withFraction: 0.45, of: .black) ?? tint,
            ending: tint.blended(withFraction: 0.35, of: .white) ?? tint
        )?.draw(in: NSRect(x: 0, y: 0, width: w, height: h), angle: 90)
        var rng = VistaRNG(seed: 0x5A11D)
        NSColor(calibratedWhite: 1, alpha: 0.08).setFill()
        for _ in 0..<200 {
            let x = CGFloat(rng.next(0, Float(w)))
            let y = CGFloat(rng.next(0, Float(h)))
            NSRect(x: x, y: y, width: 1.5, height: 1.5).fill()
        }
        img.unlockFocus()
        return textured(img, tiles: 4, emission: nil, shininess: 0.25)
    }

    private static func duneMaterial(tint: NSColor) -> SCNMaterial {
        let w = 256
        let h = 256
        let img = NSImage(size: NSSize(width: w, height: h))
        img.lockFocus()
        let base = tint
        for y in 0..<h {
            for x in 0..<w {
                let u = Float(x) / Float(w)
                let v = Float(y) / Float(h)
                let rip = sin(u * 18 + sin(v * 7) * 2) * 0.5 + 0.5
                let shade = CGFloat(0.55 + rip * 0.35)
                (base.blended(withFraction: 1 - shade, of: .black) ?? base).setFill()
                NSRect(x: x, y: y, width: 1, height: 1).fill()
            }
        }
        img.unlockFocus()
        return textured(img, tiles: 3, emission: nil, shininess: 0.08)
    }

    private static func marbleSlabMaterial(vein: NSColor) -> SCNMaterial {
        marbleWithSeed(0x4D41524C, vein: vein)
    }

    private static func marbleWithSeed(_ seed: UInt64, vein: NSColor) -> SCNMaterial {
        let w = 256
        let h = 256
        let img = NSImage(size: NSSize(width: w, height: h))
        img.lockFocus()
        NSColor(calibratedRed: 0.86, green: 0.84, blue: 0.82, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: w, height: h).fill()
        var rng = VistaRNG(seed: seed)
        for _ in 0..<18 {
            let c = vein.withAlphaComponent(CGFloat(rng.next(0.25, 0.55)))
            c.setStroke()
            let path = NSBezierPath()
            path.lineWidth = CGFloat(rng.next(1.5, 4))
            var x = CGFloat(rng.next(0, Float(w)))
            var y = CGFloat(rng.next(0, Float(h)))
            path.move(to: NSPoint(x: x, y: y))
            for _ in 0..<8 {
                x += CGFloat(rng.next(-40, 40))
                y += CGFloat(rng.next(10, 50))
                path.line(to: NSPoint(x: x, y: y))
            }
            path.stroke()
        }
        NSColor(calibratedWhite: 0.55, alpha: 0.35).setStroke()
        let g = NSBezierPath()
        g.lineWidth = 3
        g.move(to: NSPoint(x: w / 2, y: 0)); g.line(to: NSPoint(x: w / 2, y: h))
        g.move(to: NSPoint(x: 0, y: h / 2)); g.line(to: NSPoint(x: w, y: h / 2))
        g.stroke()
        img.unlockFocus()
        return textured(img, tiles: 2, emission: nil, shininess: 0.7)
    }

    private static func voidRingsMaterial(ring: NSColor, core: NSColor) -> SCNMaterial {
        let w = 256
        let h = 256
        let img = NSImage(size: NSSize(width: w, height: h))
        img.lockFocus()
        NSColor(calibratedRed: 0.02, green: 0.02, blue: 0.05, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: w, height: h).fill()
        let cx = CGFloat(w) / 2
        let cy = CGFloat(h) / 2
        for i in 1...14 {
            let r = CGFloat(i) * 9
            ring.withAlphaComponent(0.15 + CGFloat(i % 3) * 0.05).setStroke()
            let path = NSBezierPath(ovalIn: NSRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
            path.lineWidth = 1.2
            path.stroke()
        }
        core.withAlphaComponent(0.7).setFill()
        NSBezierPath(ovalIn: NSRect(x: cx - 3, y: cy - 3, width: 6, height: 6)).fill()
        strokeFourierLines(in: NSSize(width: w, height: h), seed: 0xF01D_A11, color: ring.withAlphaComponent(0.4))
        img.unlockFocus()
        return textured(img, tiles: 1, emission: ring.withAlphaComponent(0.35), shininess: 0.9)
    }

    /// Fourier interference floor — vibe colors + seed.
    private static func mathLineMaterial(style: VistaFloorStyle) -> SCNMaterial {
        let w = 256
        let h = 256
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: w * 4, bitsPerPixel: 32
        ), let data = rep.bitmapData else {
            return textured(NSImage(size: NSSize(width: w, height: h)), tiles: 1, emission: nil, shininess: 0.4)
        }

        var rng = VistaRNG(seed: style.seed == 0 ? 1 : style.seed)
        struct Harmonic { var fx: Float; var fy: Float; var amp: Float; var phase: Float }
        var harmonics: [Harmonic] = []
        let count = Int(rng.next(5, 11))
        for _ in 0..<count {
            harmonics.append(Harmonic(
                fx: rng.next(-9, 9),
                fy: rng.next(-9, 9),
                amp: rng.next(0.35, 1.1),
                phase: rng.next(0, Float.pi * 2)
            ))
        }
        let ca = VistaPalette.components(style.colorA)
        let cb = VistaPalette.components(style.colorB)
        let ar = Float(ca.0)
        let ag = Float(ca.1)
        let ab = Float(ca.2)
        let br = Float(cb.0)
        let bg = Float(cb.1)
        let bb = Float(cb.2)

        for y in 0..<h {
            for x in 0..<w {
                let u = Float(x) / Float(w)
                let v = Float(y) / Float(h)
                var field: Float = 0
                for harm in harmonics {
                    let arg = harm.fx * u * Float.pi * 2 + harm.fy * v * Float.pi * 2 + harm.phase
                    field += harm.amp * sin(arg)
                }
                field /= Float(max(1, harmonics.count))
                let t = max(Float(0), min(Float(1), field * 0.5 + 0.5))
                let band = abs(sin(field * 7))
                let line: Float = band > 0.92 ? 1 : (band > 0.78 ? 0.45 : 0)
                let r = (1 - t) * ar + t * br
                let g = (1 - t) * ag + t * bg
                let bcol = (1 - t) * ab + t * bb
                let glow = line * 0.85
                let base = 0.25 + 0.35 * t
                let outR = max(Float(0), min(Float(1), r * base + glow * ar))
                let outG = max(Float(0), min(Float(1), g * base + glow * ag))
                let outB = max(Float(0), min(Float(1), bcol * base + glow * bb))
                let i = (y * w + x) * 4
                data[i] = UInt8(outR * 255)
                data[i + 1] = UInt8(outG * 255)
                data[i + 2] = UInt8(outB * 255)
                data[i + 3] = 255
            }
        }
        let img = NSImage(size: NSSize(width: w, height: h))
        img.addRepresentation(rep)
        return textured(img, tiles: 2, emission: style.colorA.withAlphaComponent(0.35), shininess: 0.75)
    }

    private static func mathOverlayLines(style: VistaFloorStyle) -> SCNMaterial {
        let w = 256
        let h = 256
        let img = NSImage(size: NSSize(width: w, height: h))
        img.lockFocus()
        NSColor.clear.setFill()
        NSRect(x: 0, y: 0, width: w, height: h).fill()
        strokeFourierLines(in: NSSize(width: w, height: h), seed: style.seed &+ 99, color: style.colorB.withAlphaComponent(0.7))
        img.unlockFocus()
        let m = SCNMaterial()
        m.diffuse.contents = img
        m.transparent.contents = img
        m.transparency = 0.35
        m.lightingModel = .constant
        m.writesToDepthBuffer = false
        return m
    }

    /// Explicit stroked harmonics — readable math lines on any floor.
    private static func strokeFourierLines(in size: NSSize, seed: UInt64, color: NSColor) {
        var rng = VistaRNG(seed: seed == 0 ? 1 : seed)
        color.setStroke()
        let waves = Int(rng.next(4, 9))
        for _ in 0..<waves {
            let amp = CGFloat(rng.next(8, 36))
            let freq = CGFloat(rng.next(1.5, 6))
            let phase = CGFloat(rng.next(0, Float.pi * 2))
            let baseY = CGFloat(rng.next(0, Float(size.height)))
            let path = NSBezierPath()
            path.lineWidth = CGFloat(rng.next(0.8, 2.2))
            for xi in stride(from: 0, through: Int(size.width), by: 2) {
                let x = CGFloat(xi)
                let y = baseY + amp * sin(x / size.width * freq * .pi * 2 + phase)
                if xi == 0 { path.move(to: NSPoint(x: x, y: y)) }
                else { path.line(to: NSPoint(x: x, y: y)) }
            }
            path.stroke()
        }
        // Radial spokes
        let spokes = Int(rng.next(3, 8))
        let cx = size.width * 0.5
        let cy = size.height * 0.5
        for i in 0..<spokes {
            let ang = CGFloat(i) / CGFloat(spokes) * .pi * 2 + CGFloat(rng.next(0, 0.4))
            let path = NSBezierPath()
            path.lineWidth = 1
            path.move(to: NSPoint(x: cx, y: cy))
            path.line(to: NSPoint(x: cx + cos(ang) * size.width, y: cy + sin(ang) * size.height))
            path.stroke()
        }
    }

    private static func waterMaterial(_ tint: NSColor) -> SCNMaterial {
        let m = SCNMaterial()
        m.diffuse.contents = tint
        m.transparency = 0.42
        m.lightingModel = .blinn
        m.shininess = 0.98
        m.specular.contents = NSColor.white
        m.reflective.contents = VistaSkyGenerator.image(
            kind: .noon,
            recipe: VistaSkyRecipe.random(seed: 42)
        )
        m.fresnelExponent = 1.6
        m.writesToDepthBuffer = true
        return m
    }

    private static func mirrorMaterial() -> SCNMaterial {
        let sky = VistaSkyGenerator.image(kind: .chromeVoid, recipe: VistaSkyRecipe.random(seed: 7))
        let m = SCNMaterial()
        m.diffuse.contents = NSColor(calibratedRed: 0.55, green: 0.6, blue: 0.7, alpha: 1)
        m.lightingModel = .physicallyBased
        m.metalness.contents = 1.0
        m.roughness.contents = 0.04
        m.reflective.contents = sky
        m.shininess = 1
        m.specular.contents = NSColor.white
        return m
    }

    private static func chromeFloorMaterial(emission: NSColor) -> SCNMaterial {
        let sky = VistaSkyGenerator.image(kind: .neonHorizon, recipe: VistaSkyRecipe.random(seed: 9))
        let m = SCNMaterial()
        m.diffuse.contents = NSColor(calibratedWhite: 0.78, alpha: 1)
        m.lightingModel = .physicallyBased
        m.metalness.contents = 1.0
        m.roughness.contents = 0.1
        m.reflective.contents = sky
        m.emission.contents = emission.withAlphaComponent(0.35)
        return m
    }

    private static func textured(
        _ img: NSImage,
        tiles: CGFloat,
        emission: NSColor?,
        shininess: CGFloat
    ) -> SCNMaterial {
        let m = SCNMaterial()
        m.diffuse.contents = img
        m.diffuse.wrapS = .repeat
        m.diffuse.wrapT = .repeat
        m.diffuse.contentsTransform = SCNMatrix4MakeScale(tiles, tiles, 1)
        m.lightingModel = .blinn
        m.shininess = shininess
        m.specular.contents = NSColor(calibratedWhite: max(0.2, shininess), alpha: 1)
        if let emission {
            m.emission.contents = emission
        }
        return m
    }

    /// Rebuild reflective floors with the live sky so Mirror/Chrome/water actually mirror.
    static func applySkyReflection(to floorRoot: SCNNode?, sky: NSImage) {
        floorRoot?.enumerateChildNodes { node, _ in
            guard let material = node.geometry?.firstMaterial else { return }
            if material.lightingModel == .physicallyBased || material.transparency < 1 {
                material.reflective.contents = sky
            }
        }
    }
}
