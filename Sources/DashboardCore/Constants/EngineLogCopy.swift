/// The fixed lines the engine logs. They never carry data from the sources.
enum EngineLogCopy {
    static let activityReplayUnreadable = "activity replay: hook log unreadable"
    static let quotaSamplesReadFailed = "quota samples: store read failed"
    static let quotaSamplesWriteFailed = "quota samples: store write failed"
}
