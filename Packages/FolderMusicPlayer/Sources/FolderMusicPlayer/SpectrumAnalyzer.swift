import Accelerate
import Foundation

/// Real-time FFT → log-spaced band levels (0...1). Absolute energy first, then soft AGC.
final class SpectrumAnalyzer {
    let bandCount: Int
    private let fftSize: Int
    private let log2n: vDSP_Length
    private let fftSetup: FFTSetup
    private var window: [Float]
    private var samples: [Float]
    private var realp: [Float]
    private var imagp: [Float]
    private var magnitudes: [Float]
    /// Soft automatic gain — tracks peaks without flattening kicks into the noise floor.
    private var agc: Float = 0.08
    /// Per-band envelope for one-to-one attack / quick release.
    private var envelopes: [Float]
    /// Half-bin Hz spacing; set from tap sample rate.
    private var hzPerBin: Float = 44100 / 1024

    init(fftSize: Int = 1024, bandCount: Int = 16) {
        precondition(fftSize > 0 && (fftSize & (fftSize - 1)) == 0, "fftSize must be power of 2")
        precondition(bandCount >= 1, "bandCount must be >= 1")
        self.fftSize = fftSize
        self.bandCount = bandCount
        log2n = vDSP_Length(log2(Double(fftSize)))
        fftSetup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2))!
        window = [Float](repeating: 0, count: fftSize)
        vDSP_hann_window(&window, vDSP_Length(fftSize), Int32(vDSP_HANN_NORM))
        samples = [Float](repeating: 0, count: fftSize)
        realp = [Float](repeating: 0, count: fftSize / 2)
        imagp = [Float](repeating: 0, count: fftSize / 2)
        magnitudes = [Float](repeating: 0, count: fftSize / 2)
        envelopes = [Float](repeating: 0, count: bandCount)
    }

    deinit {
        vDSP_destroy_fftsetup(fftSetup)
    }

    func updateSampleRate(_ sampleRate: Double) {
        guard sampleRate > 0 else { return }
        hzPerBin = Float(sampleRate) / Float(fftSize)
    }

    /// Analyze mono float PCM. Returns `bandCount` levels in 0...1 with punchy, absolute dynamics.
    func bands(from channelData: UnsafePointer<Float>, frameCount: Int) -> [Float] {
        let n = min(frameCount, fftSize)
        samples.withUnsafeMutableBufferPointer { dest in
            dest.initialize(repeating: 0)
            if n > 0 {
                memcpy(dest.baseAddress!, channelData, n * MemoryLayout<Float>.size)
            }
        }

        vDSP_vmul(samples, 1, window, 1, &samples, 1, vDSP_Length(fftSize))

        realp.withUnsafeMutableBufferPointer { realBuf in
            imagp.withUnsafeMutableBufferPointer { imagBuf in
                var split = DSPSplitComplex(realp: realBuf.baseAddress!, imagp: imagBuf.baseAddress!)
                samples.withUnsafeBufferPointer { src in
                    src.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: fftSize / 2) { complex in
                        vDSP_ctoz(complex, 2, &split, 1, vDSP_Length(fftSize / 2))
                    }
                }
                vDSP_fft_zrip(fftSetup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                vDSP_zvabs(&split, 1, &magnitudes, 1, vDSP_Length(fftSize / 2))
            }
        }

        let scale = 1 / Float(fftSize)
        vDSP_vsmul(magnitudes, 1, [scale], &magnitudes, 1, vDSP_Length(fftSize / 2))

        let nyquist = Float(fftSize / 2) * hzPerBin
        let loHz: Float = 40
        let hiHz = min(16_000, nyquist)
        let logLo = logf(loHz)
        let logHi = logf(max(hiHz, loHz * 1.01))

        var energies = [Float](repeating: 0, count: bandCount)
        for band in 0..<bandCount {
            let t0 = Float(band) / Float(bandCount)
            let t1 = Float(band + 1) / Float(bandCount)
            let edgeLo = expf(logLo + (logHi - logLo) * t0)
            let edgeHi = expf(logLo + (logHi - logLo) * t1)
            let loBin = max(1, Int(edgeLo / hzPerBin))
            let hiBin = min(magnitudes.count - 1, max(loBin + 1, Int(edgeHi / hzPerBin)))
            var peak: Float = 0
            for i in loBin..<hiBin {
                peak = max(peak, magnitudes[i])
            }
            // Mild perceptual lift on lows so kick reads 1:1 with what you hear.
            let weight: Float = band < 3 ? 1.35 : (band < 8 ? 1.1 : 1.0)
            energies[band] = peak * weight
        }

        let framePeak = max(energies.max() ?? 0, 1e-9)
        // Fast climb / slow fall AGC — keeps verses audible without crushing chorus kicks.
        if framePeak > agc {
            agc = agc * 0.55 + framePeak * 0.45
        } else {
            agc = agc * 0.995 + framePeak * 0.005
        }
        let denom = max(agc, 1e-6)

        var rms: Float = 0
        vDSP_rmsqv(samples, 1, &rms, vDSP_Length(fftSize))
        let loudness = min(1, max(0, (20 * log10f(max(rms, 1e-9)) + 55) / 55))

        var bands = [Float](repeating: 0, count: bandCount)
        for band in 0..<bandCount {
            // Absolute vs AGC — not relative-to-framePeak, so a kick stays a kick.
            let absolute = energies[band] / denom
            let shaped = min(1.15, absolute * (0.35 + 0.9 * loudness))
            let target = min(1, max(0, shaped))
            // Instant attack, ~3-frame release — drummer pocket, not smear.
            if target > envelopes[band] {
                envelopes[band] = target
            } else {
                envelopes[band] = envelopes[band] * 0.72 + target * 0.28
            }
            bands[band] = envelopes[band]
        }
        return bands
    }
}
