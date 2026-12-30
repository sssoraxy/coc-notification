// Only regenerating this catalog needs cwebp. iOS decodes the images natively.
import Foundation
import ImageIO

guard (2...3).contains(CommandLine.arguments.count) else {
    fatalError("Usage: swift make_upgrade_icons.swift /path/to/ClashKingAssets/assets [/path/to/cwebp]")
}
let cwebp = CommandLine.arguments.dropFirst(2).first ?? "cwebp"
// Reuse the same NSData object so the binary plist stores identical levels once.
var encodedImages: [Data: NSData] = [:]

func losslessWebP(_ png: Data) throws -> NSData {
    if let existing = encodedImages[png] { return existing }
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    process.arguments = [cwebp, "-quiet", "-z", "9", "-exact", "-o", "-", "--", "-"]
    let input = Pipe()
    let output = Pipe()
    process.standardInput = input
    process.standardOutput = output
    try process.run()
    try input.fileHandleForWriting.write(contentsOf: png)
    try input.fileHandleForWriting.close()
    let image = output.fileHandleForReading.readDataToEndOfFile() as NSData
    process.waitUntilExit()
    guard process.terminationStatus == 0, image.length > 0 else { throw CocoaError(.fileWriteUnknown) }
    encodedImages[png] = image
    return image
}

func thumbnail(_ url: URL) throws -> NSData {
    let options: [CFString: Any] = [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceThumbnailMaxPixelSize: 40
    ]
    let data = NSMutableData()
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
          let destination = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil) else {
        throw CocoaError(.fileReadCorruptFile, userInfo: [NSFilePathErrorKey: url.path])
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    return try losslessWebP(data as Data)
}

let assets = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let manifest = try Data(contentsOf: assets.appendingPathComponent("static_data.json"))
guard let sections = try JSONSerialization.jsonObject(with: manifest) as? [String: Any] else {
    throw CocoaError(.fileReadCorruptFile)
}
var icons: [String: NSData] = [:]
for section in ["buildings", "traps", "troops", "spells", "heroes", "pets", "guardians"] {
    guard let items = sections[section] as? [[String: Any]] else { throw CocoaError(.fileReadCorruptFile) }
    let folder = assets.appendingPathComponent(section)
    for item in items {
        guard let id = item["_id"] as? Int, let name = item["name"] as? String else { throw CocoaError(.fileReadCorruptFile) }
        let slug = name.lowercased().replacingOccurrences(of: " ", with: "_").filter { !".?’".contains($0) }
        if section == "buildings" || section == "traps" {
            let village = item["village"] as? String == "builderBase" ? "builder-base" : "home-village"
            let path = folder.appendingPathComponent(village).appendingPathComponent(slug)
            for url in try FileManager.default.contentsOfDirectory(at: path, includingPropertiesForKeys: nil) where url.pathExtension == "webp" {
                let stem = url.deletingPathExtension().lastPathComponent
                guard stem.hasPrefix("level_"), let level = Int(stem.dropFirst("level_".count)) else { continue }
                icons["\(id)_\(level)"] = try thumbnail(url)
            }
        } else {
            let path = section == "spells" ? "\(slug).webp" : "\(slug)/icon.webp"
            icons[String(id)] = try thumbnail(folder.appendingPathComponent(path))
        }
    }
}
let output = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("Core/UpgradeIcons.plist")
let data = try PropertyListSerialization.data(fromPropertyList: icons, format: .binary, options: 0)
try data.write(to: output, options: .atomic)
print("Wrote \(icons.count) entries sharing \(encodedImages.count) thumbnails to \(output.lastPathComponent)")
