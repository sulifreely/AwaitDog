import Foundation
import AwaitDogCore

/// Unix Domain Socket 服务端：接收一行 JSON 指令，回复一行 JSON 状态。
/// 同时负责单实例检测：已有实例在监听时 start() 返回 false。
final class IPCServer {
    let path: String
    var onCommand: ((AwakeCommand) -> AwakeStatus)?

    private var listenFD: Int32 = -1
    private var source: DispatchSourceRead?
    private(set) var isRunning = false

    init(path: String = socketPath()) {
        self.path = path
    }

    @discardableResult
    func start() -> Bool {
        // 客户端提前断开时 send() 不应以 SIGPIPE 杀掉常驻进程
        signal(SIGPIPE, SIG_IGN)
        if FileManager.default.fileExists(atPath: path) {
            if Self.isConnectable(path: path) {
                return false // 已有实例
            }
            unlink(path) // 清理残留 socket 文件
        }

        listenFD = socket(AF_UNIX, SOCK_STREAM, 0)
        guard listenFD >= 0 else { return false }

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        addr.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        let sunPathCapacity = MemoryLayout.size(ofValue: addr.sun_path)
        withUnsafeMutablePointer(to: &addr.sun_path) { sunPath in
            sunPath.withMemoryRebound(to: CChar.self, capacity: sunPathCapacity) { ptr in
                _ = strlcpy(ptr, path, sunPathCapacity)
            }
        }

        let bindResult = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                bind(listenFD, sockPtr, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard bindResult == 0 else { close(listenFD); listenFD = -1; return false }

        chmod(path, 0o600)
        guard listen(listenFD, 16) == 0 else { close(listenFD); listenFD = -1; return false }

        // 非阻塞 accept，配合 DispatchSource
        let flags = fcntl(listenFD, F_GETFL, 0)
        _ = fcntl(listenFD, F_SETFL, flags | O_NONBLOCK)

        let src = DispatchSource.makeReadSource(fileDescriptor: listenFD, queue: DispatchQueue.global(qos: .userInitiated))
        src.setEventHandler { [weak self] in self?.acceptAll() }
        src.setCancelHandler { [weak self] in
            guard let self, self.listenFD >= 0 else { return }
            close(self.listenFD)
            self.listenFD = -1
        }
        source = src
        src.resume()
        isRunning = true
        return true
    }

    func stop() {
        guard isRunning else { return }
        source?.cancel()
        source = nil
        isRunning = false
        unlink(path)
    }

    deinit { stop() }

    // MARK: - Private

    private static func isConnectable(path: String) -> Bool {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { close(fd) }

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        addr.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        let sunPathCapacity = MemoryLayout.size(ofValue: addr.sun_path)
        withUnsafeMutablePointer(to: &addr.sun_path) { sunPath in
            sunPath.withMemoryRebound(to: CChar.self, capacity: sunPathCapacity) { ptr in
                _ = strlcpy(ptr, path, sunPathCapacity)
            }
        }
        let result = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                connect(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        return result == 0
    }

    private func acceptAll() {
        while true {
            let client = accept(listenFD, nil, nil)
            if client < 0 { break } // EWOULDBLOCK 或错误
            // macOS 上 accepted fd 会继承监听 socket 的 O_NONBLOCK，
            // 必须清除，否则 recv 立刻 EAGAIN 返回、连接被误关（客户端 SIGPIPE）。
            let flags = fcntl(client, F_GETFL, 0)
            _ = fcntl(client, F_SETFL, flags & ~O_NONBLOCK)
            handle(clientFD: client)
        }
    }

    private func handle(clientFD: Int32) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { close(clientFD); return }
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while data.count < 65_536 {
                let n = recv(clientFD, &buffer, buffer.count, 0)
                if n <= 0 { break }
                data.append(buffer, count: n)
                if buffer[..<n].contains(10) { break } // \n
            }

            let response: AwakeStatus
            if let line = String(data: data, encoding: .utf8)?.split(separator: "\n").first,
               let cmd = try? JSONDecoder().decode(AwakeCommand.self, from: Data(String(line).utf8)) {
                // 状态变更必须在主线程做（AppKit / Timer）
                var status: AwakeStatus?
                DispatchQueue.main.sync { status = self.onCommand?(cmd) }
                response = status ?? AwakeStatus(
                    ok: false, active: false, mode: .both,
                    remainingSeconds: nil, cpuPercent: 0, message: "Internal error"
                )
            } else {
                response = AwakeStatus(
                    ok: false, active: false, mode: .both,
                    remainingSeconds: nil, cpuPercent: 0, message: "Invalid command"
                )
            }

            if let out = try? JSONEncoder().encode(response) {
                var payload = out
                payload.append(10) // \n
                payload.withUnsafeBytes { raw in
                    guard let ptr = raw.baseAddress?.assumingMemoryBound(to: CChar.self) else { return }
                    _ = send(clientFD, ptr, payload.count, 0)
                }
            }
            close(clientFD)
        }
    }
}
