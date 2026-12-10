/// Where the bundled fonts live: inside the app bundle, or in the repository when run from `.build`.
enum FontLocationCopy {
    /// `<app>/Contents/Resources/Fonts`, filled by `scripts/build-app.sh`.
    static let bundleDirectory = "Fonts"
    /// `<repo>/resources/fonts`, found by walking up from the executable.
    static let repositoryDirectory = "resources/fonts"
    /// How many parents of the executable are tried (`swift run` sits four levels under the repository root).
    static let maxParents = 6
    /// An executable at `<name>.app/Contents/MacOS/<exe>` runs from an installed bundle.
    static let appBundleExtension = "app"
    static let appContentsDirectory = "Contents"
    static let appExecutableDirectory = "MacOS"
}
