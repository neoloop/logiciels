import XCTest
@testable import VerbatimCore

final class CoreTests: XCTestCase {
    var temp: URL!
    override func setUpWithError() throws {
        temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
    }
    override func tearDown() { try? FileManager.default.removeItem(at: temp) }

    func sample() -> Recording {
        Recording(title: "Point projet", createdAt: Date(timeIntervalSince1970: 1_800_000_000), duration: 65, source: .call,
                  state: .transcribed, speakers: [.me, .others],
                  segments: [Segment(start: 1, end: 3, text: "Bonjour à tous.", speakerID: "moi"),
                             Segment(start: 62.5, end: 65, text: "On livre jeudi.", speakerID: "autres")],
                  summary: Summary(title: "T", overview: "Livraison jeudi.",
                                   sections: [.init(heading: "Décisions", bullets: ["Livrer jeudi"]), .init(heading: "Vide", bullets: [])],
                                   actions: [ActionItem(task: "Prévenir le client", owner: "Léa", due: "mercredi")], engine: "Test"))
    }

    func testSegmentsSplitOnPauseAndLongSentence() {
        let s = TranscriptBuilder.segments(from: [.init("Bonjour", 0, 1), .init(" à tous.", 1, 2), .init("Suite", 5, 6)], speakerID: nil)
        XCTAssertEqual(s.map(\.text), ["Bonjour à tous.", "Suite"])
        XCTAssertEqual(s[1].start, 5)
        let long = String(repeating: "mot ", count: 80) + "fin."
        XCTAssertEqual(TranscriptBuilder.segments(from: [.init(long, 0, 20), .init(" Après", 20.1, 21)], speakerID: nil).count, 2)
    }

    func testMergeDropsEchoButKeepsOwnSpeech() {
        let system = [Segment(start: 10, end: 14, text: "Nous allons livrer le projet jeudi", speakerID: "autres")]
        let mic = [Segment(start: 10.2, end: 14.1, text: "nous allons livrer le projet jeudi.", speakerID: "moi"),
                   Segment(start: 12, end: 13, text: "D'accord", speakerID: "moi"),
                   Segment(start: 60, end: 63, text: "Nous allons livrer le projet jeudi", speakerID: "moi")]
        let merged = TranscriptBuilder.merge(mic: mic, system: system)
        XCTAssertEqual(merged.map(\.start), [10, 12, 60])
        XCTAssertEqual(merged.map(\.speakerID), ["autres", "moi", "moi"])
    }

    func testChunksKeepEveryWord() {
        let lines = (0..<50).map { "ligne \($0) avec du texte" } + [String(repeating: "abc ", count: 100), String(repeating: "x", count: 250)]
        let chunks = TranscriptText.chunks(lines, maxCharacters: 100)
        XCTAssertTrue(chunks.allSatisfy { $0.count <= 100 && !$0.isEmpty })
        let strip = { (s: String) in s.filter { !$0.isWhitespace } }
        XCTAssertEqual(strip(chunks.joined()), strip(lines.joined()))
    }

    func testMarkdownAndSRT() {
        let md = Exporter.markdown(sample(), timeZone: TimeZone(identifier: "Europe/Paris")!)
        XCTAssertTrue(md.contains("- [ ] Prévenir le client (Léa, mercredi)"))
        XCTAssertTrue(md.contains("**Interlocuteurs** `01:02`"))
        XCTAssertFalse(md.contains("Vide"))
        XCTAssertTrue(md.contains("```mermaid\nmindmap\n  root((\"Point projet\"))\n"))
        XCTAssertTrue(Exporter.srt(sample()).contains("2\n00:01:02,500 --> 00:01:05,000\nInterlocuteurs : On livre jeudi."))
        XCTAssertEqual(Exporter.fileName("Point 1/2 : suite?"), "Point 1-2 - suite-")
        XCTAssertEqual(Exporter.fileName(" ... "), "Enregistrement")
    }

    func testSearchIgnoresAccentsAndCase() {
        XCTAssertTrue(sample().matches("LEA prevenir"))
        XCTAssertFalse(sample().matches("jeudi budget"))
    }

    func testStoreRoundTripAndCorruptFile() throws {
        let store = RecordingStore(root: temp)
        let recording = sample()
        let audio = temp.appendingPathComponent("src.bin")
        try Data([1, 2]).write(to: audio)
        try store.addAudio(from: audio, named: "micro.m4a", to: recording)
        try store.addAudio(from: audio, named: "micro.m4a", to: recording)
        try store.save(recording)
        let bad = temp.appendingPathComponent("abîmé")
        try FileManager.default.createDirectory(at: bad, withIntermediateDirectories: true)
        try Data("{".utf8).write(to: bad.appendingPathComponent("recording.json"))
        let listing = try store.list()
        XCTAssertEqual(listing.recordings, [recording])
        XCTAssertEqual(listing.unreadable, ["abîmé"])
        try store.delete(recording)
        XCTAssertTrue(try store.list().recordings.isEmpty)
    }

    func testDraftSurvivesCrashAndPadsSilence() throws {
        var recording = sample()
        recording.tracks = [AudioTrack(file: "micro.m4a", speakerID: "moi")]
        let draft = try Draft.create(recording, in: temp)
        let writer = try PCMFileWriter(url: draft.rawURL(recording.tracks[0]))
        try writer.append(Data(count: 3200), at: 0)      // 0,1 s
        try writer.append(Data(count: 3200), at: 0.15)   // gigue ignorée
        try writer.append(Data(count: 3200), at: 2)      // trou comblé
        XCTAssertEqual(writer.writtenFrames, 32_000 + 1_600)
        // Pas de close() : simulation d'un plantage.
        let found = Draft.pending(in: temp)
        XCTAssertEqual(found.map(\.recording), [recording])
        XCTAssertEqual(try Data(contentsOf: found[0].rawURL(recording.tracks[0])).count, 67_200)
    }

    func testClaudeRequest() throws {
        let request = try ClaudeAPI.request(recording: sample(), apiKey: "k")
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: request.httpBody!) as? [String: Any])
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-api-key"), "k")
        XCTAssertEqual(body["model"] as? String, "claude-opus-5-6")
        XCTAssertNil(body["temperature"])
        let messages = try XCTUnwrap(body["messages"] as? [[String: Any]])
        XCTAssertTrue((messages[0]["content"] as! String).contains("[01:02] Interlocuteurs : On livre jeudi."))
        XCTAssertThrowsError(try ClaudeAPI.request(recording: Recording(title: "", source: .imported), apiKey: "k"))
    }

    func testClaudeResponses() throws {
        func reply(_ stop: String, _ text: String) throws -> Data {
            try JSONSerialization.data(withJSONObject: ["stop_reason": stop, "content": [["type": "thinking", "thinking": ""], ["type": "text", "text": text]]])
        }
        let json = #"{"title":"A","overview":"B","sections":[{"heading":"H","bullets":["x"]}],"actions":[{"task":"t","owner":"","due":""}]}"#
        let summary = try ClaudeAPI.parse(reply("end_turn", json), status: 200)
        XCTAssertEqual(summary.actions.first?.task, "t")
        for (stop, error) in [("refusal", SummaryError.refused), ("max_tokens", .truncated), ("schema_enforcement_failed", .unreadable)] {
            XCTAssertThrowsError(try ClaudeAPI.parse(reply(stop, json), status: 200)) { XCTAssertEqual($0 as? SummaryError, error) }
        }
        XCTAssertThrowsError(try ClaudeAPI.parse(Data(#"{"error":{"message":"non"}}"#.utf8), status: 401)) {
            XCTAssertEqual($0 as? SummaryError, .http(401, "non"))
        }
    }

    func testNewSummaryKeepsCheckedTasks() {
        var old = sample().summary!
        old.actions[0].done = true
        var new = sample().summary!
        new.actions.append(ActionItem(task: "prévenir le client"))
        new.keepProgress(from: old)
        XCTAssertEqual(new.actions[0].id, old.actions[0].id)
        XCTAssertEqual(new.actions.map(\.done), [true, false])
        XCTAssertNotEqual(new.actions[1].id, old.actions[0].id)
    }

    func testPastedText() throws {
        XCTAssertNil(Recording.fromText(" \n\n ", title: "", template: .meeting))
        var recording = try XCTUnwrap(Recording.fromText("Décision : livrer jeudi.\r\n\n  - Léa prévient le client\n", title: " ", template: .meeting))
        XCTAssertFalse(recording.titleIsCustom)
        XCTAssertEqual(recording.segments.map(\.text), ["Décision : livrer jeudi.", "- Léa prévient le client"])
        let body = String(decoding: try ClaudeAPI.request(recording: recording, apiKey: "k").httpBody!, as: UTF8.self)
        XCTAssertTrue(body.contains("texte collé"))
        XCTAssertFalse(body.contains("[00:00]"))
        recording.summary = sample().summary
        let md = Exporter.markdown(recording)
        XCTAssertTrue(md.contains("## Texte d'origine\n\nDécision : livrer jeudi."))
        XCTAssertFalse(md.contains("00:00"))
        XCTAssertTrue(md.contains("```mermaid"))
        let store = RecordingStore(root: temp)
        try store.save(recording)
        XCTAssertEqual(try store.list().recordings.first?.source, .text)
        XCTAssertTrue(try Recording.fromText("a", title: "Point", template: .memo).map(\.titleIsCustom)!)
    }

    func testCallDetector() {
        var d = CallDetector()
        XCTAssertNil(d.update(bundleIDsUsingMic: ["us.zoom.xos"]))
        XCTAssertNil(d.update(bundleIDsUsingMic: []))
        XCTAssertNil(d.update(bundleIDsUsingMic: ["us.zoom.xos", "com.exemple.autre"]))
        XCTAssertEqual(d.update(bundleIDsUsingMic: ["us.zoom.xos"]), .started("Zoom"))
        XCTAssertNil(d.update(bundleIDsUsingMic: []))
        XCTAssertNil(d.update(bundleIDsUsingMic: ["us.zoom.xos"]))
        XCTAssertNil(d.update(bundleIDsUsingMic: []))
        XCTAssertNil(d.update(bundleIDsUsingMic: []))
        XCTAssertEqual(d.update(bundleIDsUsingMic: []), .ended("Zoom"))
        XCTAssertNil(CallDetector.appName("com.apple.VoiceMemos"))
    }

    func testMindMap() throws {
        var recording = sample()
        recording.summary!.actions.append(ActionItem(task: "Dire \"ok\"", owner: ""))
        let map = try XCTUnwrap(MindMap.build(recording))
        XCTAssertEqual(map.children.map(\.text), ["Décisions", "Actions"])
        XCTAssertEqual(map.children[1].children.map(\.text), ["Léa", "Dire \"ok\""])
        XCTAssertTrue(MindMap.mermaid(map).contains("[\"Dire 'ok'\"]"))
        recording.summary = nil
        XCTAssertNil(MindMap.build(recording))
    }

    func testObsidianKeepsUserEdits() throws {
        var recording = sample()
        let note = try Obsidian.send(recording, vault: temp)
        XCTAssertTrue(FileManager.default.fileExists(atPath: note.path))
        let tasks = temp.appendingPathComponent(Obsidian.tasksName)
        var text = try String(contentsOf: tasks, encoding: .utf8)
        XCTAssertTrue(text.contains("- [ ] Prévenir le client (Léa, mercredi)"))
        text = text.replacingOccurrences(of: "- [ ] Prévenir", with: "- [x] Bien prévenir") + "\n## À moi\n- [ ] perso\n"
        try text.write(to: tasks, atomically: true, encoding: .utf8)
        recording.summary!.actions.append(ActionItem(task: "Relancer"))
        try Obsidian.send(recording, vault: temp)
        let after = try String(contentsOf: tasks, encoding: .utf8)
        XCTAssertEqual(after.components(separatedBy: "révenir").count, 2)
        XCTAssertTrue(after.contains("- [x] Bien prévenir"))
        XCTAssertLessThan(after.range(of: "Relancer")!.lowerBound, after.range(of: "## À moi")!.lowerBound)
        var twin = sample(); twin.id = UUID()
        XCTAssertNotEqual(try Obsidian.send(twin, vault: temp), note)
        XCTAssertEqual(try Obsidian.send(recording, vault: temp), note)
    }

    func testOneNote() throws {
        var recording = sample()
        recording.summary!.actions[0].task = "Vérifier A < B & C"
        let html = OneNote.html(recording)
        XCTAssertTrue(html.contains("<p data-tag=\"to-do\">Vérifier A &lt; B &amp; C (Léa, mercredi)</p>"))
        let request = OneNote.pageRequest(recording, token: "t")
        XCTAssertEqual(request.url?.absoluteString, "https://graph.microsoft.com/v1.0/me/onenote/pages?sectionName=Verbatim")
        let form = String(decoding: OneNote.tokenRequest(clientID: "id", refreshToken: "a+b/c=&d").httpBody!, as: UTF8.self)
        XCTAssertTrue(form.contains("refresh_token=a%2Bb%2Fc%3D%26d"))
        XCTAssertEqual(OneNote.poll(Data(#"{"error":"authorization_pending"}"#.utf8)), .waiting)
        XCTAssertEqual(OneNote.poll(Data(#"{"error":"slow_down"}"#.utf8)), .slowDown)
        XCTAssertEqual(OneNote.poll(Data(#"{"access_token":"a","refresh_token":"r"}"#.utf8)), .token(access: "a", refresh: "r"))
    }
}
