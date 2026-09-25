import CoreGraphics
import Foundation

/// Pointer hit targets and state mutations for the faceplate (design space).
enum BananaJamInteraction {
    enum Target: Equatable {
        case abWell(row: Int)
        case step(row: Int, step: Int)
        case rowButton(row: Int)
        case tempo
        case wave
        case tune
        case cutoff
        case fxSwitch(SynthFXSwitch)
        case volume
        case powerLamp
        case powerSwitch
        case playPause
        case memoryIn
        case memoryOut
        case keyboard(noteIndex: Int)
    }

    /// Front-most control under `point`, or nil.
    static func hitTest(_ point: CGPoint) -> Target? {
        let bed = BananaJamLayout.control(.keyboardBed).rect
        if bed.contains(point) {
            for (note, rect) in BananaJamGeometry.blackKeys(bed: bed).reversed() {
                if rect.contains(point) { return .keyboard(noteIndex: note) }
            }
            for white in 0..<BananaJamState.whiteKeyCount {
                let rect = BananaJamGeometry.whiteKeyRect(index: white, bed: bed)
                if rect.contains(point) {
                    return .keyboard(noteIndex: BananaJamGeometry.noteIndexForWhiteKey(white))
                }
            }
        }

        if BananaJamLayout.control(.playPause).rect.contains(point) {
            return .playPause
        }

        if BananaJamLayout.control(.memoryIn).rect.contains(point) {
            return .memoryIn
        }
        if BananaJamLayout.control(.memoryOut).rect.contains(point) {
            return .memoryOut
        }

        let powerIDs: [BananaJamControlID] = [.powerSwitch, .powerLamp]
        for id in powerIDs {
            if BananaJamLayout.control(id).rect.contains(point) {
                return id == .powerLamp ? .powerLamp : .powerSwitch
            }
        }

        let sliderMap: [(BananaJamControlID, Target)] = [
            (.wave, .wave), (.tune, .tune), (.cutoff, .cutoff), (.volume, .volume),
        ]
        for (id, target) in sliderMap {
            if BananaJamLayout.control(id).rect.contains(point) { return target }
        }

        let fxButtons: [(BananaJamControlID, SynthFXSwitch)] = [
            (.fxBtnClean, .clean), (.fxBtnGrit, .grit), (.fxBtnFuzz, .fuzz),
            (.fxBtnWah, .wah), (.fxBtnChorus, .chorus), (.fxBtnEcho, .echo),
        ]
        for (id, sw) in fxButtons {
            if BananaJamLayout.control(id).rect.contains(point) {
                return .fxSwitch(sw)
            }
        }

        if BananaJamLayout.control(.tempo).rect.contains(point) {
            return .tempo
        }

        let rowColumn = BananaJamLayout.control(.rowButtons).rect
        if rowColumn.contains(point) {
            for row in 0..<4 {
                if BananaJamGeometry.rowButtonRect(row: row, column: rowColumn).contains(point) {
                    return .rowButton(row: row)
                }
            }
        }

        let bay = BananaJamLayout.control(.sequencerBay).rect
        if bay.contains(point) {
            for row in 0..<4 {
                for step in 0..<16 {
                    if BananaJamGeometry.stepPadRect(row: row, step: step, bay: bay).contains(point) {
                        return .step(row: row, step: step)
                    }
                }
            }
        }

        let wells: [BananaJamControlID] = [.bassWell, .snareWell, .hhWell, .effectWell]
        for (row, id) in wells.enumerated() {
            if BananaJamLayout.control(id).rect.contains(point) {
                return .abWell(row: row)
            }
        }

        return nil
    }

    /// Off paints the current brush. Any lit pad (A or B) turns off, regardless of brush.
    static func paintStep(_ current: StepState, with paint: PaintSound) -> StepState {
        switch current {
        case .off:
            return paint == .a ? .a : .b
        case .a, .b:
            return .off
        }
    }

    static func horizontalNormalized(point: CGPoint, in module: CGRect) -> Double {
        let inset: CGFloat = 8
        let travel = max(1, module.width - inset * 2)
        let x = point.x - module.minX - inset
        return Double(max(0, min(1, x / travel)))
    }

    /// 0 = bottom (60 BPM), 1 = top (200 BPM).
    static func verticalNormalized(point: CGPoint, in module: CGRect) -> Double {
        let inset: CGFloat = 10
        let travel = max(1, module.height - inset * 2)
        let y = point.y - module.minY - inset
        return Double(max(0, min(1, 1 - y / travel)))
    }

    static func applyHorizontalSlider(
        _ target: Target,
        normalized: Double,
        to state: inout BananaJamState
    ) {
        let t = max(0, min(1, normalized))
        switch target {
        case .wave:
            let idx = Int((t * 2).rounded())
            state.wave = [.triangle, .saw, .square][min(2, max(0, idx))]
        case .tune:
            state.tuneSemitones = Int((t * 24).rounded()) - 12
        case .cutoff:
            state.cutoff = t
        case .volume:
            state.masterVolume = t
        default:
            break
        }
    }

    static func applyTempo(normalized: Double, to state: inout BananaJamState) {
        let t = max(0, min(1, normalized))
        state.tempoBPM = (60 + t * 140).rounded()
    }

    static func applySwing(normalized: Double, to state: inout BananaJamState) {
        // 50% ... ~66%
        let t = max(0, min(1, normalized))
        state.swing = 0.50 + t * 0.16
    }

    static func controlID(for target: Target) -> BananaJamControlID? {
        switch target {
        case .wave: return .wave
        case .tune: return .tune
        case .cutoff: return .cutoff
        case .volume: return .volume
        case .tempo: return .tempo
        default: return nil
        }
    }
}
