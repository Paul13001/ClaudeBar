// ClaudeBar — ta conso Claude Code en direct sur la Touch Bar (et dans la barre des menus).
// Lit uniquement les fichiers locaux de Claude Code (~/.claude/projects/**/*.jsonl).
// Aucun réseau, aucun jeton de connexion.

import AppKit
import ImageIO
import ServiceManagement
import UserNotifications
import Darwin
import Carbon.HIToolbox

// MARK: - Thème

enum Theme {
    static let orange = NSColor(srgbRed: 0.851, green: 0.467, blue: 0.341, alpha: 1)
    static let orangeLight = NSColor(srgbRed: 0.95, green: 0.62, blue: 0.48, alpha: 1)
    static let card = NSColor(white: 1, alpha: 0.10)
    static let track = NSColor(white: 1, alpha: 0.16)
    static let dim = NSColor(white: 1, alpha: 0.55)
    static let green = NSColor(srgbRed: 0.36, green: 0.86, blue: 0.52, alpha: 1)
    static let red = NSColor(srgbRed: 0.95, green: 0.38, blue: 0.35, alpha: 1)
}

/// Le « soleil » Claude dessiné en vectoriel.
/// Symbole officiel Claude (Wikimedia Commons, CC0) : un seul tracé SVG, viewBox 100×100.
enum ClaudeLogo {
    static let svgPath = "m19.6 66.5 19.7-11 .3-1-.3-.5h-1l-3.3-.2-11.2-.3L14 53l-9.5-.5-2.4-.5L0 49l.2-1.5 2-1.3 2.9.2 6.3.5 9.5.6 6.9.4L38 49.1h1.6l.2-.7-.5-.4-.4-.4L29 41l-10.6-7-5.6-4.1-3-2-1.5-2-.6-4.2 2.7-3 3.7.3.9.2 3.7 2.9 8 6.1L37 36l1.5 1.2.6-.4.1-.3-.7-1.1L33 25l-6-10.4-2.7-4.3-.7-2.6c-.3-1-.4-2-.4-3l3-4.2L28 0l4.2.6L33.8 2l2.6 6 4.1 9.3L47 29.9l2 3.8 1 3.4.3 1h.7v-.5l.5-7.2 1-8.7 1-11.2.3-3.2 1.6-3.8 3-2L61 2.6l2 2.9-.3 1.8-1.1 7.7L59 27.1l-1.5 8.2h.9l1-1.1 4.1-5.4 6.9-8.6 3-3.5L77 13l2.3-1.8h4.3l3.1 4.7-1.4 4.9-4.4 5.6-3.7 4.7-5.3 7.1-3.2 5.7.3.4h.7l12-2.6 6.4-1.1 7.6-1.3 3.5 1.6.4 1.6-1.4 3.4-8.2 2-9.6 2-14.3 3.3-.2.1.2.3 6.4.6 2.8.2h6.8l12.6 1 3.3 2 1.9 2.7-.3 2-5.1 2.6-6.8-1.6-16-3.8-5.4-1.3h-.8v.4l4.6 4.5 8.3 7.5L89 80.1l.5 2.4-1.3 2-1.4-.2-9.2-7-3.6-3-8-6.8h-.5v.7l1.8 2.7 9.8 14.7.5 4.5-.7 1.4-2.6 1-2.7-.6-5.8-8-6-9-4.7-8.2-.5.4-2.9 30.2-1.3 1.5-3 1.2-2.5-2-1.4-3 1.4-6.2 1.6-8 1.3-6.4 1.2-7.9.7-2.6v-.2H49L43 72l-9 12.3-7.2 7.6-1.7.7-3-1.5.3-2.8L24 86l10-12.8 6-7.9 4-4.6-.1-.5h-.3L17.2 77.4l-4.7.6-2-2 .2-3 1-1 8-5.5Z"

    /// Le tracé en coordonnées 0…100, y vers le bas (comme le SVG).
    static let path: NSBezierPath = parse(svgPath)

    private static func parse(_ d: String) -> NSBezierPath {
        // découpe en commandes et nombres (gère « .3-1 », « -.3-.5 »…)
        var tokens: [String] = []
        var num = ""
        func flush() { if !num.isEmpty { tokens.append(num); num = "" } }
        for ch in d {
            if ch.isLetter && ch != "e" { flush(); tokens.append(String(ch)) }
            else if ch == "-" { if num.last == "e" { num.append(ch) } else { flush(); num = "-" } }
            else if ch == "." { if num.contains(".") { flush(); num = "." } else { num.append(ch) } }
            else if ch == " " || ch == "," { flush() }
            else { num.append(ch) }
        }
        flush()

        let p = NSBezierPath()
        var cur = NSPoint.zero, start = NSPoint.zero
        var cmd = "M"
        var i = 0
        func n() -> CGFloat { defer { i += 1 }; return CGFloat(Double(tokens[i]) ?? 0) }
        while i < tokens.count {
            if let c = tokens[i].first, c.isLetter { cmd = tokens[i]; i += 1; if cmd == "Z" || cmd == "z" { p.close(); cur = start; continue } }
            let rel = cmd == cmd.lowercased()
            switch cmd.uppercased() {
            case "M":
                let x = n(), y = n()
                cur = rel ? NSPoint(x: cur.x + x, y: cur.y + y) : NSPoint(x: x, y: y)
                p.move(to: cur); start = cur
                cmd = rel ? "l" : "L" // les paires suivantes sont des lignes
            case "L":
                let x = n(), y = n()
                cur = rel ? NSPoint(x: cur.x + x, y: cur.y + y) : NSPoint(x: x, y: y)
                p.line(to: cur)
            case "H":
                let x = n(); cur.x = rel ? cur.x + x : x; p.line(to: cur)
            case "V":
                let y = n(); cur.y = rel ? cur.y + y : y; p.line(to: cur)
            case "C":
                let x1 = n(), y1 = n(), x2 = n(), y2 = n(), x = n(), y = n()
                let o = rel ? cur : .zero
                let c1 = NSPoint(x: o.x + x1, y: o.y + y1), c2 = NSPoint(x: o.x + x2, y: o.y + y2)
                cur = NSPoint(x: o.x + x, y: o.y + y)
                p.curve(to: cur, controlPoint1: c1, controlPoint2: c2)
            default:
                i += 1
            }
        }
        return p
    }
}

/// Le logo Claude, dessiné à la taille voulue.
func sparkImage(size: CGFloat, color: NSColor = Theme.orange, liveDot: Bool = false) -> NSImage {
    let img = NSImage(size: NSSize(width: size, height: size), flipped: true) { r in
        let p = ClaudeLogo.path.copy() as! NSBezierPath
        var t = AffineTransform()
        t.translate(x: r.minX, y: r.minY)
        t.scale(r.width / 100)
        p.transform(using: t)
        color.setFill()
        p.fill()
        if liveDot {
            let d = size * 0.34
            Theme.green.setFill()
            NSBezierPath(ovalIn: NSRect(x: r.maxX - d, y: r.minY, width: d, height: d)).fill()
        }
        return true
    }
    img.isTemplate = false
    return img
}

// MARK: - Formatage (fr)

enum Fmt {
    private static func comma(_ s: String) -> String { s.replacingOccurrences(of: ".", with: ",") }

    static func cost(_ v: Double) -> String {
        if v >= 100 { return String(format: "%.0f $", v) }
        if v >= 10 { return comma(String(format: "%.1f $", v)) }
        return comma(String(format: "%.2f $", v))
    }

    static func count(_ n: Int) -> String {
        let d = Double(n)
        if d >= 1e9 { return comma(String(format: "%.1f G", d / 1e9)) }
        if d >= 1e6 { return comma(String(format: "%.1f M", d / 1e6)) }
        if d >= 1e4 { return String(format: "%.0f k", d / 1e3) }
        if d >= 1e3 { return comma(String(format: "%.1f k", d / 1e3)) }
        return "\(n)"
    }

    private static let hm: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "HH:mm"; return f
    }()
    static func clock(_ d: Date) -> String { hm.string(from: d) }

    static func duration(_ s: TimeInterval) -> String {
        let m = max(0, Int(s / 60))
        if m < 60 { return "\(m) min" }
        return String(format: "%d h %02d", m / 60, m % 60)
    }

    static func ago(_ d: Date?) -> String {
        guard let d else { return "jamais" }
        let s = Date().timeIntervalSince(d)
        if s < 60 { return "à l'instant" }
        if s < 3600 { return "il y a \(Int(s / 60)) min" }
        if s < 86400 { return "il y a \(Int(s / 3600)) h" }
        return "il y a \(Int(s / 86400)) j"
    }

    /// claude-opus-5-5 → « Opus 5.5 », claude-3-5-sonnet-20241022 → « Sonnet 3.5 »
    static func model(_ id: String) -> String {
        let parts = id.replacingOccurrences(of: "claude-", with: "")
            .split(separator: "-").map(String.init)
            .filter { !($0.count >= 8 && Int($0) != nil) }
        guard let name = parts.first(where: { Int($0) == nil }) else { return id }
        let ver = parts.filter { Int($0) != nil }.joined(separator: ".")
        return ver.isEmpty ? name.capitalized : "\(name.capitalized) \(ver)"
    }
}

// MARK: - Tarifs (équivalent API, $ par million de tokens)

struct Price { let input: Double, output: Double, cacheRead: Double }

func price(for model: String) -> Price {
    let m = model.lowercased()
    if m.contains("fable-5-2") || m.contains("mythos-5-2") { return Price(input: 8, output: 40, cacheRead: 0.20) }
    if m.contains("fable") || m.contains("mythos") { return Price(input: 10, output: 50, cacheRead: 1.0) }
    if m.contains("opus-5-5") { return Price(input: 4, output: 20, cacheRead: 0.20) }
    if m.contains("opus-4-1") || m.contains("opus-4-2025") || m.contains("3-opus") {
        return Price(input: 15, output: 75, cacheRead: 1.5)
    }
    if m.contains("opus") { return Price(input: 5, output: 25, cacheRead: 0.5) }
    if m.contains("sonnet-5-5") { return Price(input: 2, output: 10, cacheRead: 0.10) }
    if m.contains("sonnet-5") { return Price(input: 2, output: 10, cacheRead: 0.20) }
    if m.contains("sonnet") { return Price(input: 3, output: 15, cacheRead: 0.30) }
    if m.contains("haiku-5-5") { return Price(input: 0.10, output: 0.50, cacheRead: 0.01) }
    if m.contains("haiku") { return Price(input: 1, output: 5, cacheRead: 0.10) }
    return Price(input: 4, output: 20, cacheRead: 0.20)
}

// MARK: - Lecture des données Claude Code

struct Entry {
    let key: String
    let date: Date
    let model: String
    let input: Int, output: Int, cacheWrite: Int, cacheRead: Int
    let cost: Double
    let project: String
}

/// État du dernier tour d'une conversation (un fichier .jsonl).
struct TurnState {
    let file: URL
    let project: String
    var finishedAt: Date?      // non nil si Claude a terminé (end_turn) et attend
    var finishedID: String?    // id du message final, pour ne notifier qu'une fois
    var turnStart: Date?       // dernier message que tu as envoyé
    var turnCost = 0.0
    var model = ""
    var lastActivity: Date?    // dernière ligne (toi ou Claude)
    var lastTool: String?      // dernier outil utilisé par Claude dans ce tour
    var contextTokens = 0      // taille du contexte au dernier message
    var prompts: [Date: String] = [:] // tes messages courts (pour les « fréquents »)
    var cwd: String?
    /// Claude est en plein travail sur ce tour
    var isWorking: Bool { finishedAt == nil && turnStart != nil }
}

final class UsageStore {
    private var cache: [URL: (mtime: Date, entries: [Entry], turn: TurnState)] = [:]
    private(set) var turns: [TurnState] = []
    private let isoFrac: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private let iso = ISO8601DateFormatter()

    private var roots: [URL] {
        let fm = FileManager.default
        var r: [URL] = []
        if let env = ProcessInfo.processInfo.environment["CLAUDE_CONFIG_DIR"] {
            for p in env.split(separator: ",") {
                r.append(URL(fileURLWithPath: String(p)).appendingPathComponent("projects"))
            }
        }
        let home = fm.homeDirectoryForCurrentUser
        r.append(home.appendingPathComponent(".claude/projects"))
        r.append(home.appendingPathComponent(".config/claude/projects"))
        return r.filter { fm.fileExists(atPath: $0.path) }
    }

    func entries(since: Date) -> [Entry] {
        var all: [Entry] = []
        var turnList: [TurnState] = []
        defer { turns = turnList }
        var live = Set<URL>()
        for root in roots {
            guard let en = FileManager.default.enumerator(
                at: root, includingPropertiesForKeys: [.contentModificationDateKey]) else { continue }
            for case let url as URL in en where url.pathExtension == "jsonl" {
                let mtime = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
                    .contentModificationDate ?? .distantPast
                if mtime < since { continue }
                live.insert(url)
                if let c = cache[url], c.mtime == mtime { all += c.entries; turnList.append(c.turn); continue }
                let (parsed, turn) = parse(url)
                cache[url] = (mtime, parsed, turn)
                all += parsed
                turnList.append(turn)
            }
        }
        cache = cache.filter { live.contains($0.key) }
        var seen = Set<String>()
        return all
            .filter { $0.date >= since && seen.insert($0.key).inserted }
            .sorted { $0.date < $1.date }
    }

    private func int(_ v: Any?) -> Int { (v as? NSNumber)?.intValue ?? 0 }

    private func parse(_ url: URL) -> ([Entry], TurnState) {
        var turn = TurnState(file: url, project: "?")
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return ([], turn) }
        let needle = Data("\"usage\"".utf8)
        let promptNeedle = Data("\"role\":\"user\",\"content\":\"".utf8)
        var out: [Entry] = []
        var project = "?"
        var lastPrompt: Date?
        var lastIsAssistant = false
        var lastStop: String?
        var lastID: String?
        var lastAssistantDate: Date?
        var lastToolName: String?
        var lastContext = 0
        var prompts: [Date: String] = [:]
        var lastCwd: String?
        var start = data.startIndex
        while start < data.endIndex {
            let end = data[start...].firstIndex(of: 0x0A) ?? data.endIndex
            let line = data[start..<end]
            start = end + 1
            // Message que tu as tapé → nouveau tour
            if line.range(of: promptNeedle) != nil,
               let obj = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
               (obj["isSidechain"] as? Bool) != true,
               let ts = obj["timestamp"] as? String, let d = isoFrac.date(from: ts) ?? iso.date(from: ts) {
                lastPrompt = d
                lastIsAssistant = false
                lastToolName = nil
                if let m = obj["message"] as? [String: Any], let t = m["content"] as? String {
                    let s = t.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !s.isEmpty, s.count <= 60, !s.hasPrefix("<"), !s.hasPrefix("["), !s.hasPrefix("@") { prompts[d] = s }
                }
                continue
            }
            guard line.range(of: needle) != nil,
                  let obj = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
                  let msg = obj["message"] as? [String: Any],
                  let usage = msg["usage"] as? [String: Any],
                  let model = msg["model"] as? String, !model.hasPrefix("<"),
                  let ts = obj["timestamp"] as? String,
                  let date = isoFrac.date(from: ts) ?? iso.date(from: ts)
            else { continue }

            let input = int(usage["input_tokens"])
            let output = int(usage["output_tokens"])
            let cw = int(usage["cache_creation_input_tokens"])
            let cr = int(usage["cache_read_input_tokens"])
            var w1h = 0, w5m = cw
            if let cc = usage["cache_creation"] as? [String: Any] {
                w1h = int(cc["ephemeral_1h_input_tokens"])
                w5m = int(cc["ephemeral_5m_input_tokens"])
                if w1h + w5m == 0 { w5m = cw }
            }
            let p = price(for: model)
            var cost = (Double(input) * p.input + Double(output) * p.output + Double(cr) * p.cacheRead
                        + Double(w5m) * p.input * 1.25 + Double(w1h) * p.input * 2) / 1_000_000
            if (usage["speed"] as? String) == "fast" { cost *= 2 }

            let id = msg["id"] as? String ?? ""
            let req = obj["requestId"] as? String ?? ""
            let key = id.isEmpty ? (obj["uuid"] as? String ?? UUID().uuidString) : "\(id):\(req)"
            if let cwd = obj["cwd"] as? String { project = URL(fileURLWithPath: cwd).lastPathComponent; lastCwd = cwd }

            if (obj["isSidechain"] as? Bool) != true {
                lastIsAssistant = true
                lastStop = msg["stop_reason"] as? String
                lastID = key
                lastAssistantDate = date
                turn.model = model
                lastContext = input + cw + cr + output
                if let content = msg["content"] as? [[String: Any]],
                   let tool = content.last(where: { ($0["type"] as? String) == "tool_use" })?["name"] as? String {
                    lastToolName = tool
                }
            }
            out.append(Entry(key: key, date: date, model: model, input: input, output: output,
                             cacheWrite: cw, cacheRead: cr, cost: cost, project: project))
        }
        turn = TurnState(file: url, project: project, finishedAt: nil, finishedID: nil,
                         turnStart: lastPrompt, turnCost: 0, model: turn.model)
        turn.lastActivity = [lastPrompt, lastAssistantDate].compactMap { $0 }.max()
        turn.lastTool = lastToolName
        turn.contextTokens = lastContext
        turn.prompts = prompts
        turn.cwd = lastCwd
        if lastIsAssistant, lastStop == "end_turn" {
            turn.finishedAt = lastAssistantDate
            turn.finishedID = lastID
        }
        if let s = lastPrompt {
            var seen = Set<String>()
            turn.turnCost = out.filter { $0.date >= s && seen.insert($0.key).inserted }.reduce(0) { $0 + $1.cost }
        }
        return (out, turn)
    }
}

// MARK: - Statistiques

enum Metric: Int, CaseIterable {
    case cost, tokens, messages, output
    var label: String {
        switch self {
        case .cost: return "coût ≈ API"
        case .tokens: return "tokens"
        case .messages: return "réponses"
        case .output: return "tokens écrits"
        }
    }
}

enum Period: Int { case day, week, month
    var label: String { ["AUJOURD'HUI", "7 JOURS", "30 JOURS"][rawValue] }
    var short: String { ["24 h", "7 j", "30 j"][rawValue] }
}

struct Summary {
    var cost = 0.0, input = 0, output = 0, cacheW = 0, cacheR = 0, messages = 0
    var tokens: Int { input + output + cacheW + cacheR }
    mutating func add(_ e: Entry) {
        cost += e.cost; input += e.input; output += e.output
        cacheW += e.cacheWrite; cacheR += e.cacheRead; messages += 1
    }
    func value(_ m: Metric) -> Double {
        switch m {
        case .cost: return cost
        case .tokens: return Double(tokens)
        case .messages: return Double(messages)
        case .output: return Double(output)
        }
    }
    func text(_ m: Metric) -> String {
        switch m {
        case .cost: return Fmt.cost(cost)
        case .tokens: return Fmt.count(tokens)
        case .messages: return Fmt.count(messages)
        case .output: return Fmt.count(output)
        }
    }
}

struct Session {
    let start: Date, end: Date
    var summary = Summary()
    var last: Date
    var elapsedFraction: Double { min(1, max(0, Date().timeIntervalSince(start) / end.timeIntervalSince(start))) }
    var projectedCost: Double {
        let h = max(Date().timeIntervalSince(start), 600) / 3600
        return summary.cost / h * 5
    }
}

struct Snapshot {
    var today = Summary(), week = Summary(), month = Summary()
    var session: Session?
    var hourly = [Summary](repeating: Summary(), count: 24)
    var daily7 = [Summary](repeating: Summary(), count: 7)
    var daily30 = [Summary](repeating: Summary(), count: 30)
    var lastModel = "—"
    var lastActivity: Date?
    var topProject: String?
    var loaded = false
    var current: TurnState?     // conversation la plus récente
    var frequent: [String] = []  // tes demandes les plus fréquentes
    var projects: [(name: String, path: String)] = []  // projets récents
    var contextRatio: Double {
        guard let t = current, t.contextTokens > 0 else { return 0 }
        return Double(t.contextTokens) / Double(contextLimit(t.model))
    }

    /// Ajoute l'état en direct et les demandes fréquentes.
    mutating func attach(turns: [TurnState], commands: [Command]) {
        current = turns.filter { $0.lastActivity != nil }.max { $0.lastActivity! < $1.lastActivity! }
        func norm(_ s: String) -> String {
            s.lowercased().trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
                .replacingOccurrences(of: "é", with: "e").replacingOccurrences(of: "è", with: "e")
        }
        let known = Set(commands.compactMap { $0.text }.map(norm))
        let since = Date().addingTimeInterval(-30 * 86400)
        var counts: [String: (n: Int, last: Date, text: String)] = [:]
        for t in turns {
            for (d, p) in t.prompts where d > since {
                let k = norm(p)
                guard k.count >= 2, !known.contains(k) else { continue }
                var e = counts[k] ?? (0, .distantPast, p)
                e.n += 1
                if d > e.last { e.last = d; e.text = p }
                counts[k] = e
            }
        }
        frequent = counts.values.filter { $0.n >= 3 }.sorted { $0.n > $1.n }.prefix(6).map { $0.text }
        var latest: [String: Date] = [:]
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        for t in turns {
            guard let p = t.cwd, let d = t.lastActivity, p != home, !p.contains("/scratch-workspaces/"),
                  FileManager.default.fileExists(atPath: p) else { continue }
            latest[p] = max(latest[p] ?? .distantPast, d)
        }
        projects = latest.sorted { $0.value > $1.value }.prefix(6).map { (URL(fileURLWithPath: $0.key).lastPathComponent, $0.key) }
    }

    var isLive: Bool { lastActivity.map { Date().timeIntervalSince($0) < 120 } ?? false }

    func summary(_ p: Period) -> Summary { [today, week, month][p.rawValue] }
    func buckets(_ p: Period) -> [Summary] { [hourly, daily7, daily30][p.rawValue] }

    static func build(_ entries: [Entry], now: Date = Date()) -> Snapshot {
        var s = Snapshot()
        s.loaded = true
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        let start7 = cal.date(byAdding: .day, value: -6, to: today)!
        let start30 = cal.date(byAdding: .day, value: -29, to: today)!
        let h0 = cal.dateInterval(of: .hour, for: now)!.start.addingTimeInterval(-23 * 3600)
        var projects: [String: Double] = [:]
        var block: Session?

        for e in entries {
            let day = cal.startOfDay(for: e.date)
            if e.date >= start30 {
                s.month.add(e)
                if let i = cal.dateComponents([.day], from: start30, to: day).day, (0..<30).contains(i) { s.daily30[i].add(e) }
            }
            if e.date >= start7 {
                s.week.add(e)
                if let i = cal.dateComponents([.day], from: start7, to: day).day, (0..<7).contains(i) { s.daily7[i].add(e) }
            }
            if e.date >= today { s.today.add(e); projects[e.project, default: 0] += e.cost }
            if e.date >= h0 {
                let i = min(23, max(0, Int(e.date.timeIntervalSince(h0) / 3600)))
                s.hourly[i].add(e)
            }
            // Fenêtres de 5 h (comme les limites d'abonnement Claude)
            if var b = block, e.date < b.end, e.date.timeIntervalSince(b.last) < 5 * 3600 {
                b.summary.add(e); b.last = e.date; block = b
            } else {
                let st = cal.dateInterval(of: .hour, for: e.date)!.start
                var b = Session(start: st, end: st.addingTimeInterval(5 * 3600), last: e.date)
                b.summary.add(e); block = b
            }
            s.lastModel = e.model
            s.lastActivity = e.date
        }
        if let b = block, now < b.end { s.session = b }
        s.topProject = projects.max { $0.value < $1.value }?.key
        return s
    }
}

// MARK: - Commandes pré-écrites

struct Command: Codable {
    var label: String
    var text: String?      // texte collé dans l'app au premier plan
    var key: String?       // ou une touche : escape, return, tab, up, down, 1, 2, 3
    var send: Bool?        // appuie sur Entrée après le texte (défaut : oui)
    var selection: Bool?   // copie d'abord ce que tu as sélectionné et le colle dans Claude
}

final class CommandStore {
    static let url = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".claudebar/commands.json")
    private(set) var commands: [Command] = []
    /// Copie lisible depuis n'importe quel fil (pour exclure les commandes des « fréquents »)
    static var current: [Command] = []
    private var mtime: Date?

    // Construites à partir de ce que tu demandes le plus souvent à Claude
    static let defaults: [Command] = [
        Command(label: "▶︎ Oui, continue", text: "oui, continue"),
        Command(label: "🔁 Réessaie", text: "Réessaie."),
        Command(label: "👍 Oui", text: "oui"),
        Command(label: "✅ C'est bon", text: "c'est bon"),
        Command(label: "➡️ Ensuite ?", text: "ok, ensuite ?"),
        Command(label: "🚀 Comment lancer ?", text: "Comment je le lance ?"),
        Command(label: "📝 Résumé", text: "Fais-moi un court résumé de ce que tu as ajouté et pourquoi."),
        Command(label: "🧑‍🎓 Plus simple", text: "Fais plus simple, comme l'écrirait un débutant."),
        Command(label: "✏️ Moins « IA »", text: "Rends le résultat plus brut et naturel, moins « fait par une IA »."),
        Command(label: "💡 Et quoi d'autre ?", text: "Et quoi d'autre ?"),
        Command(label: "📋 Explique la sélection", text: "Explique-moi ça simplement :", send: false, selection: true),
        Command(label: "🛠 Corrige la sélection", text: "Corrige cette erreur :", send: false, selection: true),
        Command(label: "🧹 /compact", text: "/compact"),
        Command(label: "⏹ Stop", key: "escape"),
    ]

    /// Recharge si le fichier a changé. Renvoie true si la liste a changé.
    @discardableResult
    func reloadIfNeeded() -> Bool {
        let fm = FileManager.default
        if !fm.fileExists(atPath: Self.url.path) {
            try? fm.createDirectory(at: Self.url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let enc = JSONEncoder()
            enc.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
            try? enc.encode(Self.defaults).write(to: Self.url)
        }
        let m = (try? fm.attributesOfItem(atPath: Self.url.path))?[.modificationDate] as? Date
        guard m != mtime || commands.isEmpty else { return false }
        mtime = m
        if let data = try? Data(contentsOf: Self.url),
           let list = try? JSONDecoder().decode([Command].self, from: data), !list.isEmpty {
            commands = list
            Self.current = list
        } else if commands.isEmpty {
            commands = Self.defaults
            Self.current = Self.defaults
        }
        return true
    }
}

/// Envoie une commande à l'app au premier plan (Terminal, Claude, VS Code…).
enum Typer {
    static var isTrusted: Bool { AXIsProcessTrusted() }

    static func askPermission() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
    }

    private static let keyCodes: [String: CGKeyCode] = [
        "escape": 53, "return": 36, "tab": 48, "up": 126, "down": 125, "left": 123, "right": 124,
        "1": 18, "2": 19, "3": 20,
    ]

    private static func press(_ code: CGKeyCode, flags: CGEventFlags = []) {
        let src = CGEventSource(stateID: .hidSystemState)
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: down)
            e?.flags = flags
            e?.post(tap: .cghidEventTap)
        }
    }

    /// Renvoie false si la permission Accessibilité manque.
    @discardableResult
    static func run(_ c: Command) -> Bool {
        guard isTrusted else { askPermission(); return false }
        if c.selection == true { return runSelection(c) }
        if let k = c.key, let code = keyCodes[k.lowercased()] {
            press(code)
            return true
        }
        guard let text = c.text else { return true }
        let pb = NSPasteboard.general
        let previous = pb.string(forType: .string)
        pb.clearContents()
        pb.setString(text, forType: .string)
        press(9, flags: .maskCommand) // ⌘V
        if c.send ?? true {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { press(36) } // Entrée
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            pb.clearContents()
            if let previous { pb.setString(previous, forType: .string) }
        }
        return true
    }

    static var frontApp: String { NSWorkspace.shared.frontmostApplication?.localizedName ?? "?" }

    /// L'app où tu parles à Claude (app Claude, Terminal, VS Code…).
    static func claudeHost() -> NSRunningApplication? {
        let ids = ["com.anthropic.claudefordesktop", "com.apple.Terminal", "com.googlecode.iterm2",
                   "com.microsoft.VSCode", "dev.warp.Warp-Stable", "com.mitchellh.ghostty"]
        return ids.lazy.compactMap { NSRunningApplication.runningApplications(withBundleIdentifier: $0).first }.first
    }

    /// Copie ta sélection (⌘C) dans l'app au premier plan, puis la colle dans Claude avec ta demande.
    private static func runSelection(_ c: Command) -> Bool {
        let pb = NSPasteboard.general
        let before = pb.changeCount
        let previous = pb.string(forType: .string)
        press(8, flags: .maskCommand) // ⌘C
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            guard pb.changeCount != before, let sel = pb.string(forType: .string),
                  !sel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { NSSound.beep(); return }
            pb.clearContents()
            pb.setString((c.text ?? "") + "\n\n" + sel, forType: .string)
            var delay = 0.05
            if let app = claudeHost(), !app.isActive { app.activate(); delay = 0.45 }
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                press(9, flags: .maskCommand) // ⌘V
                if c.send == true { DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { press(36) } }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    pb.clearContents()
                    if let previous { pb.setString(previous, forType: .string) }
                }
            }
        }
        return true
    }

    /// Répond à une demande d'autorisation : ramène l'app de Claude au premier plan puis appuie sur la touche.
    @discardableResult
    static func answer(_ keyName: String, in bundleID: String?) -> Bool {
        guard isTrusted else { askPermission(); return false }
        var delay = 0.0
        if let id = bundleID,
           let app = NSRunningApplication.runningApplications(withBundleIdentifier: id).first,
           !app.isActive {
            app.activate()
            delay = 0.35
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            if let code = keyCodes[keyName] { press(code) }
        }
        return true
    }
}

// MARK: - Vues Touch Bar

class TBView: NSView {
    let width: CGFloat
    init(width: CGFloat) {
        self.width = width
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: 30))
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(equalToConstant: width).isActive = true
    }
    required init?(coder: NSCoder) { fatalError() }
    override var intrinsicContentSize: NSSize { NSSize(width: width, height: 30) }

    func card(_ r: NSRect? = nil, color: NSColor = Theme.card) {
        color.setFill()
        NSBezierPath(roundedRect: (r ?? bounds).insetBy(dx: 0.5, dy: 0.5), xRadius: 7, yRadius: 7).fill()
    }

    func text(_ s: String, _ p: NSPoint, size: CGFloat, weight: NSFont.Weight = .regular,
              color: NSColor = .white, mono: Bool = false) {
        let font = mono ? NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
                        : NSFont.systemFont(ofSize: size, weight: weight)
        (s as NSString).draw(at: p, withAttributes: [.font: font, .foregroundColor: color])
    }

    func textWidth(_ s: String, size: CGFloat, weight: NSFont.Weight) -> CGFloat {
        (s as NSString).size(withAttributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)]).width
    }

    func onTap(_ sel: Selector, target: AnyObject) {
        let g = NSClickGestureRecognizer(target: target, action: sel)
        g.allowedTouchTypes = .direct
        addGestureRecognizer(g)
    }
}

/// Taille max du contexte selon le modèle.
func contextLimit(_ model: String) -> Int {
    let m = model.lowercased()
    let small = ["haiku-4", "3-5", "3-opus", "3-haiku", "opus-4-5", "opus-4-1", "opus-4-2025", "sonnet-4-5", "sonnet-4-2025"]
    return small.contains(where: { m.contains($0) }) ? 200_000 : 1_000_000
}

/// Nom lisible de l'outil que Claude utilise.
func toolLabel(_ tool: String?) -> String {
    guard let t = tool else { return "réfléchit" }
    switch t {
    case "Bash", "PowerShell": return "lance une commande"
    case "Edit", "Write", "MultiEdit", "NotebookEdit": return "modifie un fichier"
    case "Read": return "lit un fichier"
    case "Grep", "Glob": return "cherche dans le code"
    case "WebFetch", "WebSearch": return "cherche sur le web"
    case "Agent", "Task": return "lance un sous-agent"
    case "AskUserQuestion": return "te pose une question"
    default: return t.hasPrefix("mcp__") ? "utilise un connecteur" : "utilise \(t)"
    }
}

/// Ce que fait Claude en ce moment.
final class StatusView: TBView {
    var snap = Snapshot() { didSet { needsDisplay = true } }
    var waitingPermission = false { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        card()
        let now = Date()
        var dot = Theme.dim, title = "EN PAUSE", sub = "aucune session récente"
        if let t = snap.current {
            let project = t.project
            if waitingPermission {
                dot = .systemOrange; title = "ATTEND TON AUTORISATION"; sub = project
            } else if t.isWorking, let la = t.lastActivity, now.timeIntervalSince(la) < 600 {
                let since = t.turnStart.map { Fmt.duration(now.timeIntervalSince($0)) } ?? ""
                let blink = Int(now.timeIntervalSince1970) % 2 == 0
                dot = blink ? Theme.green : Theme.green.withAlphaComponent(0.35)
                title = "TRAVAILLE · \(since)"
                sub = "\(project) · \(toolLabel(t.lastTool))"
            } else if let f = t.finishedAt, now.timeIntervalSince(f) < 1800 {
                dot = Theme.orangeLight; title = "✓ RÉPONSE PRÊTE · \(Fmt.ago(f))"
                sub = "\(project) · \(Fmt.model(t.model))"
            } else {
                sub = "\(project) · \(Fmt.ago(t.lastActivity))"
            }
        } else if !snap.loaded {
            title = "CHARGEMENT…"; sub = "lecture des logs"
        }
        dot.setFill()
        NSBezierPath(ovalIn: NSRect(x: 9, y: 11, width: 8, height: 8)).fill()
        text(title, NSPoint(x: 24, y: 15.5), size: 9, weight: .bold, color: dot == Theme.dim ? Theme.dim : dot)
        text(sub, NSPoint(x: 24, y: 1.5), size: 12, weight: .semibold)
    }
}

/// Jauge du contexte de la conversation en cours (pour savoir quand faire /compact).
final class ContextView: TBView {
    var snap = Snapshot() { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        card()
        guard let t = snap.current, t.contextTokens > 0 else {
            text("CONTEXTE", NSPoint(x: 9, y: 15.5), size: 9, weight: .bold, color: Theme.dim)
            text("—", NSPoint(x: 9, y: 1.5), size: 12, weight: .semibold)
            return
        }
        let limit = contextLimit(t.model)
        let f = min(1, Double(t.contextTokens) / Double(limit))
        let color = f < 0.5 ? Theme.green : (f < 0.8 ? NSColor.systemOrange : Theme.red)
        text(f >= 0.8 ? "▸ /COMPACT" : "CONTEXTE", NSPoint(x: 9, y: 15.5), size: 9, weight: .bold,
             color: f >= 0.8 ? Theme.red : Theme.dim)
        let label = "\(Fmt.count(t.contextTokens)) / \(Fmt.count(limit))"
        let w = textWidth(label, size: 10, weight: .semibold)
        text(label, NSPoint(x: bounds.maxX - 9 - w, y: 15), size: 10, weight: .semibold, mono: true)
        let bar = NSRect(x: 9, y: 5, width: bounds.width - 18, height: 6)
        Theme.track.setFill()
        NSBezierPath(roundedRect: bar, xRadius: 3, yRadius: 3).fill()
        color.setFill()
        NSBezierPath(roundedRect: NSRect(x: bar.minX, y: bar.minY, width: max(6, bar.width * CGFloat(f)), height: bar.height),
                     xRadius: 3, yRadius: 3).fill()
    }
}

/// Fenêtre de 5 h : temps restant avant le reset.
final class SessionView: TBView {
    var snap = Snapshot() { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        card()
        let c = NSPoint(x: 17, y: 15), r: CGFloat = 9.5
        let ring = NSBezierPath(); ring.lineWidth = 3
        ring.appendArc(withCenter: c, radius: r, startAngle: 0, endAngle: 360)
        Theme.track.setStroke(); ring.stroke()
        guard let s = snap.session else {
            text("SESSION 5 H", NSPoint(x: 34, y: 15.5), size: 9, weight: .bold, color: Theme.dim)
            text("pas commencée", NSPoint(x: 34, y: 1.5), size: 12, weight: .semibold)
            return
        }
        let f = s.elapsedFraction
        let arc = NSBezierPath(); arc.lineWidth = 3; arc.lineCapStyle = .round
        arc.appendArc(withCenter: c, radius: r, startAngle: 90, endAngle: 90 - 360 * CGFloat(max(f, 0.02)), clockwise: true)
        (f > 0.85 ? Theme.orangeLight : Theme.orange).setStroke(); arc.stroke()
        text("SESSION 5 H · \(Fmt.clock(s.end))", NSPoint(x: 34, y: 15.5), size: 9, weight: .bold, color: Theme.dim)
        text("reset dans \(Fmt.duration(s.end.timeIntervalSinceNow))", NSPoint(x: 34, y: 1.5), size: 12, weight: .semibold)
    }
}

/// Activité du jour : réponses de Claude et tokens.
final class TodayView: TBView {
    var snap = Snapshot() { didSet { needsDisplay = true } }
    override func draw(_ dirtyRect: NSRect) {
        card()
        text("AUJOURD'HUI", NSPoint(x: 9, y: 15.5), size: 9, weight: .bold, color: Theme.dim)
        let t = snap.today
        text("\(Fmt.count(t.messages)) rép. · \(Fmt.count(t.tokens))", NSPoint(x: 9, y: 1.5), size: 12, weight: .semibold)
    }
}

/// Modèle Claude utilisé dans la conversation en cours.
final class ModelView: TBView {
    var snap = Snapshot() { didSet { needsDisplay = true } }
    override func draw(_ dirtyRect: NSRect) {
        card()
        text("MODÈLE", NSPoint(x: 9, y: 15.5), size: 9, weight: .bold, color: Theme.dim)
        let m = snap.current?.model ?? snap.lastModel
        text(m.isEmpty || m == "—" ? "—" : Fmt.model(m), NSPoint(x: 9, y: 1.5), size: 12, weight: .semibold, color: Theme.orangeLight)
    }
}

// MARK: - API privées de la Touch Bar (comme MTMR / Pock)

enum PrivateTouchBar {
    private static let dfr = dlopen("/System/Library/PrivateFrameworks/DFRFoundation.framework/DFRFoundation", RTLD_LAZY)

    static func setControlStripPresence(_ id: NSTouchBarItem.Identifier, _ present: Bool) {
        guard let sym = dlsym(dfr, "DFRElementSetControlStripPresenceForIdentifier") else { return }
        typealias F = @convention(c) (CFString, Bool) -> Void
        unsafeBitCast(sym, to: F.self)(id.rawValue as CFString, present)
    }

    static func showCloseBox(_ show: Bool) {
        guard let sym = dlsym(dfr, "DFRSystemModalShowsCloseBoxWhenFrontMost") else { return }
        typealias F = @convention(c) (Bool) -> Void
        unsafeBitCast(sym, to: F.self)(show)
    }

    @discardableResult
    static func callClass(_ cls: AnyClass, _ name: String, _ a: AnyObject?, _ b: AnyObject? = nil, two: Bool = false) -> Bool {
        let sel = NSSelectorFromString(name)
        guard let m = class_getClassMethod(cls, sel) else { return false }
        let imp = method_getImplementation(m)
        if two {
            typealias F = @convention(c) (AnyClass, Selector, AnyObject?, AnyObject?) -> Void
            unsafeBitCast(imp, to: F.self)(cls, sel, a, b)
        } else {
            typealias F = @convention(c) (AnyClass, Selector, AnyObject?) -> Void
            unsafeBitCast(imp, to: F.self)(cls, sel, a)
        }
        return true
    }

    static func addSystemTrayItem(_ item: NSTouchBarItem) {
        callClass(NSTouchBarItem.self, "addSystemTrayItem:", item)
    }

    static func present(_ bar: NSTouchBar, tray: NSTouchBarItem.Identifier) {
        let id = tray.rawValue as NSString
        // Variante avec placement (utilisée par MTMR / Pock), la plus fiable sur macOS récent
        let sel = NSSelectorFromString("presentSystemModalTouchBar:placement:systemTrayItemIdentifier:")
        if let m = class_getClassMethod(NSTouchBar.self, sel) {
            typealias F = @convention(c) (AnyClass, Selector, AnyObject?, Int64, AnyObject?) -> Void
            unsafeBitCast(method_getImplementation(m), to: F.self)(NSTouchBar.self, sel, bar, 1, id)
            return
        }
        if !callClass(NSTouchBar.self, "presentSystemModalTouchBar:systemTrayItemIdentifier:", bar, id, two: true) {
            callClass(NSTouchBar.self, "presentSystemModalFunctionBar:systemTrayItemIdentifier:", bar, id, two: true)
        }
    }

    static func minimize(_ bar: NSTouchBar) {
        if !callClass(NSTouchBar.self, "minimizeSystemModalTouchBar:", bar) {
            callClass(NSTouchBar.self, "minimizeSystemModalFunctionBar:", bar)
        }
    }
}

// MARK: - Contrôleur Touch Bar

enum HotKey {
    static var ref: EventHotKeyRef?
    static var onPress: (() -> Void)?
}

/// Journal de diagnostic : ~/.claudebar/log.txt
func debugLog(_ s: String) {
    let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claudebar/log.txt")
    let line = "\(Date()) \(s)\n"
    if let h = try? FileHandle(forWritingTo: url) {
        h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close()
    } else {
        try? line.write(to: url, atomically: true, encoding: .utf8)
    }
}

final class BarController: NSObject, NSTouchBarDelegate {
    static let tray = NSTouchBarItem.Identifier("fr.claudebar.tray")
    static let logo = NSTouchBarItem.Identifier("fr.claudebar.logo")
    static let status = NSTouchBarItem.Identifier("fr.claudebar.status")
    static let context = NSTouchBarItem.Identifier("fr.claudebar.context")
    static let session = NSTouchBarItem.Identifier("fr.claudebar.session")
    static let quick1 = NSTouchBarItem.Identifier("fr.claudebar.quick1")
    static let quick2 = NSTouchBarItem.Identifier("fr.claudebar.quick2")
    static let openCmds = NSTouchBarItem.Identifier("fr.claudebar.opencmds")
    static let back = NSTouchBarItem.Identifier("fr.claudebar.back")
    static let target = NSTouchBarItem.Identifier("fr.claudebar.target")
    static let cmdList = NSTouchBarItem.Identifier("fr.claudebar.cmdlist")
    static let permInfo = NSTouchBarItem.Identifier("fr.claudebar.perminfo")
    static let permYes = NSTouchBarItem.Identifier("fr.claudebar.permyes")
    static let permAlways = NSTouchBarItem.Identifier("fr.claudebar.permalways")
    static let permNo = NSTouchBarItem.Identifier("fr.claudebar.permno")
    static let close = NSTouchBarItem.Identifier("fr.claudebar.close")

    static let today = NSTouchBarItem.Identifier("fr.claudebar.today")
    static let modelInfo = NSTouchBarItem.Identifier("fr.claudebar.model")
    static let homePage: [NSTouchBarItem.Identifier] = [close, logo, status, context, session, today, modelInfo, openCmds]
    static let cmdPage: [NSTouchBarItem.Identifier] = [close, back, target, cmdList]
    static let permPage: [NSTouchBarItem.Identifier] = [close, permInfo, permYes, permAlways, permNo]

    let bar = NSTouchBar()
    let commands = CommandStore()
    private var trayItem: NSCustomTouchBarItem!
    private let trayButton = NSButton(title: "", target: nil, action: nil)
    private let statusView = StatusView(width: 240)
    private let todayView = TodayView(width: 150)
    private let modelView = ModelView(width: 105)
    private let contextView = ContextView(width: 150)
    private let sessionView = SessionView(width: 165)
    private let quickButtons = [NSButton(title: "", target: nil, action: nil), NSButton(title: "", target: nil, action: nil)]
    private let targetLabel = NSTextField(labelWithString: "")
    private let cmdStack = NSStackView()
    private let cmdScroll = NSScrollView()
    private let permLabel = NSTextField(labelWithString: "")
    private var permission: PermissionRequest?
    private var permKeys: [Int: String] = [:]
    private var frequent: [String] = []
    private var finishedUntil: Date?
    private var snap = Snapshot()
    private var compactMode = false
    var onPermissionAnswered: (() -> Void)?

    func install() {
        trayButton.target = self
        trayButton.action = #selector(present)
        trayButton.bezelColor = NSColor(white: 0.22, alpha: 1)
        trayButton.imagePosition = .imageLeading
        trayItem = NSCustomTouchBarItem(identifier: Self.tray)
        trayItem.view = trayButton
        updateTray()

        for (i, b) in quickButtons.enumerated() {
            b.tag = i
            b.target = self
            b.action = #selector(runCommand(_:))
            b.bezelColor = Theme.orange.withAlphaComponent(0.55)
            b.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        }
        statusView.onTap(#selector(bringClaudeToFront), target: self)
        contextView.onTap(#selector(contextTapped), target: self)

        targetLabel.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
        targetLabel.textColor = Theme.dim
        cmdStack.orientation = .horizontal
        cmdStack.spacing = 6
        cmdScroll.documentView = cmdStack
        cmdScroll.hasHorizontalScroller = false
        cmdScroll.drawsBackground = false
        cmdScroll.translatesAutoresizingMaskIntoConstraints = false
        cmdScroll.widthAnchor.constraint(equalToConstant: 780).isActive = true
        cmdScroll.heightAnchor.constraint(equalToConstant: 30).isActive = true
        rebuildCommands()
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(updateTarget), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        updateTarget()

        bar.delegate = self
        bar.defaultItemIdentifiers = Self.homePage

        DistributedNotificationCenter.default().addObserver(self, selector: #selector(dismiss),
                                                            name: NSNotification.Name("fr.claudebar.dismiss"), object: nil)
        // MacBar (l'autre app) peut demander d'ouvrir ClaudeBar
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(present),
                                                            name: NSNotification.Name("fr.claudebar.present"), object: nil)
        PrivateTouchBar.showCloseBox(true)
        PrivateTouchBar.addSystemTrayItem(trayItem)
        PrivateTouchBar.setControlStripPresence(Self.tray, Self.wantsStrip)
    }

    func update(_ s: Snapshot) {
        snap = s
        statusView.snap = s
        contextView.snap = s
        sessionView.snap = s
        todayView.snap = s
        modelView.snap = s
        var changed = commands.reloadIfNeeded()
        if s.frequent != frequent { frequent = s.frequent; changed = true }
        let wantCompact = s.contextRatio >= 0.8
        if wantCompact != compactMode { compactMode = wantCompact; changed = true }
        if changed { rebuildCommands() }
        updateTray()
        if Self.wantsStrip { PrivateTouchBar.setControlStripPresence(Self.tray, true) }
    }

    /// Appelé chaque seconde : fait vivre le statut et le compte à rebours.
    func tick() {
        // Tant que notre barre est ouverte, on prévient MacBar de ne pas reprendre la bande
        if bar.isVisible { Self.postToMacBar("fr.macbar.pause") }
        // État pour le bouton ✳︎ que MacBar dessine dans la bande de droite
        let state = permission != nil ? "perm"
            : (finishedUntil.map { Date() < $0 } == true ? "done" : (snap.current?.isWorking == true ? "work" : "idle"))
        DistributedNotificationCenter.default().postNotificationName(NSNotification.Name("fr.macbar.claude"), object: nil,
                                                                     userInfo: ["state": state], deliverImmediately: true)
        statusView.needsDisplay = true
        sessionView.needsDisplay = true
    }

    private func rebuildCommands() {
        commands.reloadIfNeeded()
        let list = commands.commands
        for (i, b) in quickButtons.enumerated() {
            b.title = list.indices.contains(i) ? list[i].label : "—"
            b.isEnabled = list.indices.contains(i)
            b.bezelColor = Theme.orange.withAlphaComponent(0.55)
            if i == 1 && compactMode { b.title = "🧹 /compact"; b.isEnabled = true; b.bezelColor = Theme.red.withAlphaComponent(0.7) }
        }
        cmdStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (i, c) in list.enumerated() {
            let b = NSButton(title: c.label, target: self, action: #selector(runCommand(_:)))
            b.tag = i
            b.bezelColor = c.key != nil ? NSColor(srgbRed: 0.55, green: 0.22, blue: 0.2, alpha: 1)
                                        : Theme.orange.withAlphaComponent(0.55)
            b.font = NSFont.systemFont(ofSize: 13, weight: .medium)
            cmdStack.addArrangedSubview(b)
        }
        if !frequent.isEmpty {
            let star = NSTextField(labelWithString: "  ⭐ Fréquents")
            star.font = NSFont.systemFont(ofSize: 11, weight: .bold)
            star.textColor = Theme.orangeLight
            cmdStack.addArrangedSubview(star)
            for (i, f) in frequent.enumerated() {
                let label = f.count > 22 ? String(f.prefix(21)) + "…" : f
                let b = NSButton(title: label, target: self, action: #selector(runFrequent(_:)))
                b.tag = i
                b.bezelColor = NSColor(white: 0.32, alpha: 1)
                b.font = NSFont.systemFont(ofSize: 13)
                cmdStack.addArrangedSubview(b)
            }
        }
        cmdStack.layoutSubtreeIfNeeded()
        cmdStack.frame = NSRect(x: 0, y: 0, width: cmdStack.fittingSize.width, height: 30)
    }

    private func updateTray() {
        trayButton.image = sparkImage(size: 15, liveDot: snap.current?.isWorking == true && snap.isLive)
        let font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        func title(_ s: String) { trayButton.attributedTitle = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: NSColor.white]) }
        if permission != nil {
            trayButton.bezelColor = .systemOrange; title(" 🔐 Autoriser ?"); return
        }
        if let until = finishedUntil, Date() < until {
            trayButton.bezelColor = Theme.green.withAlphaComponent(0.45); title(" ✓ fini"); return
        }
        trayButton.bezelColor = NSColor(white: 0.22, alpha: 1)
        if let s = snap.session { title(" " + Fmt.duration(s.end.timeIntervalSinceNow)) } else { title("") }
    }

    @objc private func updateTarget() { targetLabel.stringValue = "→ \(Typer.frontApp)" }

    /// macOS n'affiche le bouton que d'une seule app dans la bande de droite : on la laisse à MacBar si elle tourne.
    static var wantsStrip: Bool {
        NSRunningApplication.runningApplications(withBundleIdentifier: "fr.macbar.app").isEmpty
    }

    /// Raccourci global ⌃⌥C pour ouvrir ClaudeBar sur la Touch Bar (pas besoin d'autorisation).
    func installHotKey() {
        HotKey.onPress = { [weak self] in self?.present() }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            DispatchQueue.main.async { HotKey.onPress?() }
            return noErr
        }, 1, &spec, nil, nil)
        let id = EventHotKeyID(signature: OSType(0x434C4252), id: 1) // 'CLBR'
        RegisterEventHotKey(UInt32(kVK_ANSI_C), UInt32(controlKey | optionKey), id, GetApplicationEventTarget(), 0, &HotKey.ref)
    }

    @objc func present() {
        debugLog("présentation de la barre (\(bar.defaultItemIdentifiers.count) éléments)")
        // macOS a besoin que notre bouton soit dans la bande pour ouvrir la barre : on le reprend le temps de l'ouverture
        Self.postToMacBar("fr.macbar.pause")
        PrivateTouchBar.setControlStripPresence(Self.tray, true)
        PrivateTouchBar.present(bar, tray: Self.tray)
    }
    @objc func presentCommands() { showCommands(); present() }
    @objc private func showCommands() { updateTarget(); bar.defaultItemIdentifiers = Self.cmdPage }
    @objc private func showHome() { bar.defaultItemIdentifiers = Self.homePage }
    /// Toucher la jauge de contexte quand elle est presque pleine lance /compact.
    @objc private func contextTapped() {
        guard snap.contextRatio >= 0.8 else { return }
        _ = Typer.run(Command(label: "", text: "/compact"))
    }
    /// Referme la barre et rend la Touch Bar normale (le bouton reste dans la bande de droite).
    @objc func dismiss() {
        if bar.defaultItemIdentifiers != Self.permPage { bar.defaultItemIdentifiers = Self.homePage }
        PrivateTouchBar.minimize(bar)
        giveStripBack()
    }
    /// Rend la bande de droite à MacBar après avoir fermé la barre.
    func giveStripBack() {
        guard !Self.wantsStrip else { return }
        PrivateTouchBar.setControlStripPresence(Self.tray, false)
        Self.postToMacBar("fr.macbar.reclaim")
    }
    static func postToMacBar(_ name: String) {
        DistributedNotificationCenter.default().postNotificationName(NSNotification.Name(name), object: nil,
                                                                     userInfo: nil, deliverImmediately: true)
    }

    /// Toucher le statut ramène au premier plan l'app où tu parles à Claude.
    @objc private func bringClaudeToFront() {
        let ids = ["com.anthropic.claudefordesktop", "com.apple.Terminal", "com.googlecode.iterm2", "com.microsoft.VSCode",
                   "dev.warp.Warp-Stable", "com.mitchellh.ghostty"]
        if let app = ids.lazy.compactMap({ NSRunningApplication.runningApplications(withBundleIdentifier: $0).first }).first {
            app.activate()
        }
    }

    private func flash(_ b: NSButton, ok: Bool) {
        let old = b.bezelColor
        b.bezelColor = ok ? Theme.green : Theme.red
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { b.bezelColor = old }
        if !ok { targetLabel.stringValue = "⚠︎ Autorise ClaudeBar (Accessibilité)" }
    }

    @objc private func runCommand(_ sender: NSButton) {
        if sender === quickButtons[1] && compactMode {
            flash(sender, ok: Typer.run(Command(label: "", text: "/compact"))); return
        }
        guard commands.commands.indices.contains(sender.tag) else { return }
        flash(sender, ok: Typer.run(commands.commands[sender.tag]))
    }

    @objc private func runFrequent(_ sender: NSButton) {
        guard frequent.indices.contains(sender.tag) else { return }
        flash(sender, ok: Typer.run(Command(label: "", text: frequent[sender.tag])))
    }

    // MARK: Autorisations

    private func permButton(_ title: String, key: String, color: NSColor) -> NSButton {
        let b = NSButton(title: title, target: self, action: #selector(answerPermission(_:)))
        b.bezelColor = color
        b.font = NSFont.systemFont(ofSize: 14, weight: .semibold)
        b.tag = permKeys.count
        permKeys[b.tag] = key
        b.widthAnchor.constraint(greaterThanOrEqualToConstant: 120).isActive = true
        return b
    }

    func showPermission(_ r: PermissionRequest) {
        permission = r
        statusView.waitingPermission = true
        let where_ = r.project.isEmpty ? "" : "  ·  \(r.project)"
        let attr = NSMutableAttributedString(string: "🔐 Claude veut utiliser ", attributes: [
            .font: NSFont.systemFont(ofSize: 13, weight: .medium), .foregroundColor: Theme.dim])
        attr.append(NSAttributedString(string: r.tool, attributes: [
            .font: NSFont.systemFont(ofSize: 14, weight: .bold), .foregroundColor: NSColor.white]))
        attr.append(NSAttributedString(string: where_, attributes: [
            .font: NSFont.systemFont(ofSize: 12), .foregroundColor: Theme.dim]))
        permLabel.attributedStringValue = attr
        bar.defaultItemIdentifiers = Self.permPage
        updateTray()
        present()
    }

    func clearPermission() {
        permission = nil
        statusView.waitingPermission = false
        if bar.defaultItemIdentifiers == Self.permPage {
            bar.defaultItemIdentifiers = Self.homePage
            PrivateTouchBar.minimize(bar)
            giveStripBack()
        }
        updateTray()
    }

    @objc private func answerPermission(_ sender: NSButton) {
        guard let key = permKeys[sender.tag] else { return }
        if Typer.answer(key, in: permission?.hostBundleID) {
            clearPermission()
            onPermissionAnswered?()
        } else {
            permLabel.stringValue = "⚠︎ Autorise ClaudeBar dans Accessibilité"
        }
    }

    /// Fait clignoter le bouton ✳︎ en vert : Claude a fini.
    func celebrate() {
        let normal = NSColor(white: 0.22, alpha: 1)
        for i in 0..<10 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.35) {
                self.trayButton.bezelColor = i % 2 == 0 ? Theme.green : normal
            }
        }
        finishedUntil = Date().addingTimeInterval(120)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.6) { self.updateTray() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 121) { self.updateTray() }
    }

    func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier id: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        let item = NSCustomTouchBarItem(identifier: id)
        switch id {
        case Self.close:
            let b = NSButton(image: NSImage(systemSymbolName: "xmark", accessibilityDescription: "Fermer")!,
                             target: self, action: #selector(dismiss))
            b.bezelColor = NSColor(white: 0.30, alpha: 1)
            b.widthAnchor.constraint(equalToConstant: 44).isActive = true
            item.view = b
        case Self.logo:
            let b = NSButton(image: sparkImage(size: 20), target: self, action: #selector(bringClaudeToFront))
            b.isBordered = false
            item.view = b
        case Self.status: item.view = statusView
        case Self.context: item.view = contextView
        case Self.session: item.view = sessionView
        case Self.today: item.view = todayView
        case Self.modelInfo: item.view = modelView
        case Self.quick1: item.view = quickButtons[0]
        case Self.quick2: item.view = quickButtons[1]
        case Self.openCmds:
            let b = NSButton(title: "Commande", target: self, action: #selector(showCommands))
            b.bezelColor = Theme.orange
            b.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
            item.view = b
        case Self.back:
            item.view = NSButton(image: NSImage(systemSymbolName: "chevron.left", accessibilityDescription: "Retour")!,
                                 target: self, action: #selector(showHome))
        case Self.target: item.view = targetLabel
        case Self.cmdList: item.view = cmdScroll
        case Self.permInfo: item.view = permLabel
        case Self.permYes: item.view = permButton("✅ Oui", key: "1", color: Theme.green.withAlphaComponent(0.75))
        case Self.permAlways: item.view = permButton("♾ Toujours", key: "2", color: NSColor.systemBlue.withAlphaComponent(0.7))
        case Self.permNo: item.view = permButton("⛔️ Non", key: "escape", color: Theme.red.withAlphaComponent(0.75))
        default: return nil
        }
        return item
    }
}

// MARK: - Lanceur de projets

enum Launcher {
    /// Ouvre un Terminal dans le dossier du projet et y lance Claude Code.
    static func open(_ path: String) {
        let script = PermissionWatcher.dir.appendingPathComponent("lancer-projet.command")
        let quoted = "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
        let body = "#!/bin/zsh -l\ncd \(quoted) && clear && exec claude\n"
        try? body.write(to: script, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        NSWorkspace.shared.open([script], withApplicationAt: URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app"),
                                configuration: NSWorkspace.OpenConfiguration())
    }
}

// MARK: - Barre des menus

final class MenuController: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var snap = Snapshot()
    var onShowBar: (() -> Void)?
    var onRefresh: (() -> Void)?

    func install() {
        item.button?.imagePosition = .imageLeading
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        update(snap)
        menuNeedsUpdate(menu) // un menu vide ne s'ouvre pas : on le remplit tout de suite
    }

    func update(_ s: Snapshot) {
        snap = s
        item.button?.image = sparkImage(size: 15, liveDot: s.isLive)
        item.button?.attributedTitle = NSAttributedString(string: s.loaded ? " " + Fmt.cost(s.today.cost) : " …", attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium),
        ])
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func info(_ title: String, _ value: String) {
            let m = NSMenuItem(title: "", action: nil, keyEquivalent: "")
            let a = NSMutableAttributedString(string: title + "\t", attributes: [
                .font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.secondaryLabelColor])
            a.append(NSAttributedString(string: value, attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold), .foregroundColor: NSColor.labelColor]))
            let ps = NSMutableParagraphStyle()
            ps.tabStops = [NSTextTab(textAlignment: .left, location: 130)]
            a.addAttribute(.paragraphStyle, value: ps, range: NSRange(location: 0, length: a.length))
            m.attributedTitle = a
            menu.addItem(m)
        }
        let header = NSMenuItem(title: s(snap.isLive ? "Claude travaille…" : "Claude Code"), action: nil, keyEquivalent: "")
        header.image = sparkImage(size: 16, liveDot: snap.isLive)
        menu.addItem(header)
        menu.addItem(.separator())

        if let ses = snap.session {
            info("Session 5 h", "\(Fmt.cost(ses.summary.cost)) · \(Fmt.count(ses.summary.tokens)) tok")
            info("Reset", "\(Fmt.clock(ses.end)) (dans \(Fmt.duration(ses.end.timeIntervalSinceNow)))")
            info("Projection", "≈ \(Fmt.cost(ses.projectedCost)) / 5 h")
        } else {
            info("Session 5 h", "aucune en cours")
        }
        menu.addItem(.separator())
        info("Aujourd'hui", "\(Fmt.cost(snap.today.cost)) · \(Fmt.count(snap.today.messages)) rép.")
        info("7 jours", "\(Fmt.cost(snap.week.cost)) · \(Fmt.count(snap.week.tokens)) tok")
        info("30 jours", "\(Fmt.cost(snap.month.cost)) · \(Fmt.count(snap.month.tokens)) tok")
        menu.addItem(.separator())
        info("Modèle", Fmt.model(snap.lastModel))
        if let p = snap.topProject { info("Projet du jour", p) }
        info("Activité", Fmt.ago(snap.lastActivity))
        menu.addItem(.separator())

        let note = NSMenuItem(title: "Coûts estimés au tarif API (pas ta facture d'abonnement)", action: nil, keyEquivalent: "")
        note.isEnabled = false
        menu.addItem(note)
        menu.addItem(.separator())

        // Commandes pré-écrites
        let cmdItem = NSMenuItem(title: "Envoyer une commande", action: nil, keyEquivalent: "")
        cmdItem.image = NSImage(systemSymbolName: "command", accessibilityDescription: nil)
        let sub = NSMenu()
        let dest = NSMenuItem(title: "vers : \(Typer.frontApp)", action: nil, keyEquivalent: "")
        dest.isEnabled = false
        sub.addItem(dest)
        sub.addItem(.separator())
        for (i, c) in (commandStore?.commands ?? []).enumerated() {
            let m = NSMenuItem(title: c.label, action: #selector(runCommand(_:)), keyEquivalent: "")
            m.target = self; m.tag = i
            m.toolTip = c.text ?? "touche \(c.key ?? "")"
            sub.addItem(m)
        }
        sub.addItem(.separator())
        let edit = NSMenuItem(title: "Modifier les commandes…", action: #selector(editCommands), keyEquivalent: "")
        edit.target = self; sub.addItem(edit)
        if !Typer.isTrusted {
            let perm = NSMenuItem(title: "⚠︎ Autoriser l'envoi (Accessibilité)…", action: #selector(askPermission), keyEquivalent: "")
            perm.target = self; sub.addItem(perm)
        }
        cmdItem.submenu = sub
        menu.addItem(cmdItem)
        if !snap.projects.isEmpty {
            let pi = NSMenuItem(title: "Ouvrir un projet dans Claude Code", action: nil, keyEquivalent: "")
            pi.image = NSImage(systemSymbolName: "folder", accessibilityDescription: nil)
            let pm = NSMenu()
            for (i, p) in snap.projects.enumerated() {
                let m = NSMenuItem(title: p.name, action: #selector(openProject(_:)), keyEquivalent: "")
                m.target = self; m.tag = i; m.toolTip = p.path
                pm.addItem(m)
            }
            pi.submenu = pm
            menu.addItem(pi)
        }
        let showCmds = NSMenuItem(title: "Commandes sur la Touch Bar", action: #selector(showCommandsBar), keyEquivalent: "")
        showCmds.target = self; menu.addItem(showCmds)

        // Alerte de fin
        let alertItem = NSMenuItem(title: "Alerte « Claude a fini »", action: nil, keyEquivalent: "")
        alertItem.image = NSImage(systemSymbolName: "bell.badge", accessibilityDescription: nil)
        let am = NSMenu()
        func toggle(_ title: String, _ on: Bool, _ sel: Selector) {
            let m = NSMenuItem(title: title, action: sel, keyEquivalent: "")
            m.target = self; m.state = on ? .on : .off; am.addItem(m)
        }
        toggle("Activée", Prefs.alertOn, #selector(toggleAlert))
        toggle("Avec un son", Prefs.alertSound, #selector(toggleSound))
        toggle("Seulement si le tour dure plus de 30 s", Prefs.alertLongOnly, #selector(toggleLong))
        am.addItem(.separator())
        let test = NSMenuItem(title: "Tester l'alerte", action: #selector(testAlert), keyEquivalent: "")
        test.target = self; am.addItem(test)
        am.addItem(.separator())
        let hookOK = PermissionWatcher.hookInstalled
        let ph = NSMenuItem(title: hookOK ? "Autorisations sur la Touch Bar : actives" : "Autorisations : hook Claude Code non installé",
                            action: nil, keyEquivalent: "")
        ph.isEnabled = false; am.addItem(ph)
        let tp = NSMenuItem(title: "Tester une demande d'autorisation", action: #selector(testPermission), keyEquivalent: "")
        tp.target = self; am.addItem(tp)
        alertItem.submenu = am
        menu.addItem(alertItem)

        let show = NSMenuItem(title: "Ouvrir sur la Touch Bar  (⌃⌥C)", action: #selector(showBar), keyEquivalent: "t")
        show.target = self; menu.addItem(show)
        let ref = NSMenuItem(title: "Rafraîchir", action: #selector(refresh), keyEquivalent: "r")
        ref.target = self; menu.addItem(ref)
        let login = NSMenuItem(title: "Lancer au démarrage", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quitter ClaudeBar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    private func s(_ x: String) -> String { x }
    weak var commandStore: CommandStore?
    var onShowCommands: (() -> Void)?
    @objc private func showCommandsBar() { onShowCommands?() }
    @objc private func openProject(_ sender: NSMenuItem) {
        guard snap.projects.indices.contains(sender.tag) else { return }
        Launcher.open(snap.projects[sender.tag].path)
    }
    var onTestAlert: (() -> Void)?
    @objc private func toggleAlert() { Prefs.alertOn.toggle() }
    @objc private func toggleSound() { Prefs.alertSound.toggle() }
    @objc private func toggleLong() { Prefs.alertLongOnly.toggle() }
    @objc private func testAlert() { onTestAlert?() }
    var onTestPermission: (() -> Void)?
    @objc private func testPermission() { onTestPermission?() }
    @objc private func runCommand(_ sender: NSMenuItem) {
        guard let list = commandStore?.commands, list.indices.contains(sender.tag) else { return }
        // laisse le menu se fermer et l'app cible reprendre le focus
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { Typer.run(list[sender.tag]) }
    }
    @objc private func editCommands() {
        _ = commandStore?.reloadIfNeeded()
        NSWorkspace.shared.open([CommandStore.url],
                                withApplicationAt: URL(fileURLWithPath: "/System/Applications/TextEdit.app"),
                                configuration: NSWorkspace.OpenConfiguration())
    }
    @objc private func askPermission() { Typer.askPermission() }
    @objc private func showBar() { onShowBar?() }
    @objc private func refresh() { onRefresh?() }
    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch {
            let a = NSAlert()
            a.messageText = "Impossible de modifier le lancement au démarrage"
            a.informativeText = "Place ClaudeBar.app dans le dossier Applications puis réessaie.\n\n\(error.localizedDescription)"
            a.runModal()
        }
    }
}

// MARK: - Demandes d'autorisation (via un hook Claude Code)

struct PermissionRequest {
    let message: String
    let project: String
    let transcript: URL?
    let at: Date
    let term: String

    /// « Claude needs your permission to use Bash » → « Bash »
    var tool: String {
        let p = "permission to use "
        if let r = message.range(of: p) { return String(message[r.upperBound...]).trimmingCharacters(in: .punctuationCharacters) }
        return "une action"
    }

    /// App où tourne Claude Code, d'après $TERM_PROGRAM
    var hostBundleID: String? {
        switch term {
        case "Apple_Terminal": return "com.apple.Terminal"
        case "iTerm.app": return "com.googlecode.iterm2"
        case "vscode": return "com.microsoft.VSCode"
        case "WarpTerminal": return "dev.warp.Warp-Stable"
        case "ghostty": return "com.mitchellh.ghostty"
        case "WezTerm": return "com.github.wez.wezterm"
        default: return nil
        }
    }
}

final class PermissionWatcher {
    static let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claudebar")
    static let file = dir.appendingPathComponent("permission.json")
    static let hook = dir.appendingPathComponent("permission-hook.sh")
    static let hookCommand = "sh \"$HOME/.claudebar/permission-hook.sh\""

    private var lastMtime: Date?
    private(set) var current: PermissionRequest?

    enum Change { case none, appeared(PermissionRequest), cleared }

    /// Écrit le petit script appelé par Claude Code.
    static func installScript() {
        let script = """
        #!/bin/sh
        # ClaudeBar : appelé par Claude Code quand il te demande une autorisation.
        dir="$HOME/.claudebar"
        mkdir -p "$dir"
        input=$(cat)
        [ -z "$input" ] && input='{}'
        printf '{"term":"%s","at":%s,"event":%s}\\n' "${TERM_PROGRAM:-}" "$(date +%s)" "$input" > "$dir/permission.tmp" && mv "$dir/permission.tmp" "$dir/permission.json"
        exit 0

        """
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? script.write(to: hook, atomically: true, encoding: .utf8)
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: hook.path)
    }

    /// Le hook est-il déclaré dans ~/.claude/settings.json ?
    static var hookInstalled: Bool {
        let s = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/settings.json")
        guard let t = try? String(contentsOf: s, encoding: .utf8) else { return false }
        return t.contains("permission-hook.sh")
    }

    func dismiss() { current = nil }

    func poll() -> Change {
        let m = (try? FileManager.default.attributesOfItem(atPath: Self.file.path))?[.modificationDate] as? Date
        if let m, m != lastMtime {
            let first = lastMtime == nil
            lastMtime = m
            if !first, let r = parse(), Date().timeIntervalSince(r.at) < 600 {
                current = r
                return .appeared(r)
            }
        } else if lastMtime == nil {
            lastMtime = m ?? .distantPast
        }
        if let r = current, resolved(r) {
            current = nil
            return .cleared
        }
        return .none
    }

    private func parse() -> PermissionRequest? {
        guard let data = try? Data(contentsOf: Self.file),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        let ev = obj["event"] as? [String: Any] ?? [:]
        // n'affiche que les demandes d'autorisation
        if let type = ev["notification_type"] as? String, type != "permission_prompt" { return nil }
        let msg = ev["message"] as? String ?? "Claude demande une autorisation"
        let cwd = ev["cwd"] as? String
        let at = (obj["at"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) } ?? Date()
        return PermissionRequest(message: msg,
                                 project: cwd.map { URL(fileURLWithPath: $0).lastPathComponent } ?? "",
                                 transcript: (ev["transcript_path"] as? String).map { URL(fileURLWithPath: $0) },
                                 at: at, term: obj["term"] as? String ?? "")
    }

    /// La conversation a repris (réponse donnée ailleurs) ou la demande est trop vieille.
    private func resolved(_ r: PermissionRequest) -> Bool {
        if Date().timeIntervalSince(r.at) > 600 { return true }
        guard let t = r.transcript, let h = try? FileHandle(forReadingFrom: t) else { return false }
        defer { try? h.close() }
        let size = (try? h.seekToEnd()) ?? 0
        try? h.seek(toOffset: size > 65_536 ? size - 65_536 : 0)
        guard let tail = try? h.readToEnd(), let text = String(data: tail, encoding: .utf8) else { return false }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        for line in text.split(separator: "\n").reversed() {
            guard line.contains("\"type\":\"user\"") || line.contains("\"type\":\"assistant\""),
                  let r1 = line.range(of: "\"timestamp\":\""),
                  let r2 = line[r1.upperBound...].firstIndex(of: "\""),
                  let d = iso.date(from: String(line[r1.upperBound..<r2])) else { continue }
            return d.timeIntervalSince(r.at) > 3
        }
        return false
    }
}

// MARK: - Alerte « Claude a fini »

enum Prefs {
    static let d = UserDefaults.standard
    static func register() {
        d.register(defaults: ["alertOn": true, "alertSound": true, "alertLongOnly": true])
    }
    static var alertOn: Bool { get { d.bool(forKey: "alertOn") } set { d.set(newValue, forKey: "alertOn") } }
    static var alertSound: Bool { get { d.bool(forKey: "alertSound") } set { d.set(newValue, forKey: "alertSound") } }
    /// N'alerter que pour les tours de plus de 30 s
    static var alertLongOnly: Bool { get { d.bool(forKey: "alertLongOnly") } set { d.set(newValue, forKey: "alertLongOnly") } }
}

/// Repère les conversations qui viennent de passer à « terminé ».
final class FinishWatcher {
    private var notified: [URL: String] = [:]
    private var primed = false

    func newlyFinished(_ turns: [TurnState]) -> [TurnState] {
        var out: [TurnState] = []
        for t in turns {
            guard let id = t.finishedID, let at = t.finishedAt else { continue }
            if notified[t.file] != id {
                notified[t.file] = id
                // au démarrage on ignore l'existant ; ensuite seulement les fins récentes
                if primed && Date().timeIntervalSince(at) < 180 { out.append(t) }
            }
        }
        primed = true
        return out
    }
}

final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    private let center = UNUserNotificationCenter.current()

    func setup() {
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    @discardableResult
    func finished(_ t: TurnState) -> Bool {
        let duration = t.turnStart.flatMap { s in t.finishedAt.map { $0.timeIntervalSince(s) } } ?? 0
        if Prefs.alertLongOnly && duration < 30 { return false }
        let c = UNMutableNotificationContent()
        c.title = "✳︎ Claude a fini"
        c.subtitle = t.project
        var parts: [String] = []
        if duration > 0 { parts.append("tour de \(duration < 60 ? "\(Int(duration)) s" : Fmt.duration(duration))") }
        if t.turnCost > 0 { parts.append("≈ \(Fmt.cost(t.turnCost))") }
        if !t.model.isEmpty { parts.append(Fmt.model(t.model)) }
        c.body = parts.isEmpty ? "Ta réponse est prête." : parts.joined(separator: " · ") + " — ta réponse est prête."
        if Prefs.alertSound { c.sound = .default }
        center.add(UNNotificationRequest(identifier: t.file.path, content: c, trigger: nil))
        return true
    }

    func permission(_ r: PermissionRequest) {
        let c = UNMutableNotificationContent()
        c.title = "🔐 Claude demande une autorisation"
        c.subtitle = r.project
        c.body = "Utiliser \(r.tool) ? Réponds depuis la Touch Bar."
        if Prefs.alertSound { c.sound = .default }
        center.add(UNNotificationRequest(identifier: "perm", content: c, trigger: nil))
    }

    func contextFull(_ t: TurnState, ratio: Double) {
        let c = UNMutableNotificationContent()
        c.title = "🧹 Contexte presque plein (\(Int(ratio * 100)) %)"
        c.subtitle = t.project
        c.body = "La conversation devient longue : touche « /compact » sur la Touch Bar pour la résumer."
        if Prefs.alertSound { c.sound = .default }
        center.add(UNNotificationRequest(identifier: "ctx", content: c, trigger: nil))
    }

    func clearPermission() {
        center.removeDeliveredNotifications(withIdentifiers: ["perm"])
    }

    func test() {
        finished(TurnState(file: URL(fileURLWithPath: "/test"), project: "Test de ClaudeBar",
                           finishedAt: Date(), finishedID: "x", turnStart: Date().addingTimeInterval(-95),
                           turnCost: 0.42, model: "claude-opus-5-5"))
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done([.banner, .sound, .list])
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = UsageStore()
    private let queue = DispatchQueue(label: "claudebar.load", qos: .utility)
    private let bar = BarController()
    private let menu = MenuController()
    private var timer: Timer?
    private var loading = false
    private let watcher = FinishWatcher()
    private let notifier = Notifier()
    private var lastFullReload = Date.distantPast
    private var live = false
    private let permissions = PermissionWatcher()
    private var contextAlerted = Set<URL>()
    private var permTimer: Timer?

    private func checkPermission() {
        switch permissions.poll() {
        case .appeared(let r):
            debugLog("demande d'autorisation : \(r.tool) (\(r.project), term=\(r.term))")
            bar.showPermission(r)
            if Prefs.alertOn { notifier.permission(r) }
        case .cleared:
            bar.clearPermission()
            notifier.clearPermission()
        case .none:
            break
        }
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        Prefs.register()
        notifier.setup()
        bar.install()
        bar.installHotKey()
        menu.install()
        menu.onTestAlert = { [weak self] in self?.notifier.test(); self?.bar.celebrate() }
        menu.onTestPermission = {
            let fake = #"{"term":"","at":\#(Int(Date().timeIntervalSince1970)),"event":{"message":"Claude needs your permission to use Bash","cwd":"/test","notification_type":"permission_prompt"}}"#
            try? fake.write(to: PermissionWatcher.file, atomically: true, encoding: .utf8)
        }
        PermissionWatcher.installScript()
        bar.onPermissionAnswered = { [weak self] in self?.permissions.dismiss(); self?.notifier.clearPermission() }
        permTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.checkPermission(); self?.bar.tick() }
        menu.onRefresh = { [weak self] in self?.reload() }
        menu.onShowBar = { [weak self] in self?.bar.present() }
        menu.onShowCommands = { [weak self] in self?.bar.presentCommands() }
        menu.commandStore = bar.commands
        reload()
        // toutes les 3 s quand Claude travaille, sinon toutes les 15 s
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            guard let self else { return }
            if self.live || Date().timeIntervalSince(self.lastFullReload) >= 15 { self.reload() }
        }
        timer?.tolerance = 0.5
    }

    func reload() {
        guard !loading else { return }
        loading = true
        lastFullReload = Date()
        queue.async { [store] in
            let since = Calendar.current.date(byAdding: .day, value: -31, to: Date())!
            var snap = Snapshot.build(store.entries(since: since))
            let turns = store.turns
            snap.attach(turns: turns, commands: CommandStore.current)
            DispatchQueue.main.async {
                self.loading = false
                self.live = snap.lastActivity.map { Date().timeIntervalSince($0) < 300 } ?? false
                self.bar.update(snap)
                self.menu.update(snap)
                if let t = snap.current, snap.contextRatio >= 0.8, !self.contextAlerted.contains(t.file) {
                    self.contextAlerted.insert(t.file)
                    if Prefs.alertOn { self.notifier.contextFull(t, ratio: snap.contextRatio) }
                }
                let done = self.watcher.newlyFinished(turns)
                if Prefs.alertOn, let t = done.last, self.notifier.finished(t) {
                    self.bar.celebrate()
                }
            }
        }
    }
}

// MARK: - Outils en ligne de commande

func renderIcon(to dir: String) {
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    for base in [16, 32, 128, 256, 512] {
        for scale in [1, 2] {
            let px = CGFloat(base * scale)
            guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(px), pixelsHigh: Int(px),
                                             bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                             colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { continue }
            rep.size = NSSize(width: px, height: px)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            let r = NSRect(x: px * 0.1, y: px * 0.1, width: px * 0.8, height: px * 0.8)
            let bg = NSBezierPath(roundedRect: r, xRadius: px * 0.18, yRadius: px * 0.18)
            NSGradient(starting: NSColor(white: 0.20, alpha: 1), ending: NSColor(white: 0.08, alpha: 1))!.draw(in: bg, angle: -90)
            sparkImage(size: px * 0.56).draw(in: NSRect(x: px * 0.22, y: px * 0.22, width: px * 0.56, height: px * 0.56))
            NSGraphicsContext.restoreGraphicsState()
            let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
        }
    }
}

func dump() {
    let t0 = Date()
    let since = Calendar.current.date(byAdding: .day, value: -31, to: Date())!
    let store = UsageStore()
    let entries = store.entries(since: since)
    let s = Snapshot.build(entries)
    print("Réponses lues: \(entries.count) en \(String(format: "%.2f", Date().timeIntervalSince(t0))) s")
    if let ses = s.session {
        print("Session 5h : \(Fmt.cost(ses.summary.cost)) · \(Fmt.count(ses.summary.tokens)) tok · reset \(Fmt.clock(ses.end)) · projection \(Fmt.cost(ses.projectedCost))")
    } else { print("Session 5h : aucune") }
    print("Aujourd'hui: \(Fmt.cost(s.today.cost)) · \(Fmt.count(s.today.tokens)) tok · \(s.today.messages) rép.")
    print("7 jours    : \(Fmt.cost(s.week.cost)) · \(Fmt.count(s.week.tokens)) tok")
    print("30 jours   : \(Fmt.cost(s.month.cost)) · \(Fmt.count(s.month.tokens)) tok")
    print("Modèle     : \(Fmt.model(s.lastModel)) · activité \(Fmt.ago(s.lastActivity)) · projet \(s.topProject ?? "—")")
    print("24 h (coût/h): " + s.hourly.map { String(format: "%.2f", $0.cost) }.joined(separator: " "))
    for t in store.turns.sorted(by: { ($0.turnStart ?? .distantPast) > ($1.turnStart ?? .distantPast) }).prefix(5) {
        print("Tour: \(t.project) · début \(t.turnStart.map(Fmt.clock) ?? "-") · fini \(t.finishedAt.map(Fmt.clock) ?? "EN COURS") · \(Fmt.cost(t.turnCost))")
    }
}

/// Rend un aperçu PNG de la Touch Bar (pour vérifier le design sans la Touch Bar).
func renderPreview(to path: String) {
    let since = Calendar.current.date(byAdding: .day, value: -31, to: Date())!
    let store = UsageStore()
    var s = Snapshot.build(store.entries(since: since))
    let cmds = CommandStore(); cmds.reloadIfNeeded()
    s.attach(turns: store.turns, commands: cmds.commands)
    let root = NSView(frame: NSRect(x: 0, y: 0, width: 1004, height: 30))
    root.wantsLayer = true
    root.layer?.backgroundColor = NSColor.black.cgColor
    root.appearance = NSAppearance(named: .darkAqua)
    let close = NSButton(image: NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: nil)!, target: nil, action: nil)
    close.isBordered = false; close.contentTintColor = .lightGray
    let logo = NSButton(image: sparkImage(size: 20), target: nil, action: nil); logo.isBordered = false
    let st = StatusView(width: 255); st.snap = s
    let cx = ContextView(width: 150); cx.snap = s
    let se = SessionView(width: 180); se.snap = s
    func btn(_ t: String) -> NSButton { let b = NSButton(title: t, target: nil, action: nil); b.bezelColor = Theme.orange.withAlphaComponent(0.55); return b }
    let q1 = btn(cmds.commands.first?.label ?? "—"), q2 = btn(cmds.commands.dropFirst().first?.label ?? "—")
    let more = NSButton(image: NSImage(systemSymbolName: "ellipsis.circle.fill", accessibilityDescription: nil)!, target: nil, action: nil)
    let stack = NSStackView(views: [close, logo, st, cx, se, q1, q2, more])
    stack.spacing = 8
    stack.frame = NSRect(x: 8, y: 0, width: 990, height: 30)
    root.addSubview(stack)
    stack.layoutSubtreeIfNeeded()
    guard let rep = root.bitmapImageRepForCachingDisplay(in: root.bounds) else { return }
    root.cacheDisplay(in: root.bounds, to: rep)
    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    print("Fréquents: \(s.frequent)")
    if let t = s.current { print("En cours: \(t.project) working=\(t.isWorking) tool=\(t.lastTool ?? "-") ctx=\(t.contextTokens)") }
}

/// Rend une animation GIF de démo (scénario fictif dessiné avec les vraies vues de la barre).
func renderDemo(to path: String) {
    let W: CGFloat = 1040, H: CGFloat = 104, scale: CGFloat = 2
    let now = Date()
    let session = Session(start: now.addingTimeInterval(-2.2 * 3600), end: now.addingTimeInterval(2.8 * 3600),
                          last: now)
    func snap(working: Bool, since: TimeInterval, tool: String?, ctx: Int, finished: Bool = false) -> Snapshot {
        var s = Snapshot(); s.loaded = true; s.session = session
        var t = TurnState(file: URL(fileURLWithPath: "/demo"), project: "site_atelier")
        t.model = "claude-opus-5-5"; t.contextTokens = ctx; t.lastTool = tool
        t.turnStart = now.addingTimeInterval(-since); t.lastActivity = now
        if finished { t.finishedAt = now.addingTimeInterval(-5) }
        s.current = t
        return s
    }
    /// Bouton dessiné à la main (les NSButton perdent leur couleur hors écran).
    final class Pill: TBView {
        let title: NSAttributedString, color: NSColor?
        init(_ title: NSAttributedString, color: NSColor?, minW: CGFloat) {
            self.title = title; self.color = color
            super.init(width: max(minW, ceil(title.size().width) + 28))
        }
        required init?(coder: NSCoder) { fatalError() }
        override func draw(_ dirtyRect: NSRect) {
            if let c = color { card(color: c) }
            let sz = title.size()
            title.draw(at: NSPoint(x: color == nil ? 0 : (bounds.width - sz.width) / 2, y: (bounds.height - sz.height) / 2))
        }
    }
    func button(_ title: String, _ color: NSColor, size: CGFloat = 13, minW: CGFloat = 0) -> NSView {
        Pill(NSAttributedString(string: title, attributes: [.font: NSFont.systemFont(ofSize: size, weight: .semibold),
                                                            .foregroundColor: NSColor.white]), color: color, minW: minW)
    }
    func icon(_ name: String, _ tint: NSColor = .lightGray) -> NSButton {
        let b = NSButton(image: NSImage(systemSymbolName: name, accessibilityDescription: nil)!, target: nil, action: nil)
        b.isBordered = false; b.contentTintColor = tint; return b
    }
    func logo() -> NSButton { let b = NSButton(image: sparkImage(size: 20), target: nil, action: nil); b.isBordered = false; return b }
    let orange = Theme.orange.withAlphaComponent(0.55)

    func home(_ s: Snapshot, waiting: Bool = false, compact: Bool = false, blink: Bool = true) -> [NSView] {
        let st = StatusView(width: 255); st.snap = s; st.waitingPermission = waiting
        let cx = ContextView(width: 150); cx.snap = s
        let se = SessionView(width: 180); se.snap = s
        let q2 = compact ? button("🧹 /compact", Theme.red.withAlphaComponent(0.7)) : button("🔁 Réessaie", orange)
        return [icon("xmark.circle.fill"), logo(), st, cx, se, button("▶︎ Oui, continue", orange), q2,
                icon("ellipsis.circle.fill", .white)]
    }
    func permission(pressed: Bool) -> [NSView] {
        let attr = NSMutableAttributedString(string: "🔐 Claude veut utiliser ", attributes: [
            .font: NSFont.systemFont(ofSize: 13, weight: .medium), .foregroundColor: Theme.dim])
        attr.append(NSAttributedString(string: "Bash", attributes: [
            .font: NSFont.systemFont(ofSize: 14, weight: .bold), .foregroundColor: NSColor.white]))
        attr.append(NSAttributedString(string: "  ·  site_atelier", attributes: [
            .font: NSFont.systemFont(ofSize: 12), .foregroundColor: Theme.dim]))
        let l = Pill(attr, color: nil, minW: 0)
        return [icon("xmark.circle.fill"), l,
                button("✅ Oui", pressed ? Theme.green : Theme.green.withAlphaComponent(0.75), size: 14, minW: 120),
                button("♾ Toujours", NSColor.systemBlue.withAlphaComponent(0.7), size: 14, minW: 120),
                button("⛔️ Non", Theme.red.withAlphaComponent(0.75), size: 14, minW: 120)]
    }
    func commands() -> [NSView] {
        var v: [NSView] = [icon("xmark.circle.fill"), icon("chevron.left", .white)]
        for t in ["👍 Oui", "✅ C'est bon", "➡️ Ensuite ?", "📝 Résumé", "🧑‍🎓 Plus simple", "📋 Explique la sélection"] {
            v.append(button(t, orange))
        }
        v.append(button("⏹ Stop", NSColor(srgbRed: 0.55, green: 0.22, blue: 0.2, alpha: 1)))
        return v
    }

    // (vues, légende, durée)
    var scenes: [([NSView], String, Double)] = []
    let tools: [String?] = [nil, "Read", "Read", "Edit", "Edit", "Bash"]
    for (i, tool) in tools.enumerated() {
        scenes.append((home(snap(working: true, since: 64 + Double(i) * 15, tool: tool, ctx: 312_000 + i * 9_000)),
                       "Claude travaille : tu vois ce qu'il fait, depuis combien de temps, et ton contexte", 0.7))
    }
    scenes.append((permission(pressed: false), "Il demande une autorisation : réponds directement sur la Touch Bar", 1.6))
    scenes.append((permission(pressed: true), "Il demande une autorisation : réponds directement sur la Touch Bar", 0.6))
    scenes.append((home(snap(working: true, since: 170, tool: "Bash", ctx: 371_000)),
                   "Il demande une autorisation : réponds directement sur la Touch Bar", 0.8))
    scenes.append((home(snap(working: false, since: 200, tool: "Bash", ctx: 380_000, finished: true)),
                   "Réponse prête : une alerte te prévient", 2.0))
    scenes.append((commands(), "⋯ : tes demandes habituelles en un tap", 2.4))
    for (i, ctx) in [690_000, 760_000, 830_000].enumerated() {
        scenes.append((home(snap(working: false, since: 200, tool: nil, ctx: ctx, finished: true), compact: ctx >= 800_000),
                       "Contexte presque plein : le bouton /compact apparaît", i == 2 ? 2.6 : 0.6))
    }

    guard let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL,
                                                     "com.compuserve.gif" as CFString, scenes.count, nil) else { return }
    CGImageDestinationSetProperties(dest, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
    for (views, caption, delay) in scenes {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: W, height: H))
        root.wantsLayer = true
        root.layer?.backgroundColor = NSColor(white: 0.09, alpha: 1).cgColor
        root.appearance = NSAppearance(named: .darkAqua)
        let bar = NSView(frame: NSRect(x: 18, y: 14, width: W - 36, height: 40))
        bar.wantsLayer = true; bar.layer?.backgroundColor = NSColor.black.cgColor; bar.layer?.cornerRadius = 8
        root.addSubview(bar)
        let stack = NSStackView(views: views); stack.spacing = 8
        stack.frame = NSRect(x: 8, y: 5, width: bar.bounds.width - 16, height: 30)
        stack.setHuggingPriority(.defaultLow, for: .horizontal)
        stack.distribution = .gravityAreas
        bar.addSubview(stack)
        let cap = NSTextField(labelWithString: caption)
        cap.font = NSFont.systemFont(ofSize: 17, weight: .semibold); cap.textColor = NSColor(white: 0.92, alpha: 1)
        cap.frame = NSRect(x: 20, y: 66, width: W - 40, height: 24)
        root.addSubview(cap)
        root.layoutSubtreeIfNeeded()
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W * scale), pixelsHigh: Int(H * scale),
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = root.bounds.size
        root.cacheDisplay(in: root.bounds, to: rep)
        if let img = rep.cgImage {
            CGImageDestinationAddImage(dest, img, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay]] as CFDictionary)
        }
    }
    print(CGImageDestinationFinalize(dest) ? "GIF → \(path)" : "échec GIF")
}

let args = CommandLine.arguments
if let i = args.firstIndex(of: "--demo"), i + 1 < args.count {
    renderDemo(to: args[i + 1])
} else if let i = args.firstIndex(of: "--preview"), i + 1 < args.count {
    renderPreview(to: args[i + 1])
} else if args.contains("--dump") {
    dump()
} else if let i = args.firstIndex(of: "--render-icon"), i + 1 < args.count {
    renderIcon(to: args[i + 1])
} else {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
