import Carbon
import CoreGraphics

enum PetPaw: String {
    case left, right

    var opposite: Self { self == .left ? .right : .left }
}

struct PetKeyboard {
    struct Key: Equatable {
        let rect: CGRect
        let paw: PetPaw?

        func contact(for paw: PetPaw) -> CGPoint {
            // The space bar is long enough for either paw to reach its near end.
            let x = self.paw == nil ? rect.minX + rect.width * (paw == .left ? 0.23 : 0.77) : rect.midX
            return CGPoint(x: x, y: rect.minY + 8)
        }
    }

    static let chassis = CGRect(x: 188, y: 1002, width: 828, height: 176)
    static let keyTravel: CGFloat = 5

    let keys: [Key]
    private let bindings: [UInt16: Key]
    private let leftFallback: Key
    private let rightFallback: Key

    init() {
        var keys: [Key] = []
        var bindings: [UInt16: Key] = [:]

        @discardableResult
        func add(_ codes: [Int], _ width: CGFloat, _ paw: PetPaw?, at x: CGFloat, y: CGFloat) -> Key {
            let key = Key(rect: CGRect(x: x, y: y, width: width - 7, height: 28), paw: paw)
            keys.append(key)
            for code in codes { bindings[UInt16(code)] = key }
            return key
        }

        // The number row shares the corresponding columns of this miniature letter keyboard.
        let top = [[kVK_ANSI_Q, kVK_ANSI_1], [kVK_ANSI_W, kVK_ANSI_2], [kVK_ANSI_E, kVK_ANSI_3],
                   [kVK_ANSI_R, kVK_ANSI_4], [kVK_ANSI_T, kVK_ANSI_5], [kVK_ANSI_Y, kVK_ANSI_6],
                   [kVK_ANSI_U, kVK_ANSI_7], [kVK_ANSI_I, kVK_ANSI_8], [kVK_ANSI_O, kVK_ANSI_9],
                   [kVK_ANSI_P, kVK_ANSI_0]]
        let home = [kVK_ANSI_A, kVK_ANSI_S, kVK_ANSI_D, kVK_ANSI_F, kVK_ANSI_G, kVK_ANSI_H,
                    kVK_ANSI_J, kVK_ANSI_K, kVK_ANSI_L, kVK_ANSI_Semicolon, kVK_ANSI_Quote]
        let bottom = [kVK_ANSI_Z, kVK_ANSI_X, kVK_ANSI_C, kVK_ANSI_V, kVK_ANSI_B, kVK_ANSI_N,
                      kVK_ANSI_M, kVK_ANSI_Comma, kVK_ANSI_Period, kVK_ANSI_Slash]

        leftFallback = add([kVK_Tab, kVK_Escape, kVK_ANSI_Grave], 68, .left, at: 221, y: 1020)
        for (column, codes) in top.enumerated() {
            add(codes, 55, column < 5 ? .left : .right, at: 289 + CGFloat(column) * 55, y: 1020)
        }
        add([kVK_ANSI_LeftBracket, kVK_ANSI_Minus], 45, .right, at: 839, y: 1020)
        add([kVK_ANSI_RightBracket, kVK_ANSI_Equal], 45, .right, at: 884, y: 1020)
        rightFallback = add([kVK_Delete, kVK_ForwardDelete], 59, .right, at: 929, y: 1020)

        add([kVK_CapsLock], 82, .left, at: 221, y: 1056)
        for (column, code) in home.enumerated() {
            add([code], 55, column < 5 ? .left : .right, at: 303 + CGFloat(column) * 55, y: 1056)
        }
        add([kVK_Return, kVK_ANSI_KeypadEnter, kVK_ANSI_Backslash], 80, .right, at: 908, y: 1056)

        add([kVK_Shift, kVK_ISO_Section], 109, .left, at: 221, y: 1092)
        for (column, code) in bottom.enumerated() {
            add([code], 55, column < 5 ? .left : .right, at: 330 + CGFloat(column) * 55, y: 1092)
        }
        add([kVK_RightShift], 108, .right, at: 880, y: 1092)

        add([kVK_Control, kVK_Function], 70, .left, at: 221, y: 1128)
        add([kVK_Option], 64, .left, at: 291, y: 1128)
        add([kVK_Command], 73, .left, at: 355, y: 1128)
        add([kVK_Space], 290, nil, at: 428, y: 1128)
        add([kVK_RightCommand, kVK_RightOption, kVK_RightControl], 70, .right, at: 718, y: 1128)
        add([kVK_LeftArrow], 50, .right, at: 788, y: 1128)
        add([kVK_UpArrow], 50, .right, at: 838, y: 1128)
        add([kVK_DownArrow], 50, .right, at: 888, y: 1128)
        add([kVK_RightArrow], 50, .right, at: 938, y: 1128)

        self.keys = keys
        self.bindings = bindings
    }

    func key(for code: UInt16, fallback paw: PetPaw) -> Key {
        bindings[code] ?? (paw == .left ? leftFallback : rightFallback)
    }
}
