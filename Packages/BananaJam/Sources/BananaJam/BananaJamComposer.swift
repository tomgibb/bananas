import AppKit

/// Draws live sprites into calibrated faceplate regions (design-space coordinates).
enum BananaJamComposer {
    static func draw(
        state: BananaJamState,
        playPausePressed: Bool = false,
        memoryInPressed: Bool = false,
        memoryOutPressed: Bool = false,
        controls: [BananaJamControlID: RegisteredControl] = BananaJamLayout.controls,
        in designBounds: CGRect
    ) {
        // designBounds is the faceplate dest in view coords; callers transform first.
        // This helper draws in the current graphics context assuming identity = design space.
        _ = designBounds
        drawABSwitches(state: state, controls: controls)
        drawSequencer(state: state, controls: controls)
        drawRowButtons(state: state, controls: controls)
        drawTempo(state: state, controls: controls)
        drawMemory(
            state: state,
            inPressed: memoryInPressed,
            outPressed: memoryOutPressed,
            controls: controls
        )
        drawPlayPause(state: state, pressed: playPausePressed, controls: controls)
        drawLowerSliders(state: state, controls: controls)
        drawFXSwitches(state: state, controls: controls)
        drawPower(state: state, controls: controls)
        drawKeyboard(state: state, controls: controls)
    }

    private static func rect(_ id: BananaJamControlID, in controls: [BananaJamControlID: RegisteredControl]) -> CGRect {
        controls[id]?.rect ?? BananaJamLayout.control(id).rect
    }

    private static func drawABSwitches(
        state: BananaJamState,
        controls: [BananaJamControlID: RegisteredControl]
    ) {
        let ids: [BananaJamControlID] = [.bassWell, .snareWell, .hhWell, .effectWell]
        for (row, id) in ids.enumerated() {
            let well = rect(id, in: controls)
            let paint = state.lanes[row].paintSound
            let knobRect = BananaJamGeometry.abKnobRect(in: well, paint: paint)
            drawFitted(BananaJamSprites.abThumb, in: knobRect, mode: .fill)
        }
    }

    private static func drawSequencer(
        state: BananaJamState,
        controls: [BananaJamControlID: RegisteredControl]
    ) {
        let bay = rect(.sequencerBay, in: controls)
        for row in 0..<4 {
            let lane = state.lanes[row]
            let dim: CGFloat = lane.fx.isSilent ? 0.35 : 1
            for step in 0..<16 {
                let pad = BananaJamGeometry.stepPadRect(row: row, step: step, bay: bay)
                let image = BananaJamSprites.step(lane.steps[step])
                drawFitted(image, in: pad, opacity: dim)
            }
        }
        if let head = state.playheadStep, (0..<16).contains(head) {
            for row in 0..<4 {
                let pad = BananaJamGeometry.stepPadRect(row: row, step: head, bay: bay)
                NSColor(calibratedRed: 1, green: 0.85, blue: 0.2, alpha: 0.28).setFill()
                pad.insetBy(dx: -1, dy: -1).fill()
            }
        }
    }

    private static func drawRowButtons(
        state: BananaJamState,
        controls: [BananaJamControlID: RegisteredControl]
    ) {
        let column = rect(.rowButtons, in: controls)
        let lightTemplate = rect(.rowButtonLight, in: controls)
        for row in 0..<4 {
            let buttonRect = BananaJamGeometry.rowButtonRect(row: row, column: column)
            let fx = state.lanes[row].fx
            let image = BananaJamSprites.button(on: fx != .off)
            drawFitted(image, in: buttonRect)
            if let tint = BananaJamSprites.laneFXTint(fx) {
                let light = BananaJamGeometry.rowButtonLightRect(
                    row: row,
                    column: column,
                    lightTemplate: lightTemplate
                )
                tint.setFill()
                let path = NSBezierPath(roundedRect: light, xRadius: 2, yRadius: 2)
                path.fill()
            }
        }
    }

    private static func drawTempo(
        state: BananaJamState,
        controls: [BananaJamControlID: RegisteredControl]
    ) {
        let module = rect(.tempo, in: controls)
        let thumb = BananaJamSprites.thumbVertical
        let size = thumbDesignSize(thumb, maxHeight: 48, maxWidth: 36)
        let thumbRect = BananaJamGeometry.verticalThumbRect(
            in: module,
            value: state.tempoNormalized,
            thumbSize: size
        )
        drawFitted(thumb, in: thumbRect, mode: .fill)
    }

    private static func drawPlayPause(
        state: BananaJamState,
        pressed: Bool,
        controls: [BananaJamControlID: RegisteredControl]
    ) {
        let playRect = rect(.playPause, in: controls)
        drawFitted(
            BananaJamSprites.playPause(isPlaying: state.isPlaying, pressed: pressed),
            in: playRect,
            mode: .fill
        )
    }

    private static func drawMemory(
        state: BananaJamState,
        inPressed: Bool,
        outPressed: Bool,
        controls: [BananaJamControlID: RegisteredControl]
    ) {
        let inRect = rect(.memoryIn, in: controls)
        drawFitted(BananaJamSprites.button(on: inPressed), in: inRect)

        let outRect = rect(.memoryOut, in: controls)
        let hasMemory = state.patternMemory != nil
        // Lit when a pattern is saved; pressed art while clicking.
        drawFitted(BananaJamSprites.button(on: hasMemory || outPressed), in: outRect)
        if hasMemory {
            let light = rect(.memoryOutLight, in: controls)
            NSColor(calibratedRed: 0.35, green: 0.95, blue: 0.45, alpha: 0.55).setFill()
            NSBezierPath(roundedRect: light, xRadius: 2, yRadius: 2).fill()
        }
    }

    private static func drawLowerSliders(
        state: BananaJamState,
        controls: [BananaJamControlID: RegisteredControl]
    ) {
        let pairs: [(BananaJamControlID, Double)] = [
            (.wave, state.waveNormalized),
            (.tune, state.tuneNormalized),
            (.cutoff, state.cutoff),
            (.volume, state.masterVolume),
        ]
        let thumb = BananaJamSprites.thumbHorizontal
        let size = thumbDesignSize(thumb, maxHeight: 36, maxWidth: 52)
        for (id, value) in pairs {
            let module = rect(id, in: controls)
            let thumbRect = BananaJamGeometry.horizontalThumbRect(in: module, value: value, thumbSize: size)
            drawFitted(thumb, in: thumbRect, mode: .fill)
        }
    }

    private static func drawFXSwitches(
        state: BananaJamState,
        controls: [BananaJamControlID: RegisteredControl]
    ) {
        for sw in SynthFXSwitch.allCases {
            let cell = rect(BananaJamControlID.fxButton(for: sw), in: controls)
            let on = state.fx.isOn(sw)
            drawFitted(BananaJamSprites.button(on: on), in: cell, mode: .fill)
            if on {
                let light = rect(BananaJamControlID.fxLight(for: sw), in: controls)
                NSColor(calibratedRed: 1.0, green: 0.88, blue: 0.12, alpha: 0.9).setFill()
                NSBezierPath(roundedRect: light, xRadius: 2, yRadius: 2).fill()
            }
        }
    }

    private static func drawPower(
        state: BananaJamState,
        controls: [BananaJamControlID: RegisteredControl]
    ) {
        drawFitted(
            BananaJamSprites.lamp(on: state.isPoweredOn),
            in: rect(.powerLamp, in: controls)
        )
        drawFitted(
            BananaJamSprites.power(on: state.isPoweredOn),
            in: rect(.powerSwitch, in: controls)
        )
    }

    private static func drawKeyboard(
        state: BananaJamState,
        controls: [BananaJamControlID: RegisteredControl]
    ) {
        let bed = rect(.keyboardBed, in: controls)
        let pressed = state.pressedKeyIndex

        for white in 0..<BananaJamState.whiteKeyCount {
            let note = BananaJamGeometry.noteIndexForWhiteKey(white)
            let down = pressed == note
            let image = down ? BananaJamSprites.keyWhiteDown : BananaJamSprites.keyWhiteUp
            let keyRect = BananaJamGeometry.whiteKeyRect(index: white, bed: bed)
            drawFitted(image, in: keyRect, mode: .fill)
        }

        for (note, keyRect) in BananaJamGeometry.blackKeys(bed: bed) {
            let down = pressed == note
            let image = down ? BananaJamSprites.keyBlackDown : BananaJamSprites.keyBlackUp
            drawFitted(image, in: keyRect, mode: .fill)
        }
    }

    private enum FitMode {
        case contain
        case fill
    }

    private static func drawFitted(
        _ image: NSImage?,
        in rect: CGRect,
        mode: FitMode = .contain,
        opacity: CGFloat = 1
    ) {
        guard let image, rect.width > 0, rect.height > 0 else { return }
        let imgSize = image.size
        guard imgSize.width > 0, imgSize.height > 0 else { return }

        let dest: CGRect
        switch mode {
        case .fill:
            dest = rect
        case .contain:
            let scale = min(rect.width / imgSize.width, rect.height / imgSize.height)
            let w = imgSize.width * scale
            let h = imgSize.height * scale
            dest = CGRect(
                x: rect.midX - w * 0.5,
                y: rect.midY - h * 0.5,
                width: w,
                height: h
            )
        }

        image.draw(
            in: dest,
            from: .zero,
            operation: .sourceOver,
            fraction: opacity,
            respectFlipped: true,
            hints: [.interpolation: NSImageInterpolation.high]
        )
    }

    private static func thumbDesignSize(_ image: NSImage?, maxHeight: CGFloat, maxWidth: CGFloat) -> CGSize {
        guard let image, image.size.height > 0 else {
            return CGSize(width: maxWidth * 0.6, height: maxHeight * 0.6)
        }
        let aspect = image.size.width / image.size.height
        var h = maxHeight
        var w = h * aspect
        if w > maxWidth {
            w = maxWidth
            h = w / aspect
        }
        return CGSize(width: w, height: h)
    }
}
