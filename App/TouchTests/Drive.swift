import XCTest

/// Lets somebody without hands use the app: reads commands from a folder and touches the simulator for them. It needs no unlocked
/// Mac. `DRIVE` names the folder; `in` holds one command per line, and each answer goes to `out`. Without it nothing happens.
@MainActor final class Drive: XCTestCase {
    func testDrive() throws {
        guard let path = ProcessInfo.processInfo.environment["DRIVE"] else { throw XCTSkip("nobody drives") }
        let folder = URL(filePath: path), input = folder.appending(path: "in"), output = folder.appending(path: "out")
        let app = XCUIApplication()
        func at(_ x: String, _ y: String) -> XCUICoordinate { app.coordinate(withNormalizedOffset: CGVector(dx: Double(x) ?? 0.5, dy: Double(y) ?? 0.5)) }
        var screen: CGRect { app.frame }
        func all() -> [any XCUIElementSnapshot] {
            guard let top = try? app.snapshot() else { return [] }
            var out: [any XCUIElementSnapshot] = [], left: [any XCUIElementSnapshot] = [top]
            while let e = left.popLast() { out.append(e); left += e.children.reversed() }
            return Array(out.dropFirst())
        }
        func do_(_ line: String) -> String {
            let w = line.split(separator: " ").map(String.init), rest = w.dropFirst().joined(separator: " ")
            switch w.first {
            case "launch": app.launchArguments = ["-demo", "YES"] + rest.split(separator: "|").map(String.init); app.launch(); return "launched"
            case "tap":
                if w.count == 3, Double(w[1]) != nil, Double(w[2]) != nil { at(w[1], w[2]).tap(); return "tapped" }
                // One look at everything is faster than asking each element. The smallest match is the button, not the list around it.
                let e = all().filter { $0.label.hasPrefix(rest) && screen.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) }.min { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }
                guard let e else { return "nothing to tap called \(rest)" }
                app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: e.frame.midX - app.frame.minX, dy: e.frame.midY - app.frame.minY)).tap(); return "tapped \(e.label) at \(e.frame)"
            case "hold" where w.count == 4: at(w[1], w[2]).press(forDuration: Double(w[3]) ?? 1); return "held"
            case "drag" where w.count >= 5: at(w[1], w[2]).press(forDuration: w.count > 5 ? Double(w[5]) ?? 0.05 : 0.05, thenDragTo: at(w[3], w[4]), withVelocity: .default, thenHoldForDuration: 0.1); return "dragged"
            // Typing into nothing would end the test.
            case "type": guard app.keyboards.firstMatch.waitForExistence(timeout: 2) else { return "no keyboard is up, nothing typed" }; app.typeText(rest); return "typed"
            case "swipe" where w.count == 4: at(w[2], w[3]).press(forDuration: 0.02, thenDragTo: at(String((Double(w[2]) ?? 0.5) + (w[1] == "left" ? -0.3 : 0.3)), w[3]), withVelocity: 700, thenHoldForDuration: 0); return "swiped"
            case "turn": XCUIDevice.shared.orientation = rest == "side" ? .landscapeLeft : .portrait; return "turned"
            case "list": return all().filter { !$0.label.isEmpty && screen.intersects($0.frame) }.prefix(200).map { "\($0.elementType.rawValue) “\($0.label)” \($0.frame)" }.joined(separator: "\n")
            case "shot": try? app.screenshot().pngRepresentation.write(to: folder.appending(path: rest + ".png")); return "saved \(rest).png"
            case "wait": usleep(UInt32((Double(rest) ?? 1) * 1_000_000)); return "waited"
            default: return "don't know “\(line)”"
            }
        }
        continueAfterFailure = true
        try "ready".write(to: output, atomically: true, encoding: .utf8)
        while true {
            guard let text = try? String(contentsOf: input, encoding: .utf8) else { usleep(150_000); continue }
            try? FileManager.default.removeItem(at: input)
            var said: [String] = []
            for line in text.split(separator: "\n").map(String.init) {
                if line == "quit" { return }
                said.append("> \(line)\n" + do_(line))
            }
            try? said.joined(separator: "\n").write(to: output, atomically: true, encoding: .utf8)
        }
    }
}
