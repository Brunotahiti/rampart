import CoreGraphics
import GameController

/// Manette de jeu et clavier : un curseur se déplace sur le plateau et remplace le doigt.
/// Manette : stick ou croix = curseur, A = valider, X = pivoter, B = annuler, Y = marteau,
/// R1 = canon suivant, L1 = terminer, Menu = pause.
/// Clavier : flèches, Espace ou Entrée, R, Z, H, Tab, F, Échap.
final class ControllerInput {
    enum Action {
        case confirm, rotate, undo, toggleTool, nextCannon, finish, pause
    }

    private(set) var isActive = false
    private(set) var moved = false
    var cursor = CGPoint(x: 6.5, y: 5.5)
    private var held = Set<Action>()

    func deactivate() {
        isActive = false
    }

    func poll(_ dt: Double) -> [Action] {
        var dx = 0.0, dy = 0.0
        var down = Set<Action>()

        if let pad = GCController.current?.extendedGamepad {
            dx += Double(pad.leftThumbstick.xAxis.value) + Double(pad.dpad.xAxis.value)
            dy += Double(pad.leftThumbstick.yAxis.value) + Double(pad.dpad.yAxis.value)
            if pad.buttonA.isPressed { down.insert(.confirm) }
            if pad.buttonX.isPressed { down.insert(.rotate) }
            if pad.buttonB.isPressed { down.insert(.undo) }
            if pad.buttonY.isPressed { down.insert(.toggleTool) }
            if pad.rightShoulder.isPressed { down.insert(.nextCannon) }
            if pad.leftShoulder.isPressed { down.insert(.finish) }
            if pad.buttonMenu.isPressed { down.insert(.pause) }
        }
        if let keys = GCKeyboard.coalesced?.keyboardInput {
            func pressed(_ code: GCKeyCode) -> Bool { keys.button(forKeyCode: code)?.isPressed ?? false }
            if pressed(.leftArrow) { dx -= 1 }
            if pressed(.rightArrow) { dx += 1 }
            if pressed(.downArrow) { dy -= 1 }
            if pressed(.upArrow) { dy += 1 }
            if pressed(.spacebar) || pressed(.returnOrEnter) { down.insert(.confirm) }
            if pressed(.keyR) { down.insert(.rotate) }
            if pressed(.keyZ) { down.insert(.undo) }
            if pressed(.keyH) { down.insert(.toggleTool) }
            if pressed(.tab) { down.insert(.nextCannon) }
            if pressed(.keyF) { down.insert(.finish) }
            if pressed(.escape) { down.insert(.pause) }
        }

        dx = max(-1, min(1, dx))
        dy = max(-1, min(1, dy))
        moved = abs(dx) > 0.15 || abs(dy) > 0.15
        if moved {
            isActive = true
            cursor.x = max(0.5, min(Double(Board.cols) - 0.5, cursor.x + dx * 7 * dt))
            cursor.y = max(0.5, min(Double(Board.rows) - 0.5, cursor.y + dy * 7 * dt))
        }
        // Une action ne part qu'à l'appui, pas tant que la touche reste enfoncée.
        let fresh = down.subtracting(held)
        held = down
        if !fresh.isEmpty { isActive = true }
        return Array(fresh)
    }
}
