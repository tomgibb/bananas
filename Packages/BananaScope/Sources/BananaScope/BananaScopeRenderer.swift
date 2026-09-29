import AppKit
import AppPlugins
import Foundation
import Metal
import MetalKit

final class BananaScopeRenderer: NSObject, MTKViewDelegate {
    var effect: VisualizerEffect = .plasma {
        didSet {
            if oldValue != effect {
                resetSimulation = true
                paletteDirty = true
            }
        }
    }

    var paletteIndex: Int = 0 {
        didSet {
            if oldValue != paletteIndex { paletteDirty = true }
        }
    }

    var syncToMusic = false
    var pixelated = true {
        didSet {
            if oldValue != pixelated {
                resetSimulation = true
                sceneTarget = nil
                scalarPing = [nil, nil]
            }
        }
    }

    private let device: MTLDevice
    private let queue: MTLCommandQueue
    private let library: MTLLibrary
    private var pipelines: [String: MTLRenderPipelineState] = [:]
    private var computePipelines: [String: MTLComputePipelineState] = [:]
    private let uniformBuffer: MTLBuffer
    private let waveformBuffer: MTLBuffer
    private let paletteTexture: MTLTexture
    private var scalarPing: [MTLTexture?] = [nil, nil]
    private var colorPing: [MTLTexture?] = [nil, nil]
    private var sceneTarget: MTLTexture?
    private var pingWrite = 0
    private var ifsBuffer: MTLBuffer?
    private var ifsDim = SIMD2<UInt32>(0, 0)
    private var resetSimulation = true
    private var paletteDirty = true
    private var lastTime: CFTimeInterval = CACurrentMediaTime()
    private var uniforms = EffectUniforms()
    private let beat = BeatDetector()
    private var idlePulse: Float = 0
    private var dropCooldown: Float = 0
    private var drivenBands = [Float](repeating: 0, count: 16)
    private var drivenEnergy: Float = 0

    init?(device: MTLDevice) {
        guard let queue = device.makeCommandQueue() else { return nil }
        guard let library = Self.loadLibrary(device: device) else { return nil }
        guard let uniformBuffer = device.makeBuffer(length: Uniforms.stride, options: .storageModeShared) else { return nil }
        guard let waveformBuffer = device.makeBuffer(
            length: AudioSpectrumFrame.waveformCount * MemoryLayout<Float>.size,
            options: .storageModeShared
        ) else { return nil }

        let paletteDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm,
            width: 256,
            height: 1,
            mipmapped: false
        )
        paletteDesc.usage = [.shaderRead]
        paletteDesc.storageMode = .shared
        guard let paletteTexture = device.makeTexture(descriptor: paletteDesc) else { return nil }

        self.device = device
        self.queue = queue
        self.library = library
        self.uniformBuffer = uniformBuffer
        self.waveformBuffer = waveformBuffer
        self.paletteTexture = paletteTexture
        super.init()

        do {
            try buildPipelines()
        } catch {
            NSLog("BananaScope: pipeline build failed: \(error)")
            return nil
        }
        uploadPalette()
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        resetSimulation = true
        sceneTarget = nil
        scalarPing = [nil, nil]
    }

    func draw(in view: MTKView) {
        let drawableSize = view.drawableSize
        guard drawableSize.width > 1, drawableSize.height > 1 else { return }
        let simSize = simulationSize(for: drawableSize)
        ensureTargets(size: simSize)

        let now = CACurrentMediaTime()
        let dt = Float(min(0.05, max(1.0 / 120.0, now - lastTime)))
        lastTime = now
        updateUniforms(size: simSize, dt: dt, now: now)
        uniforms.pad0 = pixelated ? 1 : 0

        if paletteDirty {
            uploadPalette()
            paletteDirty = false
        }

        guard let drawable = view.currentDrawable,
              let commandBuffer = queue.makeCommandBuffer()
        else { return }

        let descriptor: MTLRenderPassDescriptor?
        if pixelated {
            descriptor = scenePassDescriptor(size: simSize)
        } else {
            descriptor = view.currentRenderPassDescriptor
        }
        guard let descriptor else { return }

        memcpy(uniformBuffer.contents(), &uniforms, Uniforms.stride)

        switch effect.passKind {
        case .fullscreen:
            encodeFullscreen(commandBuffer, descriptor: descriptor, function: effect.fragmentName)
        case .scalarPingPong:
            encodeScalarSimulate(commandBuffer, size: simSize)
            encodePresent(commandBuffer, descriptor: descriptor, function: "fs_presentScalar", source: scalarPing[pingWrite])
            pingWrite = 1 - pingWrite
        case .colorPingPong:
            encodeColorSimulate(commandBuffer, size: simSize, function: effect.fragmentName)
            encodePresent(commandBuffer, descriptor: descriptor, function: "fs_blit", source: colorPing[pingWrite])
            pingWrite = 1 - pingWrite
        case .ifs:
            encodeIFS(commandBuffer, size: simSize)
            encodeIFSPresent(commandBuffer, descriptor: descriptor)
        case .scope:
            encodeScope(commandBuffer, descriptor: descriptor)
        }

        if pixelated,
           let sceneTarget,
           let drawablePass = view.currentRenderPassDescriptor {
            encodePresent(commandBuffer, descriptor: drawablePass, function: "fs_blitNearest", source: sceneTarget)
        }

        commandBuffer.present(drawable)
        commandBuffer.commit()
        resetSimulation = false
    }

    /// VGA-ish internal res when pixelated; otherwise native drawable pixels.
    private func simulationSize(for drawable: CGSize) -> CGSize {
        guard pixelated else { return drawable }
        let cap: CGFloat = 320
        let aspect = drawable.width / max(drawable.height, 1)
        let width: CGFloat
        let height: CGFloat
        if aspect >= 1 {
            width = cap
            height = max(60, (cap / aspect).rounded())
        } else {
            height = cap
            width = max(80, (cap * aspect).rounded())
        }
        return CGSize(width: width, height: height)
    }

    private func scenePassDescriptor(size: CGSize) -> MTLRenderPassDescriptor? {
        if sceneTarget == nil || sceneTarget?.width != Int(size.width) || sceneTarget?.height != Int(size.height) {
            sceneTarget = makeTexture(width: Int(size.width), height: Int(size.height), format: .bgra8Unorm, write: true)
        }
        guard let sceneTarget else { return nil }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = sceneTarget
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 1)
        return pass
    }

    // MARK: - Uniforms / audio

    private func updateUniforms(size: CGSize, dt: Float, now: CFTimeInterval) {
        let frame = AudioSpectrumBus.shared.latest
        let hasAudio = AudioSpectrumBus.shared.hasProvider && frame.isPlaying
        let syncing = syncToMusic && hasAudio

        var energy = frame.level
        let rawBass = mean(frame.bands, 0, 3)
        var bass: Float = 0
        var mid: Float = 0
        var treble: Float = 0
        var bands = frame.bands
        var pulse: Float = 0
        var hat: Float = 0
        var beatPhase: Float = 0

        if syncing {
            let tick = beat.tick(
                bands: bands,
                bass: rawBass,
                mid: mean(bands, 3, 10),
                treble: mean(bands, 10, 16),
                energy: energy,
                now: frame.timestamp > 0 ? frame.timestamp : now,
                dt: dt
            )
            pulse = tick.kick
            hat = tick.hat
            beatPhase = tick.phase
        } else {
            beat.reset()
            let t = uniforms.time
            energy = 0.38 + 0.22 * sin(t * 0.63)
            bands = (0..<16).map { index in
                0.25 + 0.25 * sin(t * (0.4 + Float(index) * 0.11) + Float(index))
            }
            idlePulse *= pow(0.15, dt * 3)
            if sin(t * 2.15) > 0.92 {
                idlePulse = 1
            }
            pulse = idlePulse
        }

        var flux: Float = 0
        for index in 0..<drivenBands.count {
            let raw = index < bands.count ? bands[index] : 0
            let target = syncing ? Self.pocketMap(raw) : raw
            let previous = drivenBands[index]
            flux += max(0, target - previous)
            drivenBands[index] = Self.follow(previous, target: target, dt: dt, syncing: syncing)
        }
        let energyTarget = syncing ? Self.pocketMap(energy) : energy
        drivenEnergy = Self.follow(drivenEnergy, target: energyTarget, dt: dt, syncing: syncing)
        bands = drivenBands
        energy = drivenEnergy
        bass = mean(bands, 0, 3)
        mid = mean(bands, 3, 10)
        treble = mean(bands, 10, 16)

        if syncing {
            // Advance time on the kick grid; hang between hits so motion sits in the pocket.
            let step = 0.12 + bass * 0.35 + mid * 0.18 + pulse * 1.1 + hat * 0.45
            uniforms.time += dt * step
            // Palette jumps on downbeats instead of drifting continuously.
            uniforms.paletteOffset += dt * (0.02 + treble * 0.25 + hat * 0.55) + pulse * 0.045
            if pulse > 0.85 {
                uniforms.paletteOffset += 0.012 * (0.5 - beatPhase)
            }
        } else {
            uniforms.time += dt * 0.72
            uniforms.paletteOffset += dt * 0.14
        }

        dropCooldown = max(0, dropCooldown - dt)
        if pulse > 0.75, dropCooldown <= 0 {
            uniforms.param0 = Float.random(in: 0.15...0.85)
            uniforms.param1 = Float.random(in: 0.15...0.85)
            dropCooldown = 0.12
        }
        uniforms.param2 = pulse
        uniforms.param3 = Float(effect.hashValue & 0xFF)

        uniforms.resX = Float(size.width)
        uniforms.resY = Float(size.height)
        uniforms.energy = energy
        uniforms.bass = bass
        uniforms.mid = mid
        uniforms.treble = treble
        uniforms.beatPulse = pulse
        uniforms.syncAmount = syncing ? 1 : 0
        // Hats / snares ride pad1 so effects can accent off-beats separately from kick.
        uniforms.pad1 = min(1, max(hat, flux * 0.55))
        uniforms.setBands(bands)

        var waveform = frame.waveform
        if waveform.count < AudioSpectrumFrame.waveformCount {
            waveform.append(contentsOf: repeatElement(0, count: AudioSpectrumFrame.waveformCount - waveform.count))
        }
        if !syncing {
            for i in 0..<AudioSpectrumFrame.waveformCount {
                let phase = uniforms.time * 4 + Float(i) * 0.12
                waveform[i] = 0.55 * sin(phase) + 0.25 * sin(phase * 2.3 + 1.1)
            }
        }
        waveform.withUnsafeBytes { raw in
            if let base = raw.baseAddress {
                memcpy(waveformBuffer.contents(), base, AudioSpectrumFrame.waveformCount * MemoryLayout<Float>.size)
            }
        }
    }

    /// Near 1:1 when synced — snap up with the hit, clear before the next beat.
    private static func follow(_ current: Float, target: Float, dt: Float, syncing: Bool) -> Float {
        let up: Float = syncing ? 90 : 46
        let down: Float = syncing ? 18 : 7.5
        let rate = target > current ? up : down
        let blend = 1 - exp(-rate * max(dt, 0.001))
        return current + (target - current) * blend
    }

    /// Soft knee only — keep dynamics linear so kicks and snares stay one-to-one.
    private static func pocketMap(_ value: Float) -> Float {
        let x = min(1, max(0, value))
        if x < 0.08 { return x * 0.5 }
        return min(1, x * 1.05)
    }

    private func mean(_ bands: [Float], _ start: Int, _ end: Int) -> Float {
        guard start < end else { return 0 }
        var sum: Float = 0
        var count: Float = 0
        for index in start..<end where index < bands.count {
            sum += bands[index]
            count += 1
        }
        return count > 0 ? sum / count : 0
    }

    // MARK: - Passes

    private func encodeFullscreen(_ commandBuffer: MTLCommandBuffer, descriptor: MTLRenderPassDescriptor, function: String) {
        guard let pipeline = pipelines[function],
              let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor)
        else { return }
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBuffer(uniformBuffer, offset: 0, index: 0)
        encoder.setFragmentBuffer(waveformBuffer, offset: 0, index: 1)
        encoder.setFragmentTexture(paletteTexture, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }

    private func encodeScalarSimulate(_ commandBuffer: MTLCommandBuffer, size: CGSize) {
        guard let name = effect.computeName,
              let pipeline = computePipelines[name],
              let src = scalarPing[1 - pingWrite],
              let dst = scalarPing[pingWrite]
        else { return }

        if resetSimulation {
            if let a = scalarPing[0] { clearTexture(a, commandBuffer: commandBuffer, format: .rgba16Float) }
            if let b = scalarPing[1] { clearTexture(b, commandBuffer: commandBuffer, format: .rgba16Float) }
        }

        guard let encoder = commandBuffer.makeComputeCommandEncoder() else { return }
        encoder.setComputePipelineState(pipeline)
        encoder.setTexture(src, index: 0)
        encoder.setTexture(dst, index: 1)
        encoder.setBuffer(uniformBuffer, offset: 0, index: 0)
        encoder.setBuffer(waveformBuffer, offset: 0, index: 1)
        let w = Int(size.width)
        let h = Int(size.height)
        let tw = pipeline.threadExecutionWidth
        let th = max(1, pipeline.maxTotalThreadsPerThreadgroup / tw)
        encoder.dispatchThreads(
            MTLSize(width: w, height: h, depth: 1),
            threadsPerThreadgroup: MTLSize(width: tw, height: th, depth: 1)
        )
        encoder.endEncoding()
    }

    private func encodeColorSimulate(_ commandBuffer: MTLCommandBuffer, size: CGSize, function: String) {
        guard let pipeline = pipelines[function],
              let src = colorPing[1 - pingWrite],
              let dst = colorPing[pingWrite]
        else { return }

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = dst
        pass.colorAttachments[0].loadAction = resetSimulation ? .clear : .dontCare
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 1)
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBuffer(uniformBuffer, offset: 0, index: 0)
        encoder.setFragmentBuffer(waveformBuffer, offset: 0, index: 1)
        encoder.setFragmentTexture(src, index: 0)
        encoder.setFragmentTexture(paletteTexture, index: 1)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        _ = size
    }

    private func encodePresent(
        _ commandBuffer: MTLCommandBuffer,
        descriptor: MTLRenderPassDescriptor,
        function: String,
        source: MTLTexture?
    ) {
        guard let pipeline = pipelines[function],
              let source,
              let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor)
        else { return }
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBuffer(uniformBuffer, offset: 0, index: 0)
        encoder.setFragmentTexture(source, index: 0)
        encoder.setFragmentTexture(paletteTexture, index: 1)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }

    private func encodeIFS(_ commandBuffer: MTLCommandBuffer, size: CGSize) {
        let width = UInt32(size.width)
        let height = UInt32(size.height)
        ensureIFSBuffer(width: width, height: height)
        guard let acc = ifsBuffer,
              let decay = computePipelines["cs_ifsDecay"],
              let plot = computePipelines["cs_ifs"],
              let encoder = commandBuffer.makeComputeCommandEncoder()
        else { return }

        var dim = SIMD2<UInt32>(width, height)
        let count = Int(width * height)

        encoder.setComputePipelineState(decay)
        encoder.setBuffer(acc, offset: 0, index: 0)
        encoder.setBytes(&dim, length: MemoryLayout<SIMD2<UInt32>>.stride, index: 1)
        if resetSimulation {
            var clear: UInt32 = 1
            encoder.setBytes(&clear, length: MemoryLayout<UInt32>.stride, index: 2)
        } else {
            var clear: UInt32 = 0
            encoder.setBytes(&clear, length: MemoryLayout<UInt32>.stride, index: 2)
        }
        var keep = UInt32(12 + min(3, Int((uniforms.energy + uniforms.beatPulse) * 2)))
        encoder.setBytes(&keep, length: MemoryLayout<UInt32>.stride, index: 3)
        let tw = decay.threadExecutionWidth
        encoder.dispatchThreads(
            MTLSize(width: count, height: 1, depth: 1),
            threadsPerThreadgroup: MTLSize(width: tw, height: 1, depth: 1)
        )

        encoder.setComputePipelineState(plot)
        encoder.setBuffer(uniformBuffer, offset: 0, index: 0)
        encoder.setBuffer(acc, offset: 0, index: 1)
        encoder.setBytes(&dim, length: MemoryLayout<SIMD2<UInt32>>.stride, index: 2)
        let plotWidth = plot.threadExecutionWidth
        encoder.dispatchThreads(
            MTLSize(width: 8192, height: 1, depth: 1),
            threadsPerThreadgroup: MTLSize(width: plotWidth, height: 1, depth: 1)
        )
        encoder.endEncoding()
    }

    private func encodeIFSPresent(_ commandBuffer: MTLCommandBuffer, descriptor: MTLRenderPassDescriptor) {
        guard let pipeline = pipelines["fs_ifsPresent"],
              let acc = ifsBuffer,
              let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor)
        else { return }
        var dim = ifsDim
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBuffer(uniformBuffer, offset: 0, index: 0)
        encoder.setFragmentBuffer(acc, offset: 0, index: 1)
        encoder.setFragmentBytes(&dim, length: MemoryLayout<SIMD2<UInt32>>.stride, index: 2)
        encoder.setFragmentTexture(paletteTexture, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }

    private func encodeScope(_ commandBuffer: MTLCommandBuffer, descriptor: MTLRenderPassDescriptor) {
        guard let bg = pipelines["fs_scopeBackground"],
              let line = pipelines["fs_scopeLine"],
              let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor)
        else { return }
        encoder.setRenderPipelineState(bg)
        encoder.setFragmentBuffer(uniformBuffer, offset: 0, index: 0)
        encoder.setFragmentTexture(paletteTexture, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

        encoder.setRenderPipelineState(line)
        encoder.setVertexBuffer(uniformBuffer, offset: 0, index: 0)
        encoder.setVertexBuffer(waveformBuffer, offset: 0, index: 1)
        encoder.setFragmentBuffer(uniformBuffer, offset: 0, index: 0)
        encoder.setFragmentTexture(paletteTexture, index: 0)
        var lissajous: Float = 0
        encoder.setVertexBytes(&lissajous, length: MemoryLayout<Float>.stride, index: 2)
        encoder.drawPrimitives(type: .lineStrip, vertexStart: 0, vertexCount: AudioSpectrumFrame.waveformCount)

        lissajous = 1
        encoder.setVertexBytes(&lissajous, length: MemoryLayout<Float>.stride, index: 2)
        encoder.drawPrimitives(type: .lineStrip, vertexStart: 0, vertexCount: AudioSpectrumFrame.waveformCount)
        encoder.endEncoding()
    }

    // MARK: - Resources

    private func ensureTargets(size: CGSize) {
        let w = Int(size.width)
        let h = Int(size.height)
        if scalarPing[0]?.width != w || scalarPing[0]?.height != h {
            rebuildTargets(size: size)
        }
    }

    private func rebuildTargets(size: CGSize) {
        let w = max(1, Int(size.width))
        let h = max(1, Int(size.height))
        scalarPing[0] = makeTexture(width: w, height: h, format: .rgba16Float, write: true)
        scalarPing[1] = makeTexture(width: w, height: h, format: .rgba16Float, write: true)
        colorPing[0] = makeTexture(width: w, height: h, format: .bgra8Unorm, write: true)
        colorPing[1] = makeTexture(width: w, height: h, format: .bgra8Unorm, write: true)
        pingWrite = 0
        resetSimulation = true
    }

    private func ensureIFSBuffer(width: UInt32, height: UInt32) {
        if ifsDim.x == width, ifsDim.y == height, ifsBuffer != nil { return }
        let length = Int(width * height) * MemoryLayout<UInt32>.size
        ifsBuffer = device.makeBuffer(length: max(length, 4), options: .storageModeShared)
        if let ifsBuffer {
            memset(ifsBuffer.contents(), 0, length)
        }
        ifsDim = SIMD2<UInt32>(width, height)
        resetSimulation = true
    }

    private func makeTexture(width: Int, height: Int, format: MTLPixelFormat, write: Bool) -> MTLTexture? {
        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: format,
            width: width,
            height: height,
            mipmapped: false
        )
        desc.usage = write ? [.shaderRead, .shaderWrite, .renderTarget] : [.shaderRead]
        desc.storageMode = .private
        return device.makeTexture(descriptor: desc)
    }

    private func clearTexture(_ texture: MTLTexture, commandBuffer: MTLCommandBuffer, format: MTLPixelFormat) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 1)
        commandBuffer.makeRenderCommandEncoder(descriptor: pass)?.endEncoding()
        _ = format
    }

    private func uploadPalette() {
        var bytes = Palettes.rgbaBytes(for: effect, index: paletteIndex)
        paletteTexture.replace(
            region: MTLRegionMake2D(0, 0, 256, 1),
            mipmapLevel: 0,
            withBytes: &bytes,
            bytesPerRow: 256 * 4
        )
    }

    private func buildPipelines() throws {
        let fragments = [
            "fs_plasma", "fs_tunnel", "fs_julia", "fs_mandel", "fs_rotozoom",
            "fs_metaballs", "fs_starfield", "fs_voxel", "fs_copper", "fs_moire",
            "fs_twister", "fs_glenz", "fs_presentScalar", "fs_kaleido",
            "fs_feedback", "fs_ifsPresent", "fs_scopeBackground", "fs_blit",
            "fs_blitNearest",
        ]
        for name in fragments {
            pipelines[name] = try makePipeline(vertex: "vs_fullscreen", fragment: name, format: .bgra8Unorm)
        }
        pipelines["fs_scopeLine"] = try makePipeline(vertex: "vs_scope", fragment: "fs_scopeLine", format: .bgra8Unorm)
        pipelines["fs_kaleido"] = try makePipeline(vertex: "vs_fullscreen", fragment: "fs_kaleido", format: .bgra8Unorm)
        pipelines["fs_feedback"] = try makePipeline(vertex: "vs_fullscreen", fragment: "fs_feedback", format: .bgra8Unorm)

        for name in ["cs_fire", "cs_water", "cs_ifs", "cs_ifsDecay"] {
            guard let function = library.makeFunction(name: name) else {
                throw RendererError.missingFunction(name)
            }
            computePipelines[name] = try device.makeComputePipelineState(function: function)
        }
    }

    private func makePipeline(vertex: String, fragment: String, format: MTLPixelFormat) throws -> MTLRenderPipelineState {
        guard let vs = library.makeFunction(name: vertex),
              let fs = library.makeFunction(name: fragment)
        else {
            throw RendererError.missingFunction(fragment)
        }
        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = vs
        desc.fragmentFunction = fs
        desc.colorAttachments[0].pixelFormat = format
        if fragment == "fs_scopeLine" {
            desc.colorAttachments[0].isBlendingEnabled = true
            desc.colorAttachments[0].rgbBlendOperation = .add
            desc.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
            desc.colorAttachments[0].destinationRGBBlendFactor = .one
        }
        return try device.makeRenderPipelineState(descriptor: desc)
    }

    private static func loadLibrary(device: MTLDevice) -> MTLLibrary? {
        if let url = shaderURL(),
           let source = try? String(contentsOf: url, encoding: .utf8) {
            do {
                return try device.makeLibrary(source: source, options: nil)
            } catch {
                NSLog("BananaScope: Metal compile failed: \(error)")
            }
        } else {
            NSLog("BananaScope: Visualizer.metal missing from \(Bundle.module.bundlePath)")
        }
        if let url = Bundle.module.url(forResource: "default", withExtension: "metallib") {
            return try? device.makeLibrary(URL: url)
        }
        return try? device.makeDefaultLibrary(bundle: .module)
    }

    private static func shaderURL() -> URL? {
        let bundle = Bundle.module
        if let url = bundle.url(forResource: "Visualizer", withExtension: "metal.txt") {
            return url
        }
        if let url = bundle.url(forResource: "Visualizer", withExtension: "metal", subdirectory: "Shaders") {
            return url
        }
        if let url = bundle.url(forResource: "Visualizer", withExtension: "metal") {
            return url
        }
        return bundle.url(forResource: "Shaders/Visualizer", withExtension: "metal")
    }

    private enum RendererError: Error {
        case missingFunction(String)
    }
}
