import AppKit
import Darwin

struct Layout: Decodable {
  let title: String
  let background: Background
  let iconSize: Double
  let format: String
  let window: Window
  let contents: [Item]

  enum CodingKeys: String, CodingKey {
    case title, background, format, window, contents
    case iconSize = "icon-size"
  }

  struct Background: Decodable {
    let symbol: String
    let pointSize: CGFloat
    let x: CGFloat
    let y: CGFloat
    let label: Label?

    struct Label: Decodable {
      let text: String
      let pointSize: CGFloat
      let offsetY: CGFloat
    }
  }

  struct Window: Decodable {
    let size: Size
    let position: Position

    struct Size: Decodable {
      let width: Int
      let height: Int
    }

    struct Position: Decodable {
      let x: Int
      let y: Int
    }
  }

  struct Item: Decodable {
    let x: UInt32
    let y: UInt32
    let type: Kind
    let path: String
    let name: String?

    enum Kind: String, Decodable {
      case position, link, file
    }

    var filename: String {
      name ?? (path as NSString).lastPathComponent
    }
  }
}

struct TemplateError: LocalizedError {
  let message: String

  init(_ message: String) {
    self.message = message
  }

  var errorDescription: String? { message }
}

func run(_ executable: String, _ arguments: String...) throws {
  let process = Process()
  process.executableURL = URL(fileURLWithPath: executable)
  process.arguments = arguments
  try process.run()
  process.waitUntilExit()
  guard process.terminationStatus == 0 else {
    throw TemplateError(
      "\(executable) \(arguments.joined(separator: " ")) failed (status \(process.terminationStatus))."
    )
  }
}

func renderBackground(_ layout: Layout, work: URL, destination: URL) throws {
  let artwork = layout.background
  let size = layout.window.size
  let configuration = NSImage.SymbolConfiguration(pointSize: artwork.pointSize, weight: .semibold)
    .applying(
      NSImage.SymbolConfiguration(paletteColors: [
        NSColor(srgbRed: 0.16, green: 0.16, blue: 0.16, alpha: 1)
      ]))
  guard
    let symbol = NSImage(systemSymbolName: artwork.symbol, accessibilityDescription: nil)?
      .withSymbolConfiguration(configuration)
  else {
    throw TemplateError("SF Symbol '\(artwork.symbol)' is unavailable.")
  }

  let label = artwork.label.map {
    NSAttributedString(
      string: $0.text,
      attributes: [
        .font: NSFont.systemFont(ofSize: $0.pointSize, weight: .medium),
        .foregroundColor: NSColor(srgbRed: 0.30, green: 0.30, blue: 0.30, alpha: 1),
      ])
  }
  let normal = work.appendingPathComponent("background.png")
  let retina = work.appendingPathComponent("background@2x.png")
  for (scale, output) in [(1, normal), (2, retina)] {
    guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
      let canvas = CGContext(
        data: nil, width: size.width * scale, height: size.height * scale,
        bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
      )
    else {
      throw TemplateError("Could not create a background bitmap at \(scale)×.")
    }
    canvas.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
    canvas.setFillColor(CGColor(srgbRed: 0.94, green: 0.94, blue: 0.955, alpha: 1))
    canvas.fill(CGRect(x: 0, y: 0, width: size.width, height: size.height))

    let centerY = CGFloat(size.height) - artwork.y
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: canvas, flipped: false)
    symbol.draw(
      in: CGRect(
        x: artwork.x - symbol.size.width / 2,
        y: centerY - symbol.size.height / 2,
        width: symbol.size.width, height: symbol.size.height
      ))
    if let label, let labelLayout = artwork.label {
      let labelSize = label.size()
      label.draw(
        at: CGPoint(
          x: artwork.x - labelSize.width / 2,
          y: centerY - labelLayout.offsetY - labelSize.height / 2
        ))
    }
    NSGraphicsContext.restoreGraphicsState()

    guard let image = canvas.makeImage(),
      let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    else {
      throw TemplateError("Could not encode the background PNG at \(scale)×.")
    }
    try data.write(to: output)
  }
  try run("/usr/bin/tiffutil", "-cathidpicheck", normal.path, retina.path, "-out", destination.path)
}

func finderAlias(for url: URL) throws -> Data {
  // Resolve the legacy Alias Manager entry points here because the Swift SDK
  // does not import them. Finder's background setting expects an Alias record.
  let framework = "/System/Library/Frameworks/CoreServices.framework/CoreServices"
  guard let library = dlopen(framework, RTLD_LAZY | RTLD_LOCAL) else {
    throw TemplateError("Could not load CoreServices.")
  }
  defer { dlclose(library) }

  typealias Handle = UnsafeMutablePointer<UnsafeMutableRawPointer?>
  typealias PathMakeRef =
    @convention(c) (
      UnsafePointer<CChar>, UnsafeMutableRawPointer, UnsafeMutablePointer<UInt8>?
    ) -> Int32
  typealias NewAlias =
    @convention(c) (
      UnsafeRawPointer?, UnsafeRawPointer, UnsafeMutablePointer<Handle?>
    ) -> Int16
  typealias GetSize = @convention(c) (Handle) -> Int
  typealias Dispose = @convention(c) (Handle) -> Void

  guard let pathMakeRef = dlsym(library, "FSPathMakeRef"),
    let newAlias = dlsym(library, "FSNewAlias"),
    let getSize = dlsym(library, "GetHandleSize"),
    let dispose = dlsym(library, "DisposeHandle")
  else {
    throw TemplateError("CoreServices Alias Manager is unavailable.")
  }

  // FSRef is an opaque 80-byte structure.
  let ref = UnsafeMutableRawPointer.allocate(byteCount: 80, alignment: 8)
  defer { ref.deallocate() }
  let makeRef = unsafeBitCast(pathMakeRef, to: PathMakeRef.self)
  let refStatus = url.path.withCString { makeRef($0, ref, nil) }
  guard refStatus == 0 else {
    throw TemplateError("FSPathMakeRef failed for \(url.path) (status \(refStatus)).")
  }

  var handle: Handle?
  let aliasStatus = unsafeBitCast(newAlias, to: NewAlias.self)(nil, ref, &handle)
  guard aliasStatus == 0, let handle else {
    throw TemplateError("FSNewAlias failed for \(url.path) (status \(aliasStatus)).")
  }
  defer { unsafeBitCast(dispose, to: Dispose.self)(handle) }
  let size = unsafeBitCast(getSize, to: GetSize.self)(handle)
  guard let bytes = handle.pointee, size > 0 else {
    throw TemplateError("FSNewAlias returned an empty alias for \(url.path).")
  }
  return Data(bytes: bytes, count: size)
}

extension Data {
  mutating func appendWords(_ words: UInt32...) {
    for word in words {
      var encoded = word.bigEndian
      Swift.withUnsafeBytes(of: &encoded) { append(contentsOf: $0) }
    }
  }

  mutating func appendASCII(_ string: String) {
    append(contentsOf: string.utf8)
  }
}

struct FinderRecord {
  let name: String
  let code: String
  let kind: String
  let value: Data
}

func writeDSStore(_ url: URL, records: [FinderRecord]) throws {
  // Finder stores a B-tree inside a buddy allocator. This layout uses a
  // single leaf, a DSDB superblock and an allocator block.
  // https://metacpan.org/dist/Mac-Finder-DSStore/view/DSStoreFormat.pod
  let sorted = records.sorted {
    let comparison = $0.name.caseInsensitiveCompare($1.name)
    return comparison == .orderedSame ? $0.code < $1.code : comparison == .orderedAscending
  }
  var page = Data()
  page.appendWords(0, UInt32(sorted.count))
  for record in sorted {
    let name = record.name.utf16.map(\.bigEndian)
    page.appendWords(UInt32(name.count))
    name.withUnsafeBytes { page.append(contentsOf: $0) }
    page.appendASCII(record.code)
    page.appendASCII(record.kind)
    if record.kind == "blob" {
      page.appendWords(UInt32(record.value.count))
    }
    page.append(record.value)
  }

  let pageSize = 4096
  let allocatorOffset = 8192
  let allocatorSize = 2048
  let headerSize = 4  // Buddy offsets start after the file version.
  guard page.count <= pageSize else {
    throw TemplateError("Finder layout exceeds one .DS_Store page.")
  }

  var header = Data()
  header.appendWords(1)
  header.appendASCII("Bud1")
  header.appendWords(
    UInt32(allocatorOffset), UInt32(allocatorSize), UInt32(allocatorOffset), 0x100C)
  var superblock = Data()
  superblock.appendWords(2, 0, UInt32(records.count), 1, UInt32(pageSize))

  // Low five bits of each block address contain log2(block size).
  var allocator = Data()
  allocator.appendWords(3, 0, UInt32(allocatorOffset) | 11, 64 | 5, UInt32(pageSize) | 12)
  allocator.append(Data(count: 253 * 4))  // The table is padded to 256 addresses.
  allocator.appendWords(1)
  allocator.append(4)
  allocator.appendASCII("DSDB")
  allocator.appendWords(1)

  // Unallocated buddy blocks, grouped by log2(block size).
  var freeBlocks: [Int: [UInt32]] = [
    5: [32, 96], 7: [128], 8: [256], 9: [512], 10: [1024],
    11: [2048, 10240], 12: [12288],
  ]
  for order in 14..<31 {
    freeBlocks[order] = [1 << order]
  }
  for order in 0..<32 {
    let offsets = freeBlocks[order] ?? []
    allocator.appendWords(UInt32(offsets.count))
    for offset in offsets {
      allocator.appendWords(offset)
    }
  }

  var store = Data(count: headerSize + allocatorOffset + allocatorSize)
  store.replaceSubrange(0..<header.count, with: header)
  let superblockStart = headerSize + 64
  store.replaceSubrange(superblockStart..<(superblockStart + superblock.count), with: superblock)
  let leafStart = headerSize + pageSize
  store.replaceSubrange(leafStart..<(leafStart + page.count), with: page)
  let allocatorStart = headerSize + allocatorOffset
  store.replaceSubrange(allocatorStart..<(allocatorStart + allocator.count), with: allocator)
  try store.write(to: url)
}

func writeLayout(_ layout: Layout, to volume: URL, background: String) throws {
  let size = layout.window.size
  let position = layout.window.position
  // Finder stores the full window frame, including the title bar.
  let bounds = "{{\(position.x), \(position.y)}, {\(size.width), \(size.height + 22)}}"
  let windowSettings: [String: Any] = [
    "ContainerShowSidebar": true,
    "ShowPathbar": false,
    "ShowSidebar": true,
    "ShowStatusBar": false,
    "ShowTabView": false,
    "ShowToolbar": false,
    "SidebarWidth": 0,
    "WindowBounds": bounds,
  ]
  let iconSettings: [String: Any] = [
    "backgroundType": 2,
    "backgroundImageAlias": try finderAlias(for: volume.appendingPathComponent(background)),
    "backgroundColorRed": 1.0,
    "backgroundColorGreen": 1.0,
    "backgroundColorBlue": 1.0,
    "showIconPreview": true,
    "showItemInfo": false,
    "textSize": 12.0,
    "iconSize": layout.iconSize,
    "viewOptionsVersion": 1,
    "gridSpacing": 100.0,
    "gridOffsetX": 0.0,
    "gridOffsetY": 0.0,
    "labelOnBottom": true,
    "arrangeBy": "none",
  ]
  var records = try [("bwsp", windowSettings), ("icvp", iconSettings)].map { code, settings in
    let value = try PropertyListSerialization.data(
      fromPropertyList: settings, format: .binary, options: 0)
    return FinderRecord(name: ".", code: code, kind: "blob", value: value)
  }
  var version = Data()
  version.appendWords(1)
  records.append(FinderRecord(name: ".", code: "vSrn", kind: "long", value: version))
  for item in layout.contents {
    var location = Data()
    location.appendWords(item.x, item.y, 0xFFFF_FF00, 0)
    records.append(FinderRecord(name: item.filename, code: "Iloc", kind: "blob", value: location))
  }
  try writeDSStore(volume.appendingPathComponent(".DS_Store"), records: records)
}

func buildTemplate(assets: URL, output: URL) throws {
  let layoutURL = assets.appendingPathComponent("layout.json")
  let layout = try JSONDecoder().decode(Layout.self, from: Data(contentsOf: layoutURL))
  let modern = ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27
  let files = FileManager.default
  let work = output.deletingLastPathComponent()
    .appendingPathComponent(".dmg-template.\(UUID().uuidString)", isDirectory: true)
  try files.createDirectory(
    at: work, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
  let mount = work.appendingPathComponent("mount", isDirectory: true)
  var mounted = false
  defer {
    if !mounted {
      try? files.removeItem(at: work)
    }
  }

  let staging = work.appendingPathComponent("staging", isDirectory: true)
  let background = ".background/background.tiff"
  let backgroundURL = staging.appendingPathComponent(background)
  try files.createDirectory(
    at: backgroundURL.deletingLastPathComponent(), withIntermediateDirectories: true)
  try renderBackground(layout, work: work, destination: backgroundURL)
  for item in layout.contents {
    let destination = staging.appendingPathComponent(item.filename)
    switch item.type {
    case .link:
      try files.createSymbolicLink(atPath: destination.path, withDestinationPath: item.path)
    case .file:
      try files.copyItem(at: assets.appendingPathComponent(item.path), to: destination)
    case .position:
      break
    }
  }

  let writable = work.appendingPathComponent("writable.dmg")
  let finished = work.appendingPathComponent("finished.dmg")
  try files.createDirectory(at: mount, withIntermediateDirectories: false)
  if modern {
    try run(
      "/usr/sbin/diskutil", "image", "create", "from", "--volumeName", layout.title,
      "--format", "RAW", staging.path, writable.path)
    try run(
      "/usr/sbin/diskutil", "image", "attach", "--mountPoint", mount.path, "--nobrowse",
      writable.path)
  } else {
    try run(
      "/usr/bin/hdiutil", "create", "-srcfolder", staging.path, "-volname", layout.title,
      "-fs", "APFS", "-format", "UDRW", writable.path)
    try run(
      "/usr/bin/hdiutil", "attach", "-mountpoint", mount.path, "-nobrowse", "-noautoopen",
      writable.path)
  }
  mounted = true
  let layoutResult = Result { try writeLayout(layout, to: mount, background: background) }
  if modern {
    try run("/usr/sbin/diskutil", "eject", mount.path)
  } else {
    try run("/usr/bin/hdiutil", "detach", mount.path)
  }
  mounted = false
  try layoutResult.get()

  if modern {
    try run(
      "/usr/sbin/diskutil", "image", "create", "from", "--format", layout.format,
      writable.path, finished.path)
  } else {
    try run(
      "/usr/bin/hdiutil", "convert", writable.path, "-format", layout.format, "-o", finished.path)
  }
  // The temporary directory is beside the output, so this replaces it atomically.
  guard rename(finished.path, output.path) == 0 else {
    throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
  }
}

let args = CommandLine.arguments.dropFirst()
let usage = "Usage: xcrun swift scripts/build-dmg-template.swift [output.udif]"
if args.count == 1, let option = args.first, ["--help", "-h"].contains(option) {
  print(usage)
  exit(EXIT_SUCCESS)
}
guard args.count <= 1 else {
  FileHandle.standardError.write(Data("\(usage)\n".utf8))
  exit(EXIT_FAILURE)
}
let assets = URL(fileURLWithPath: #filePath).resolvingSymlinksInPath()
  .deletingLastPathComponent().deletingLastPathComponent()
  .appendingPathComponent("files/dmg", isDirectory: true)
let output =
  args.first.map { URL(fileURLWithPath: $0) }
  ?? assets.appendingPathComponent("layout-template.udif")
do {
  try buildTemplate(assets: assets, output: output)
} catch {
  FileHandle.standardError.write(Data("\(error.localizedDescription)\n".utf8))
  exit(EXIT_FAILURE)
}
