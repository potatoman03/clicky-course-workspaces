//
//  ClickyDebugLog.swift
//  leanring-buddy
//
//  Lightweight local diagnostics for permission/onboarding races.
//

import Foundation

enum ClickyDebugLog {
    private static let formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    static func write(_ message: String) {
        let logsDirectory = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Logs", isDirectory: true)
            .appendingPathComponent("Clicky", isDirectory: true)

        do {
            try FileManager.default.createDirectory(at: logsDirectory, withIntermediateDirectories: true)
            let logURL = logsDirectory.appendingPathComponent("permissions.log")
            let line = "\(formatter.string(from: Date())) \(message)\n"
            let data = Data(line.utf8)

            if FileManager.default.fileExists(atPath: logURL.path) {
                let handle = try FileHandle(forWritingTo: logURL)
                try handle.seekToEnd()
                try handle.write(contentsOf: data)
                try handle.close()
            } else {
                try data.write(to: logURL, options: .atomic)
            }
        } catch {
            print("Clicky debug log failed: \(error)")
        }
    }
}
