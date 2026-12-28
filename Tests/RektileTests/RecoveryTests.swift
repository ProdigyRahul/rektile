import Foundation
import Testing

@testable import Rektile

struct RecoveryTests {
    private func marker(_ pid: pid_t, _ bundle: String = "app.rektile.sample") -> ParkedFrame {
        ParkedFrame(
            pid: pid, launched: 788_000_000.123456, bundleID: bundle,
            original: CGRect(x: -1200.5, y: 33, width: 864, height: 996.25),
            parked: CGRect(x: 1727, y: 997, width: 864, height: 996), minimized: pid.isMultiple(of: 2))
    }

    private func withJournal(_ body: (RecoveryJournal, URL) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("nested/recovery.json")
        try body(RecoveryJournal(url: url), url)
    }

    @Test func recordsSurviveExactly() throws {
        try withJournal { journal, url in
            #expect(journal.read().isEmpty)
            let names = ["", "plain", "quote\" slash\\ / é漢😀", "line\nfeed\t\u{0}\u{1f}\u{7f}\u{2028}"]
            let frames = names.enumerated().map { marker(pid_t($0.offset), $0.element) }
            try journal.save(frames)
            #expect(journal.read() == frames)
            #expect(RecoveryJournal(url: url).read() == frames)
            let mode = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions]
            #expect(mode as? Int == 0o600)
            var broken = marker(1)
            broken.original.origin.x = .infinity
            #expect(throws: (any Error).self) { try journal.save([broken]) }
            #expect(journal.read() == frames)
        }
    }

    @Test func shorterRecordsReplaceLongerOnes() throws {
        try withJournal { journal, url in
            for count in [1, 12, 3, 0, 5, 1, 0] {
                let frames = (0..<count).map { marker(pid_t($0)) }
                try journal.save(frames)
                #expect(journal.read() == frames)
                // Every state on disk must be one complete JSON document.
                let data = try Data(contentsOf: url)
                #expect((try JSONSerialization.jsonObject(with: data) as? [Any])?.count == count)
            }
        }
    }

    @Test func readsTheFormatOfEarlierReleases() throws {
        try withJournal { journal, url in
            try journal.save([])
            try Data(
                """
                [{"pid":7,"bundleID":"a.b","original":[[1,33],[864,996]],"parked":[[1727,997],[864,996]],
                "minimized":true,"launched":788000000.5}]
                """.utf8
            ).write(to: url, options: .atomic)
            let frame = try #require(journal.read().first)
            #expect(
                frame.pid == 7 && frame.bundleID == "a.b" && frame.minimized && frame.launched == 788_000_000.5)
            #expect(frame.original == CGRect(x: 1, y: 33, width: 864, height: 996))
            // The path now leads to another file. Do not write to the old one.
            try journal.save([marker(9)])
            #expect(journal.read() == [marker(9)])
        }
    }

    @Test func recreatesARemovedFolderAndReportsAFailure() throws {
        try withJournal { journal, url in
            try journal.save([marker(1)])
            try FileManager.default.removeItem(at: url.deletingLastPathComponent())
            try journal.save([marker(2)])
            #expect(journal.read() == [marker(2)])
            journal.remove()
            #expect(!FileManager.default.fileExists(atPath: url.path))
            journal.remove()
            try journal.save([marker(3)])
            #expect(journal.read() == [marker(3)])
            // A file cannot serve as the folder.
            let blocked = RecoveryJournal(url: url.appendingPathComponent("recovery.json"))
            #expect(throws: (any Error).self) { try blocked.save([marker(4)]) }
            #expect(journal.read() == [marker(3)])
        }
    }
}
