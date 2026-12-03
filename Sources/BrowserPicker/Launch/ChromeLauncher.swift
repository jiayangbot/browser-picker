import Foundation

enum ChromeLauncher {
    static func launch(
        applicationPath: String,
        profileDirectory: String,
        url: URL?,
        newWindowIfCold: Bool
    ) throws {
        var args = ["-na", applicationPath, "--args", "--profile-directory=\(profileDirectory)"]
        if newWindowIfCold {
            args.append("--new-window")
        }
        if let url {
            args.append(url.absoluteString)
        }

        let result = try TimedProcess.run(
            executable: "/usr/bin/open",
            arguments: args,
            timeout: 15
        )
        guard result.exitCode == 0 else {
            throw NSError(domain: "ChromeLauncher", code: Int(result.exitCode), userInfo: [
                NSLocalizedDescriptionKey: "browser launch failed (exit \(result.exitCode))",
            ])
        }
    }
}
