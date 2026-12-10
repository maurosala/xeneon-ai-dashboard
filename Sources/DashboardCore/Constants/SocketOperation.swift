/// Names of the POSIX calls a `RequestTextSocketError.system` reports.
enum SocketOperation {
    static let socket = "socket"
    static let bind = "bind"
    static let chmod = "chmod"
    static let listen = "listen"
    static let connect = "connect"
    static let lstat = "lstat"
    static let stat = "stat"
    static let mkdir = "mkdir"
    static let unlink = "unlink"
}
