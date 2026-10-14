import AppKit
import SceneKit

enum FloorBuilder {
    static func makeFloor(kind: VistaFloorKind) -> SCNNode {
        let root = SCNNode()
        root.name = "floorRoot"

        switch kind {
        case .checker:
            root.addChildNode(plane(size: 24, y: 0, material: checkerMaterial()))
        case .pool:
            root.addChildNode(plane(size: 24, y: 0, material: poolTileMaterial()))
            let water = plane(size: 24, y: 0.08, material: waterMaterial())
            root.addChildNode(water)
        case .concrete:
            root.addChildNode(plane(size: 24, y: 0, material: solid(
                NSColor(calibratedRed: 0.55, green: 0.56, blue: 0.58, alpha: 1),
                shininess: 0.15
            )))
        case .sand:
            root.addChildNode(plane(size: 24, y: 0, material: solid(
                NSColor(calibratedRed: 0.78, green: 0.68, blue: 0.45, alpha: 1),
                shininess: 0.05
            )))
        case .mirror:
            root.addChildNode(plane(size: 24, y: 0, material: mirrorMaterial()))
        case .void:
            let pad = plane(size: 8, y: 0, material: solid(
                NSColor(calibratedRed: 0.12, green: 0.12, blue: 0.16, alpha: 1),
                shininess: 0.0
            ))
            root.addChildNode(pad)
        }
        return root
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

    private static func solid(_ color: NSColor, shininess: CGFloat) -> SCNMaterial {
        let m = SCNMaterial()
        m.diffuse.contents = color
        m.lightingModel = .blinn
        m.shininess = shininess
        m.specular.contents = NSColor(calibratedWhite: shininess, alpha: 1)
        return m
    }

    private static func checkerMaterial() -> SCNMaterial {
        let size = 16
        let img = NSImage(size: NSSize(width: size, height: size))
        img.lockFocus()
        for y in 0..<size {
            for x in 0..<size {
                let dark = ((x + y) % 2) == 0
                (dark ? NSColor.black : NSColor.white).setFill()
                NSRect(x: x, y: y, width: 1, height: 1).fill()
            }
        }
        img.unlockFocus()
        let m = SCNMaterial()
        m.diffuse.contents = img
        m.diffuse.wrapS = .repeat
        m.diffuse.wrapT = .repeat
        m.diffuse.contentsTransform = SCNMatrix4MakeScale(12, 12, 1)
        m.lightingModel = .blinn
        m.shininess = 0.35
        m.specular.contents = NSColor(calibratedWhite: 0.4, alpha: 1)
        return m
    }

    private static func poolTileMaterial() -> SCNMaterial {
        let size = 32
        let img = NSImage(size: NSSize(width: size, height: size))
        img.lockFocus()
        NSColor(calibratedRed: 0.55, green: 0.85, blue: 0.95, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: size, height: size).fill()
        NSColor(calibratedRed: 0.15, green: 0.35, blue: 0.45, alpha: 1).setStroke()
        let path = NSBezierPath()
        path.lineWidth = 1.5
        path.move(to: NSPoint(x: 0, y: 0))
        path.line(to: NSPoint(x: size, y: 0))
        path.move(to: NSPoint(x: 0, y: 0))
        path.line(to: NSPoint(x: 0, y: size))
        path.stroke()
        img.unlockFocus()
        let m = SCNMaterial()
        m.diffuse.contents = img
        m.diffuse.wrapS = .repeat
        m.diffuse.wrapT = .repeat
        m.diffuse.contentsTransform = SCNMatrix4MakeScale(18, 18, 1)
        m.lightingModel = .blinn
        m.shininess = 0.55
        m.specular.contents = NSColor(calibratedWhite: 0.7, alpha: 1)
        return m
    }

    private static func waterMaterial() -> SCNMaterial {
        let m = SCNMaterial()
        m.diffuse.contents = NSColor(calibratedRed: 0.15, green: 0.55, blue: 0.75, alpha: 0.45)
        m.transparency = 0.45
        m.lightingModel = .blinn
        m.shininess = 0.9
        m.specular.contents = NSColor.white
        m.reflective.contents = NSColor(calibratedRed: 0.4, green: 0.7, blue: 0.9, alpha: 1)
        m.fresnelExponent = 1.2
        m.writesToDepthBuffer = true
        return m
    }

    private static func mirrorMaterial() -> SCNMaterial {
        let m = SCNMaterial()
        m.diffuse.contents = NSColor(calibratedRed: 0.35, green: 0.38, blue: 0.42, alpha: 1)
        m.lightingModel = .physicallyBased
        m.metalness.contents = 1.0
        m.roughness.contents = 0.08
        m.reflective.contents = NSColor(calibratedWhite: 0.85, alpha: 1)
        return m
    }
}
