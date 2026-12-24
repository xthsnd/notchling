import AppKit
import Foundation
import UniformTypeIdentifiers

struct ChatMessage: Identifiable, Equatable {
    enum Role { case user, assistant }
    let id = UUID()
    let role: Role
    var text: String
    var isError = false
    var toolNotes: [String] = []
    var attachmentName: String?
}

/// A file attached to the next message: image, PDF or text.
struct Attachment: Identifiable, Equatable {
    let id = UUID()
    let name: String
    let icon: String
    let block: [String: String]  // flattened: type, media_type, data | text

    static func make(from url: URL) -> Attachment? {
        let name = url.lastPathComponent
        guard let type = UTType(filenameExtension: url.pathExtension),
              let data = try? Data(contentsOf: url) else { return nil }
        if type.conforms(to: .image) {
            let direct: [UTType: String] = [.png: "image/png", .jpeg: "image/jpeg", .gif: "image/gif", .webP: "image/webp"]
            if let mt = direct.first(where: { type.conforms(to: $0.key) })?.value, data.count < 3_500_000 {
                return Attachment(name: name, icon: "photo", block: ["kind": "image", "media_type": mt, "data": data.base64EncodedString()])
            }
            guard let jpeg = downscaledJPEG(data) else { return nil }
            return Attachment(name: name, icon: "photo", block: ["kind": "image", "media_type": "image/jpeg", "data": jpeg.base64EncodedString()])
        }
        if type.conforms(to: .pdf), data.count < 25_000_000 {
            return Attachment(name: name, icon: "doc.richtext", block: ["kind": "pdf", "data": data.base64EncodedString()])
        }
        if type.conforms(to: .text) || type.conforms(to: .sourceCode) || type.conforms(to: .json),
           data.count < 400_000, let text = String(data: data, encoding: .utf8) {
            return Attachment(name: name, icon: "doc.text", block: ["kind": "text", "text": text])
        }
        return nil
    }

    static func screenshot(_ cg: CGImage) -> Attachment? {
        guard let jpeg = jpeg(cg) else { return nil }
        return Attachment(name: "Screenshot", icon: "macwindow", block: ["kind": "image", "media_type": "image/jpeg", "data": jpeg.base64EncodedString()])
    }

    private static func downscaledJPEG(_ data: Data) -> Data? {
        guard let img = NSImage(data: data), let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        return jpeg(cg)
    }

    private static func jpeg(_ cg: CGImage) -> Data? {
        let maxSide: CGFloat = 1800
        let scale = min(1, maxSide / CGFloat(max(cg.width, cg.height)))
        let w = Int(CGFloat(cg.width) * scale), h = Int(CGFloat(cg.height) * scale)
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let out = ctx.makeImage() else { return nil }
        return NSBitmapImageRep(cgImage: out).representation(using: .jpeg, properties: [.compressionFactor: 0.82])
    }

    var apiBlock: [String: Any] {
        switch block["kind"] {
        case "image":
            return ["type": "image", "source": ["type": "base64", "media_type": block["media_type"]!, "data": block["data"]!]]
        case "pdf":
            return ["type": "document", "title": name, "source": ["type": "base64", "media_type": "application/pdf", "data": block["data"]!]]
        default:
            return ["type": "text", "text": "Attached file: \(name)\n<file>\n\(block["text"] ?? "")\n</file>"]
        }
    }
}

/// Tools Claude may call to act inside Notchling.
enum ChatTools {
    private static func tool(_ name: String, _ description: String,
                             _ props: [String: [String: Any]] = [:], required: [String]? = nil) -> [String: Any] {
        [
            "name": name, "description": description, "strict": true, "eager_input_streaming": true,
            "input_schema": ["type": "object", "properties": props,
                             "required": required ?? Array(props.keys), "additionalProperties": false] as [String: Any],
        ]
    }

    static let definitions: [[String: Any]] = [
        tool("control_music", "Control the user's music player (Apple Music or Spotify).",
             ["action": ["type": "string", "enum": ["play", "pause", "toggle", "next", "previous"]]]),
        tool("set_volume", "Set the music player's volume (0-100).",
             ["volume": ["type": "integer", "description": "0 to 100"]]),
        tool("search_music", "Search for music and open the results in the chosen service.",
             ["query": ["type": "string"], "service": ["type": "string", "enum": ["spotify", "apple_music", "youtube"]]]),
        tool("set_timer", "Start a timer or pomodoro shown in the notch.",
             ["minutes": ["type": "number", "description": "Minutes, 0.1-600"], "label": ["type": "string"]]),
        tool("add_task", "Add an item to the user's Notchling task list / notes.", ["text": ["type": "string"]]),
        tool("complete_task", "Mark the first open task containing the given text as done.", ["text": ["type": "string"]]),
        tool("get_tasks", "Get the user's Notchling tasks (open and done)."),
        tool("set_reminder", "Remind the user of something at a later time. Work out the minutes from the current time in the context line.",
             ["text": ["type": "string"], "minutes_from_now": ["type": "number"]]),
        tool("get_reminders", "List the user's upcoming reminders."),
        tool("add_note", "Append text to the user's scratchpad notes (free text; use add_task for to-dos).", ["text": ["type": "string"]]),
        tool("get_notes", "Read the user's scratchpad notes."),
        tool("keep_awake", "Stop the computer from going to sleep, or allow it again.",
             ["on": ["type": "boolean"], "minutes": ["type": "number", "description": "How long; 0 = until turned off"]]),
        tool("get_listening_history", "Today's listening history and stats."),
        tool("get_system_status", "Battery, CPU, memory and the exact time."),
        tool("get_calendar", "The user's calendar events for the next 24 hours."),
        tool("get_weather", "Current weather and a short forecast for the user's chosen city."),
        tool("notchi_emote", "You (the mascot) react with an animation and a very short speech bubble.",
             ["mood": ["type": "string", "enum": ["happy", "dancing", "sad", "thinking", "sleeping", "listening"]],
              "bubble": ["type": "string", "description": "Max ~6 words"]]),
    ]
}

/// Streaming chat with Claude over the Messages API (raw HTTP + SSE), with a tool loop.
@Observable @MainActor
final class ChatModel {

    var messages: [ChatMessage] = []
    var input = ""
    var isStreaming = false
    var hasReceivedText = false
    var attachment: Attachment?
    var attachmentError: String?

    @ObservationIgnored var systemPromptProvider: () -> String = { "" }
    @ObservationIgnored var modelProvider: () -> String = { ClaudeModelChoice.opus.rawValue }
    @ObservationIgnored var contextProvider: () -> String = { "" }
    @ObservationIgnored var toolRunner: (String, [String: Any]) async -> (result: String, note: String) = { _, _ in ("", "") }
    @ObservationIgnored var onFinish: (Bool) -> Void = { _ in }
    @ObservationIgnored private var task: Task<Void, Never>?
    /// Full API transcript (assistant blocks kept unchanged, append-only).
    @ObservationIgnored private var apiMessages: [[String: Any]] = []

    func attach(_ url: URL) {
        attachmentError = nil
        if let a = Attachment.make(from: url) { attachment = a } else {
            attachmentError = tr("Can't attach this file type: \(url.lastPathComponent)", "Ezt a fájltípust nem tudom csatolni: \(url.lastPathComponent)")
        }
    }

    func send(_ preset: String? = nil) {
        let text = (preset ?? input).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty || attachment != nil, !isStreaming else { return }
        if preset == nil { input = "" }
        let shown = text.isEmpty ? tr("What do you see here?", "Mit látsz ezen?") : text
        var content: [[String: Any]] = []
        if let attachment { content.append(attachment.apiBlock) }
        content.append(["type": "text", "text": "[Context: \(contextProvider())]\n\n\(shown)"])
        let snapshot = apiMessages.count
        apiMessages.append(["role": "user", "content": content])
        messages.append(ChatMessage(role: .user, text: shown, attachmentName: attachment?.name))
        messages.append(ChatMessage(role: .assistant, text: ""))
        attachment = nil
        isStreaming = true
        hasReceivedText = false
        task = Task { await runTurn(snapshot: snapshot) }
    }

    func stop() { task?.cancel() }

    func clear() {
        stop()
        messages = []
        apiMessages = []
        attachment = nil
    }

    // MARK: Turn handling

    private func appendText(_ t: String) {
        guard !messages.isEmpty else { return }
        messages[messages.count - 1].text += t
        hasReceivedText = true
    }

    private func addNote(_ n: String) {
        guard !messages.isEmpty, !n.isEmpty else { return }
        messages[messages.count - 1].toolNotes.append(n)
    }

    private func fail(_ message: String, snapshot: Int) {
        apiMessages.removeSubrange(snapshot...)
        guard !messages.isEmpty else { return }
        messages[messages.count - 1].text = message
        messages[messages.count - 1].isError = true
        onFinish(false)
    }

    private func runTurn(snapshot: Int) async {
        defer { isStreaming = false; task = nil }
        guard let credential = await ClaudeAuth.resolve() else {
            fail(tr("No Claude access yet. Open ⚙︎ Settings, or run in Terminal: ant auth login", "Még nincs Claude hozzáférés. Nyisd meg a ⚙︎ beállításokat, vagy futtasd terminálban: ant auth login"), snapshot: snapshot)
            return
        }
        do {
            for _ in 0..<8 {
                let (blocks, stop, invalid) = try await streamOnce(credential)
                apiMessages.append(["role": "assistant", "content": blocks])
                if stop == "refusal" {
                    appendText(hasReceivedText ? tr("\n\n_(I have to stop here)_", "\n\n_(itt meg kell állnom)_") : tr("I can't help with that one. 🙈", "Erre most nem tudok válaszolni. 🙈"))
                    break
                }
                guard stop == "tool_use" else {
                    if stop == "max_tokens" { appendText(" …") }
                    break
                }
                var results: [[String: Any]] = []
                for b in blocks where b["type"] as? String == "tool_use" {
                    guard let id = b["id"] as? String, let name = b["name"] as? String else { continue }
                    if invalid.contains(id) {
                        results.append(["type": "tool_result", "tool_use_id": id, "is_error": true,
                                        "content": "INVALID_JSON: the input was not valid JSON, please retry."])
                        continue
                    }
                    let (out, note) = await toolRunner(name, b["input"] as? [String: Any] ?? [:])
                    addNote(note)
                    results.append(["type": "tool_result", "tool_use_id": id, "content": out])
                }
                apiMessages.append(["role": "user", "content": results])
                if hasReceivedText { appendText("\n\n") }
            }
            if let last = messages.last, last.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                if last.toolNotes.isEmpty { fail(tr("Got an empty reply.", "Üres válasz érkezett."), snapshot: snapshot); return }
                messages[messages.count - 1].text = tr("Done! ✨", "Kész! ✨")
            } else {
                messages[messages.count - 1].text = messages[messages.count - 1].text.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            onFinish(true)
        } catch let e as ChatError {
            fail(e.message, snapshot: snapshot)
        } catch {
            if Task.isCancelled || (error as? URLError)?.code == .cancelled {
                apiMessages.removeSubrange(snapshot...)
                if messages.last?.text.isEmpty == true { messages.removeLast(2) } else { appendText(" …") }
            } else {
                fail(tr("Couldn't reach Claude: ", "Nem sikerült elérni Claude-ot: ") + error.localizedDescription, snapshot: snapshot)
            }
        }
    }

    struct ChatError: Error { let message: String }

    /// One streamed request. Returns the assistant content blocks exactly as sent by the API.
    private func streamOnce(_ credential: Credential) async throws -> ([[String: Any]], String?, Set<String>) {
        var req = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        req.httpMethod = "POST"
        req.timeoutInterval = 300
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        switch credential {
        case .apiKey(let key, _): req.setValue(key, forHTTPHeaderField: "x-api-key")
        case .bearer(let token): req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        let model = modelProvider()
        var body: [String: Any] = [
            "model": model,
            "max_tokens": 16000,
            "stream": true,
            "system": systemPromptProvider(),
            "tools": ChatTools.definitions,
            "messages": apiMessages,
            "output_config": ["effort": "low"],
        ]
        // Server-side refusal fallback exists for Opus/Sonnet 5.5, not Haiku 5.5.
        if model != ClaudeModelChoice.haiku.rawValue {
            body["fallbacks"] = "default"
            req.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
        }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, response) = try await URLSession.shared.bytes(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status != 200 {
            var data = Data()
            for try await b in bytes { data.append(b) }
            throw ChatError(message: Self.errorMessage(status: status, data: data))
        }

        var blocks: [Int: [String: Any]] = [:]
        var partialJSON: [Int: String] = [:]
        var invalid: Set<String> = []
        var stop: String?

        for try await line in bytes.lines {
            guard line.hasPrefix("data:") else { continue }
            let json = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
            guard let obj = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
                  let type = obj["type"] as? String else { continue }
            let index = obj["index"] as? Int ?? 0
            switch type {
            case "content_block_start":
                guard let block = obj["content_block"] as? [String: Any] else { break }
                if block["type"] as? String == "text", hasReceivedText,
                   let last = messages.last?.text, !last.hasSuffix("\n") { appendText("\n\n") }
                blocks[index] = block
                partialJSON[index] = ""
            case "content_block_delta":
                guard let d = obj["delta"] as? [String: Any], var block = blocks[index] else { break }
                switch d["type"] as? String {
                case "text_delta":
                    let t = d["text"] as? String ?? ""
                    block["text"] = (block["text"] as? String ?? "") + t
                    appendText(t)
                case "thinking_delta":
                    block["thinking"] = (block["thinking"] as? String ?? "") + (d["thinking"] as? String ?? "")
                case "signature_delta":
                    block["signature"] = d["signature"] as? String ?? ""
                case "input_json_delta":
                    partialJSON[index, default: ""] += d["partial_json"] as? String ?? ""
                default: break
                }
                blocks[index] = block
            case "content_block_stop":
                guard var block = blocks[index], block["type"] as? String == "tool_use" else { break }
                let raw = partialJSON[index] ?? ""
                if raw.isEmpty {
                    block["input"] = [String: Any]()
                } else if let parsed = try? JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any] {
                    block["input"] = parsed
                } else {
                    block["input"] = [String: Any]()
                    if let id = block["id"] as? String { invalid.insert(id) }
                }
                blocks[index] = block
            case "message_delta":
                if let d = obj["delta"] as? [String: Any], let s = d["stop_reason"] as? String { stop = s }
            case "error":
                let msg = (obj["error"] as? [String: Any])?["message"] as? String ?? "?"
                throw ChatError(message: tr("Error: ", "Hiba: ") + msg)
            default: break
            }
        }
        let ordered = blocks.keys.sorted().compactMap { blocks[$0] }
        return (ordered, stop, invalid)
    }

    private static func errorMessage(status: Int, data: Data) -> String {
        let apiMessage = ((try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? [String: Any])?["message"] as? String
        switch status {
        case 401: return tr("Invalid API key or expired sign-in (401). Check ⚙︎ Settings.", "Érvénytelen API kulcs vagy lejárt bejelentkezés (401). Nézd meg a ⚙︎ beállításokat.")
        case 429: return tr("Too many requests, wait a moment (429).", "Túl sok kérés, várj egy kicsit (429).")
        case 529: return tr("Claude is overloaded, try again in a few seconds.", "Claude most túlterhelt, próbáld újra pár másodperc múlva.")
        default: return tr("Error", "Hiba") + " (\(status)): \(apiMessage ?? "?")"
        }
    }
}
