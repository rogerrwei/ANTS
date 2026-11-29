import ANTSCore
import Darwin
import Foundation

/// Owns the XMRig child. Pausing freezes it in place so RandomX stays in memory.
final class MinerProcess {
    private(set) var isRunning = false
    private(set) var isPaused = false
    private(set) var hashrate: String?
    private(set) var lastErrorLine: String?

    var onChange: (() -> Void)?
    var onExit: ((_ intentional: Bool, _ status: Int32, _ errorLine: String?) -> Void)?

    private var process: Process?
    private var intentional = false
    private var launchedCPU: Int?
    private var launchedAddress: String?
    private var launchedPool: String?
    private var launchedCores: Int?
    private var stdoutBuffer = ""
    private var stderrBuffer = ""
    private var logHandle: FileHandle?
    private var stopping = false

    func matches(settings: MinerSettings, cores: Int) -> Bool {
        let settings = settings.sanitized()
        return launchedCPU == settings.cpuPercent
            && launchedAddress == settings.address
            && launchedPool == settings.pool
            && launchedCores == cores
    }

    func spawn(xmrig: URL, settings: MinerSettings, cores: Int, directory: URL) -> String? {
        let settings = settings.sanitized()
        guard let launch = makeMinerLaunch(settings: settings, cores: cores) else {
            return "The address or pool isn't usable."
        }
        let configURL = directory.appendingPathComponent("xmrig.json")
        do {
            try launch.config.write(to: configURL, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: configURL.path)
        } catch {
            return error.localizedDescription
        }

        let logURL = directory.appendingPathComponent("miner.log")
        FileManager.default.createFile(atPath: logURL.path, contents: nil)
        logHandle = try? FileHandle(forWritingTo: logURL)

        let child = Process()
        child.executableURL = xmrig
        child.arguments = ["-c", configURL.path]
        child.currentDirectoryURL = directory
        let output = Pipe()
        let errors = Pipe()
        child.standardOutput = output
        child.standardError = errors
        child.terminationHandler = { [weak self] proc in
            DispatchQueue.main.async {
                self?.handleExit(proc)
            }
        }

        do {
            try child.run()
        } catch {
            try? logHandle?.close()
            logHandle = nil
            return error.localizedDescription
        }

        process = child
        isRunning = true
        isPaused = false
        intentional = false
        hashrate = nil
        lastErrorLine = nil
        stdoutBuffer = ""
        stderrBuffer = ""
        launchedCPU = settings.cpuPercent
        launchedAddress = settings.address
        launchedPool = settings.pool
        launchedCores = cores
        observe(output.fileHandleForReading, isError: false)
        observe(errors.fileHandleForReading, isError: true)
        return nil
    }

    func pause() {
        guard !isPaused, let process, process.isRunning else { return }
        if kill(process.processIdentifier, SIGSTOP) == 0 {
            isPaused = true
            hashrate = nil
        }
    }

    func resume() {
        guard isPaused, let process, process.isRunning else { return }
        if kill(process.processIdentifier, SIGCONT) == 0 {
            isPaused = false
        }
    }

    func stop() {
        guard let process else {
            cleanup()
            return
        }
        if stopping { return }
        stopping = true
        intentional = true
        if isPaused {
            kill(process.processIdentifier, SIGCONT)
            isPaused = false
        }
        if process.isRunning {
            let pid = process.processIdentifier
            process.terminate()
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                if kill(pid, 0) == 0 {
                    kill(pid, SIGKILL)
                }
            }
        } else {
            cleanup()
        }
    }

    private func observe(_ handle: FileHandle, isError: Bool) {
        handle.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            guard let text = String(data: data, encoding: .utf8) else { return }
            DispatchQueue.main.async {
                self?.append(text, isError: isError)
            }
        }
    }

    private func append(_ chunk: String, isError: Bool) {
        if isError {
            stderrBuffer += chunk
        } else {
            stdoutBuffer += chunk
        }
        let source = isError ? stderrBuffer : stdoutBuffer
        guard source.contains("\n") else { return }
        var lines = source.components(separatedBy: "\n")
        let remainder = lines.removeLast()
        if isError {
            stderrBuffer = remainder
        } else {
            stdoutBuffer = remainder
        }
        for line in lines where !line.trimmingCharacters(in: .whitespaces).isEmpty {
            if let logHandle {
                logHandle.seekToEndOfFile()
                logHandle.write(Data((line + "\n").utf8))
            }
            if let rate = parseHashrate(from: line) {
                hashrate = formatHashrate(rate)
            } else if isError {
                lastErrorLine = clipMinerLine(line)
            }
        }
        onChange?()
    }

    private func handleExit(_ proc: Process) {
        guard proc === process else { return }
        let status = proc.terminationStatus
        let errorLine = lastErrorLine
        let wasIntentional = intentional
        cleanup()
        onExit?(wasIntentional, status, errorLine)
    }

    private func cleanup() {
        (process?.standardOutput as? Pipe)?.fileHandleForReading.readabilityHandler = nil
        (process?.standardError as? Pipe)?.fileHandleForReading.readabilityHandler = nil
        process = nil
        isRunning = false
        isPaused = false
        hashrate = nil
        intentional = false
        stopping = false
        launchedCPU = nil
        launchedAddress = nil
        launchedPool = nil
        launchedCores = nil
        try? logHandle?.close()
        logHandle = nil
    }
}
