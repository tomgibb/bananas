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
    case neonGrid
    case vapor
    case sunset
    case pool
    case checker
    case mirror
    case chrome
    case acid
    case lagoon
    case sand
    case concrete
    case void
    /// Fourier / interference line field — seed + vibe colors drive it.
    case math

    var title: String {
        switch self {
        case .neonGrid: return "Neon"
        case .vapor: return "Vapor"
        case .sunset: return "Sunset"
        case .pool: return "Pool"
        case .checker: return "Checker"
        case .mirror: return "Mirror"
        case .chrome: return "Chrome"
        case .acid: return "Acid"
        case .lagoon: return "Lagoon"
        case .sand: return "Dunes"
        case .concrete: return "Marble"
        case .void: return "Void"
        case .math: return "Math"
        }
    }
}

/// Which vibe swatch the CLUT paints when nothing is selected.
enum VistaVibeSlot: String, Codable, Sendable {
    case a
    case b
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
    /// Slide the ground plane on X/Z (like dragging the Bryce terrain).
    var floorOffsetX: Float
    var floorOffsetZ: Float
    /// Yaw the ground plane in radians.
    var floorYaw: Float
    /// Seed for Math floor / line fields.
    var floorSeed: UInt64
    var sky: VistaSkyKind
    /// Seed for Suite sky recipes.
    var skySeed: UInt64
    /// CLUT indices that tint sky + floor presets.
    var colorA: Int
    var colorB: Int
    var vibeSlot: VistaVibeSlot
    var objects: [VistaObject]
    var selectedID: UUID?
    var sunYaw: Float
    var sunPitch: Float

    static let empty = VistaDocument(
        format: .widescreen,
        floor: .neonGrid,
        floorOffsetX: 0,
        floorOffsetZ: 0,
        floorYaw: 0,
        floorSeed: 0xF100_A001,
        sky: .neonHorizon,
        skySeed: 0x71C01D90,
        colorA: 200,
        colorB: 40,
        vibeSlot: .a,
        objects: [],
        selectedID: nil,
        sunYaw: 0.7,
        sunPitch: 0.85
    )

    enum CodingKeys: String, CodingKey {
        case format, floor, floorOffsetX, floorOffsetZ, floorYaw, floorSeed
        case sky, skySeed, colorA, colorB, vibeSlot
        case objects, selectedID, sunYaw, sunPitch
    }

    init(
        format: VistaArtboardFormat,
        floor: VistaFloorKind,
        floorOffsetX: Float,
        floorOffsetZ: Float,
        floorYaw: Float,
        floorSeed: UInt64,
        sky: VistaSkyKind,
        skySeed: UInt64,
        colorA: Int,
        colorB: Int,
        vibeSlot: VistaVibeSlot,
        objects: [VistaObject],
        selectedID: UUID?,
        sunYaw: Float,
        sunPitch: Float
    ) {
        self.format = format
        self.floor = floor
        self.floorOffsetX = floorOffsetX
        self.floorOffsetZ = floorOffsetZ
        self.floorYaw = floorYaw
        self.floorSeed = floorSeed
        self.sky = sky
        self.skySeed = skySeed
        self.colorA = colorA
        self.colorB = colorB
        self.vibeSlot = vibeSlot
        self.objects = objects
        self.selectedID = selectedID
        self.sunYaw = sunYaw
        self.sunPitch = sunPitch
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        format = try c.decodeIfPresent(VistaArtboardFormat.self, forKey: .format) ?? .widescreen
        floor = try c.decodeIfPresent(VistaFloorKind.self, forKey: .floor) ?? .neonGrid
        floorOffsetX = try c.decodeIfPresent(Float.self, forKey: .floorOffsetX) ?? 0
        floorOffsetZ = try c.decodeIfPresent(Float.self, forKey: .floorOffsetZ) ?? 0
        floorYaw = try c.decodeIfPresent(Float.self, forKey: .floorYaw) ?? 0
        floorSeed = try c.decodeIfPresent(UInt64.self, forKey: .floorSeed) ?? 0xF100_A001
        sky = try c.decodeIfPresent(VistaSkyKind.self, forKey: .sky) ?? .neonHorizon
        skySeed = try c.decodeIfPresent(UInt64.self, forKey: .skySeed) ?? 0x71C01D90
        colorA = try c.decodeIfPresent(Int.self, forKey: .colorA) ?? 200
        colorB = try c.decodeIfPresent(Int.self, forKey: .colorB) ?? 40
        vibeSlot = try c.decodeIfPresent(VistaVibeSlot.self, forKey: .vibeSlot) ?? .a
        objects = try c.decodeIfPresent([VistaObject].self, forKey: .objects) ?? []
        selectedID = try c.decodeIfPresent(UUID.self, forKey: .selectedID)
        sunYaw = try c.decodeIfPresent(Float.self, forKey: .sunYaw) ?? 0.7
        sunPitch = try c.decodeIfPresent(Float.self, forKey: .sunPitch) ?? 0.85
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(format, forKey: .format)
        try c.encode(floor, forKey: .floor)
        try c.encode(floorOffsetX, forKey: .floorOffsetX)
        try c.encode(floorOffsetZ, forKey: .floorOffsetZ)
        try c.encode(floorYaw, forKey: .floorYaw)
        try c.encode(floorSeed, forKey: .floorSeed)
        try c.encode(sky, forKey: .sky)
        try c.encode(skySeed, forKey: .skySeed)
        try c.encode(colorA, forKey: .colorA)
        try c.encode(colorB, forKey: .colorB)
        try c.encode(vibeSlot, forKey: .vibeSlot)
        try c.encode(objects, forKey: .objects)
        try c.encodeIfPresent(selectedID, forKey: .selectedID)
        try c.encode(sunYaw, forKey: .sunYaw)
        try c.encode(sunPitch, forKey: .sunPitch)
    }

    mutating func nudgeFloor(dx: Float, dz: Float, dyaw: Float = 0) {
        floorOffsetX += dx
        floorOffsetZ += dz
        floorYaw += dyaw
    }

    var skyRecipe: VistaSkyRecipe {
        VistaSkyRecipe.random(seed: skySeed == 0 ? 1 : skySeed)
    }

    /// Roll the whole vibe — floor, sky, seeds, vibe colors, sun.
    mutating func rollEverything() {
        floor = VistaFloorKind.allCases.randomElement() ?? .pool
        sky = VistaSkyKind.allCases.randomElement() ?? .liquid
        var nextSky = UInt64.random(in: 1...UInt64.max)
        if nextSky == skySeed { nextSky &+= 0x9E37_79B9_7F4A_7C15 }
        skySeed = nextSky
        var nextFloor = UInt64.random(in: 1...UInt64.max)
        if nextFloor == floorSeed { nextFloor &+= 0xC2B2_AE3D_27D4_EB4F }
        floorSeed = nextFloor
        colorA = Int.random(in: 0..<VistaPalette.swatchCount)
        colorB = Int.random(in: 0..<VistaPalette.swatchCount)
        sunYaw = Float.random(in: -1.2...1.2)
        sunPitch = Float.random(in: 0.35...1.25)
        floorOffsetX = 0
        floorOffsetZ = 0
        floorYaw = 0
    }

    mutating func paintVibe(_ index: Int) {
        switch vibeSlot {
        case .a: colorA = index
        case .b: colorB = index
        }
    }

    /// @available(*, deprecated) — kept for tests; prefer rollEverything.
    mutating func randomizeLiquidSky() {
        sky = .liquid
        var next = UInt64.random(in: 1...UInt64.max)
        if next == skySeed { next &+= 0x9E37_79B9_7F4A_7C15 }
        skySeed = next
    }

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
