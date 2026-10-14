import AppKit
import AppPlugins
import Foundation
import simd

enum VistaPrimitiveKind: String, Codable, CaseIterable, Sendable {
    case banana
    case sphere
    case cube
    case cone
    case cylinder
    case torus
    case pyramid

    var shortLabel: String {
        switch self {
        case .banana: return "Ban"
        case .sphere: return "Sph"
        case .cube: return "Cub"
        case .cone: return "Con"
        case .cylinder: return "Cyl"
        case .torus: return "Tor"
        case .pyramid: return "Pyr"
        }
    }
}

/// Floor generator presets — never forced to checker.
enum VistaFloorKind: String, Codable, CaseIterable, Sendable {
    case checker
    case pool
    case concrete
    case sand
    case mirror
    case void

    var title: String {
        switch self {
        case .checker: return "Checker"
        case .pool: return "Pool"
        case .concrete: return "Slab"
        case .sand: return "Sand"
        case .mirror: return "Mirror"
        case .void: return "Void"
        }
    }
}

enum VistaMaterialKind: String, Codable, CaseIterable, Sendable {
    case matte
    case shiny
    case glass
    case metal

    var title: String {
        switch self {
        case .matte: return "Matte"
        case .shiny: return "Shiny"
        case .glass: return "Glass"
        case .metal: return "Metal"
        }
    }
}

enum VistaArtboardFormat: String, Codable, Sendable {
    case widescreen
    case square

    var aspectWidthOverHeight: CGFloat {
        switch self {
        case .widescreen: return 16.0 / 9.0
        case .square: return 1
        }
    }

    var title: String {
        switch self {
        case .widescreen: return "16:9"
        case .square: return "1:1"
        }
    }
}

struct CodableVec3: Codable, Equatable, Sendable {
    var x: Float
    var y: Float
    var z: Float

    init(_ v: SIMD3<Float> = .zero) {
        x = v.x
        y = v.y
        z = v.z
    }

    var simd: SIMD3<Float> { SIMD3(x, y, z) }
}

struct VistaObject: Codable, Equatable, Identifiable, Sendable {
    var id: UUID
    var kind: VistaPrimitiveKind
    var position: CodableVec3
    var rotationDegrees: CodableVec3
    var scale: Float
    var colorIndex: Int
    var material: VistaMaterialKind

    static func make(kind: VistaPrimitiveKind, index: Int) -> VistaObject {
        let nudge = Float(index) * 0.4
        return VistaObject(
            id: UUID(),
            kind: kind,
            position: CodableVec3(SIMD3(nudge, 0.55, nudge * 0.15)),
            rotationDegrees: CodableVec3(),
            scale: 1,
            colorIndex: index % VistaPalette.swatchCount,
            material: .shiny
        )
    }
}

struct VistaDocument: Codable, Equatable, Sendable {
    var format: VistaArtboardFormat
    var floor: VistaFloorKind
    var objects: [VistaObject]
    var selectedID: UUID?
    var sunYaw: Float
    var sunPitch: Float

    static let empty = VistaDocument(
        format: .widescreen,
        floor: .pool,
        objects: [],
        selectedID: nil,
        sunYaw: 0.7,
        sunPitch: 0.85
    )

    var selected: VistaObject? {
        guard let selectedID else { return nil }
        return objects.first { $0.id == selectedID }
    }

    mutating func select(_ id: UUID?) {
        selectedID = id
    }

    mutating func updateSelected(_ mutate: (inout VistaObject) -> Void) {
        guard let selectedID,
              let index = objects.firstIndex(where: { $0.id == selectedID })
        else { return }
        mutate(&objects[index])
    }

    mutating func replace(_ object: VistaObject) {
        guard let index = objects.firstIndex(where: { $0.id == object.id }) else { return }
        objects[index] = object
        selectedID = object.id
    }

    mutating func removeSelected() {
        guard let selectedID else { return }
        objects.removeAll { $0.id == selectedID }
        self.selectedID = objects.last?.id
    }

    mutating func add(_ kind: VistaPrimitiveKind) {
        let object = VistaObject.make(kind: kind, index: objects.count)
        objects.append(object)
        selectedID = object.id
    }

    mutating func cycleFloor() {
        let all = VistaFloorKind.allCases
        guard let idx = all.firstIndex(of: floor) else {
            floor = .pool
            return
        }
        floor = all[(idx + 1) % all.count]
    }
}

enum VistaDocumentStore {
    private static let key = "document"

    static func load(from defaults: PluginDefaults) -> VistaDocument {
        guard let raw = defaults.string(forKey: key),
              let data = raw.data(using: .utf8),
              let doc = try? JSONDecoder().decode(VistaDocument.self, from: data)
        else {
            return .empty
        }
        return doc
    }

    static func save(_ document: VistaDocument, to defaults: PluginDefaults) {
        guard let data = try? JSONEncoder().encode(document),
              let raw = String(data: data, encoding: .utf8)
        else { return }
        defaults.set(raw, forKey: key)
    }
}

/// Fixed hip swatches for painting shapes — not the floor.
enum VistaPalette {
    static let swatchCount = 8

    static let colors: [(CGFloat, CGFloat, CGFloat)] = [
        (0.92, 0.18, 0.22), // algebra red
        (0.45, 0.85, 0.30), // textbook green
        (0.95, 0.85, 0.20), // banana
        (0.20, 0.55, 0.95), // pool blue
        (0.95, 0.45, 0.75), // candy
        (0.85, 0.85, 0.88), // chrome light
        (0.18, 0.18, 0.22), // ink
        (1.00, 0.55, 0.15), // sunset
    ]

    static func nsColor(at index: Int) -> NSColor {
        let i = ((index % swatchCount) + swatchCount) % swatchCount
        let c = colors[i]
        return NSColor(calibratedRed: c.0, green: c.1, blue: c.2, alpha: 1)
    }
}
