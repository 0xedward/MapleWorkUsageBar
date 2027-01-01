import Foundation

/// The only places the app will look for Maple Agent.
public enum MapleCLI {
    static func candidateURLs(home: URL) -> [URL] {
        [
            URL(fileURLWithPath: "/Applications/Maple Agent.app/Contents/MacOS/maple-agent"),
            home
                .appendingPathComponent("Applications", isDirectory: true)
                .appendingPathComponent("Maple Agent.app", isDirectory: true)
                .appendingPathComponent("Contents/MacOS/maple-agent"),
        ]
    }

    public static func installedURL(
        fileManager: FileManager = .default,
        home: URL? = nil
    ) -> URL? {
        let home = (home ?? fileManager.homeDirectoryForCurrentUser).standardizedFileURL
        return candidateURLs(home: home).first {
            isRunnableFile($0, fileManager: fileManager)
        }
    }

    static func isRunnableFile(_ url: URL, fileManager: FileManager = .default) -> Bool {
        guard fileManager.isExecutableFile(atPath: url.path),
              let values = try? url.resourceValues(forKeys: [.isRegularFileKey]),
              values.isRegularFile == true
        else {
            return false
        }
        return true
    }
}
