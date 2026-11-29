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
    private var generation = 0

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
        generation += 1
        let spawnedGeneration = generation
        child.terminationHandler = { [weak self] proc in
            DispatchQueue.main.async {
                self?.handleExit(proc, generation: spawnedGeneration)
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
        stopping = false
        hashrate = nil
        lastErrorLine = nil
        stdoutBuffer = ""
        stderrBuffer = ""
        launchedCPU = settings.cpuPercent
        launchedAddress = settings.address
        launchedPool = settings.pool
        launchedCores = cores
        observe(output.fileHandleForReading, isError: false, generation: spawnedGeneration, child: child)
        observe(errors.fileHandleForReading, isError: true, generation: spawnedGeneration, child: child)
        return nil
    }

    func pause() {
        guard !stopping, !isPaused, let process, process.isRunning else { return }
        if kill(process.processIdentifier, SIGSTOP) == 0 {
            isPaused = true
            hashrate = nil
        }
    }

    func resume() {
        guard !stopping, isPaused, let process, process.isRunning else { return }
        if kill(process.processIdentifier, SIGCONT) == 0 {
            isPaused = false
        }
    }

    func stop() {
        guard let child = process else {
            cleanup()
            return
        }
        beginStop(child)
    }

    /// SIGTERM, then SIGKILL if needed, without returning until the child is gone.
    /// Quit calls this on the main thread, so it uses waitpid instead of the run loop.
    func stopAndWait() {
        guard let child = process else {
            cleanup()
            return
        }
        let pid = child.processIdentifier
        beginStop(child)
        let deadline = Date().addingTimeInterval(2)
        while Date() < deadline, !hasExited(pid) {
            Thread.sleep(forTimeInterval: 0.05)
        }
        if !hasExited(pid) {
            kill(pid, SIGKILL)
            let killDeadline = Date().addingTimeInterval(0.5)
            while Date() < killDeadline, !hasExited(pid) {
                Thread.sleep(forTimeInterval: 0.02)
            }
        }
        if process === child {
            cleanup()
        }
    }

    private func beginStop(_ child: Process) {
        if stopping { return }
        stopping = true
        intentional = true
        let pid = child.processIdentifier
        if isPaused {
            kill(pid, SIGCONT)
            isPaused = false
        }
        guard child.isRunning else {
            cleanup()
            return
        }
        child.terminate()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self, self.process === child, child.isRunning else { return }
            kill(pid, SIGKILL)
        }
    }

    private func hasExited(_ pid: pid_t) -> Bool {
        var status: Int32 = 0
        let result = waitpid(pid, &status, WNOHANG)
        if result == pid { return true }
        return result == -1 && errno == ECHILD
    }

    private func observe(_ handle: FileHandle, isError: Bool, generation: Int, child: Process) {
        handle.readabilityHandler = { [weak self, weak child] handle in
            let data = handle.availableData
            if data.isEmpty {
                if child?.isRunning == true { return }
                handle.readabilityHandler = nil
                return
            }
            guard let text = String(data: data, encoding: .utf8) else { return }
            DispatchQueue.main.async {
                self?.append(text, isError: isError, generation: generation)
            }
        }
    }

    private func append(_ chunk: String, isError: Bool, generation: Int) {
        guard generation == self.generation, process != nil else { return }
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
            if let sample = parseSpeed(from: line) {
                switch sample {
                case .rate(let hashes):
                    hashrate = formatHashrate(hashes)
                case .unavailable:
                    hashrate = nil
                }
            } else if isError || looksLikeMinerError(line) {
                lastErrorLine = clipMinerLine(line)
            }
        }
        onChange?()
    }

    private func looksLikeMinerError(_ line: String) -> Bool {
        let lower = line.lowercased()
        return lower.contains("error") || lower.contains("failed")
    }

    private func handleExit(_ proc: Process, generation: Int) {
        guard generation == self.generation, proc === process else { return }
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
