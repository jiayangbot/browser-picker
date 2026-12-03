import Foundation

enum TimedProcess {
    static func run(
        executable: String,
        arguments: [String],
        timeout: TimeInterval = 15
    ) throws -> (data: Data, exitCode: Int32) {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: executable)
        task.arguments = arguments
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = pipe
        let exited = DispatchSemaphore(value: 0)
        task.terminationHandler = { _ in exited.signal() }
        try task.run()

        let handle = pipe.fileHandleForReading
        let dataLock = NSLock()
        var collected = Data()
        let readGroup = DispatchGroup()
        readGroup.enter()
        DispatchQueue.global(qos: .utility).async {
            let chunk = (try? handle.readToEnd()) ?? Data()
            dataLock.lock()
            collected.append(chunk)
            dataLock.unlock()
            readGroup.leave()
        }

        let wait = exited.wait(timeout: .now() + timeout)
        if wait == .timedOut {
            task.terminate()
            _ = exited.wait(timeout: .now() + 2)
            throw NSError(domain: "TimedProcess", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "process timed out after \(timeout)s",
            ])
        }
        _ = readGroup.wait(timeout: .now() + 0.5)
        dataLock.lock()
        let data = collected
        dataLock.unlock()
        return (data, task.terminationStatus)
    }
}
