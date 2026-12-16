import Foundation
import AppKit

let fm = FileManager.default
let target = URL(fileURLWithPath: CommandLine.arguments[1]).standardizedFileURL
let desktop = try fm.url(for: .desktopDirectory, in: .userDomainMask, appropriateFor: nil, create: false)
let name = target.deletingPathExtension().lastPathComponent
let shortcut = desktop.appendingPathComponent(name)
guard !fm.fileExists(atPath: shortcut.path) else {
    let old = try URL(resolvingAliasFileAt: shortcut, options: [.withoutUI, .withoutMounting]).standardizedFileURL
    guard old.path == target.path else { throw CocoaError(.fileWriteFileExists) }
    print(shortcut.path); exit(0)
}
let bookmark = try target.bookmarkData(options: [.suitableForBookmarkFile])
try URL.writeBookmarkData(bookmark, to: shortcut)
let resolved = try URL(resolvingAliasFileAt: shortcut, options: [.withoutUI, .withoutMounting]).standardizedFileURL
guard resolved.path == target.path else { throw CocoaError(.fileReadCorruptFile) }
print(shortcut.path)
