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
    static let open = "open"
    static let fstat = "fstat"
    static let fchmod = "fchmod"
    /// Not a call: the directory belongs to another user.
    static let owner = "owner"
    static let unlink = "unlink"
}
