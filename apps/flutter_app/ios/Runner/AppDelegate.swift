import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var fileBridge: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard
      let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "MobileFileBridge")
    else { return }

    let channel = FlutterMethodChannel(
      name: "com.musictagstudio.mobile_file_bridge",
      binaryMessenger: registrar.messenger()
    )
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
    fileBridge = channel
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard let arguments = call.arguments as? [String: Any] else {
      result(FlutterError(code: "bad_args", message: "arguments are required", details: nil))
      return
    }

    switch call.method {
    case "copyToManagedStorage":
      guard
        let rawUris = arguments["uris"] as? [String],
        let targetDir = arguments["targetDir"] as? String
      else {
        result(FlutterError(code: "bad_args", message: "uris and targetDir are required", details: nil))
        return
      }
      runCopy(result: result) {
        try Self.copyFiles(rawUris: rawUris, targetDir: targetDir)
      }

    case "copyDirectoryToManagedStorage":
      guard
        let rawUri = arguments["uri"] as? String,
        let targetDir = arguments["targetDir"] as? String
      else {
        result(FlutterError(code: "bad_args", message: "uri and targetDir are required", details: nil))
        return
      }
      runCopy(result: result) {
        try Self.copyDirectory(rawUri: rawUri, targetDir: targetDir)
      }

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func runCopy(
    result: @escaping FlutterResult,
    block: @escaping () throws -> [String]
  ) {
    DispatchQueue.global(qos: .userInitiated).async {
      do {
        let paths = try block()
        DispatchQueue.main.async { result(paths) }
      } catch {
        DispatchQueue.main.async {
          result(
            FlutterError(
              code: "copy_failed",
              message: error.localizedDescription,
              details: nil
            )
          )
        }
      }
    }
  }

  private static let audioExtensions: Set<String> = [
    "mp3", "flac", "m4a", "ogg", "opus", "wav", "ape", "aac",
  ]

  private static let reservedNames: Set<String> = [
    "CON", "PRN", "AUX", "NUL",
    "COM1", "COM2", "COM3", "COM4", "COM5", "COM6", "COM7", "COM8", "COM9",
    "LPT1", "LPT2", "LPT3", "LPT4", "LPT5", "LPT6", "LPT7", "LPT8", "LPT9",
  ]

  private static func copyFiles(rawUris: [String], targetDir: String) throws -> [String] {
    let manager = FileManager.default
    try manager.createDirectory(atPath: targetDir, withIntermediateDirectories: true)
    let directory = URL(fileURLWithPath: targetDir, isDirectory: true)
    var paths: [String] = []

    for raw in rawUris {
      guard let url = URL(string: raw) else {
        throw copyError("invalid file URL: \(raw)")
      }
      let scoped = url.startAccessingSecurityScopedResource()
      defer {
        if scoped { url.stopAccessingSecurityScopedResource() }
      }
      let name = url.lastPathComponent.isEmpty ? "audio" : url.lastPathComponent
      let destination = uniqueFile(in: directory, name: sanitize(name))
      try manager.copyItem(at: url, to: destination)
      paths.append(destination.path)
    }
    return paths
  }

  private static func copyDirectory(rawUri: String, targetDir: String) throws -> [String] {
    guard let root = URL(string: rawUri) else {
      throw copyError("invalid directory URL: \(rawUri)")
    }
    let manager = FileManager.default
    let scoped = root.startAccessingSecurityScopedResource()
    defer {
      if scoped { root.stopAccessingSecurityScopedResource() }
    }
    try manager.createDirectory(atPath: targetDir, withIntermediateDirectories: true)
    let destinationRoot = URL(fileURLWithPath: targetDir, isDirectory: true)
    let sourceRootPath = root.standardizedFileURL.path

    guard
      let enumerator = manager.enumerator(
        at: root,
        includingPropertiesForKeys: [.isRegularFileKey],
        options: [.skipsHiddenFiles],
        errorHandler: nil
      )
    else {
      throw copyError("could not enumerate \(root.path)")
    }

    var paths: [String] = []
    for case let fileURL as URL in enumerator {
      let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey])
      guard values?.isRegularFile == true, isAudio(fileURL.lastPathComponent) else {
        continue
      }
      guard paths.count < 5000 else { break }

      var relative = fileURL.standardizedFileURL.path
      if relative.hasPrefix(sourceRootPath) {
        relative = String(relative.dropFirst(sourceRootPath.count))
      }
      let components = relative
        .split(separator: "/", omittingEmptySubsequences: true)
        .map { sanitize(String($0)) }
      guard !components.isEmpty else { continue }

      var destination = destinationRoot
      for component in components {
        destination.appendPathComponent(component)
      }
      try manager.createDirectory(
        at: destination.deletingLastPathComponent(),
        withIntermediateDirectories: true
      )
      try manager.copyItem(at: fileURL, to: destination)
      paths.append(destination.path)
    }
    return paths
  }

  private static func isAudio(_ name: String) -> Bool {
    audioExtensions.contains((name as NSString).pathExtension.lowercased())
  }

  private static func sanitize(_ raw: String) -> String {
    let invalid = CharacterSet(charactersIn: "<>:\"/\\|?*").union(.controlCharacters)
    var name = raw
      .components(separatedBy: invalid)
      .joined(separator: "_")
      .trimmingCharacters(in: .whitespacesAndNewlines)
      .trimmingCharacters(in: CharacterSet(charactersIn: ". "))

    if name.isEmpty { name = "audio" }
    if name.count > 120 {
      let ext = (name as NSString).pathExtension
      let stem = (name as NSString).deletingPathExtension
      let keep = max(1, 119 - ext.count)
      name = String(stem.prefix(keep)) + (ext.isEmpty ? "" : ".\(ext)")
    }
    let base = (name as NSString).deletingPathExtension.uppercased()
    if reservedNames.contains(base) { name = "_\(name)" }
    return name
  }

  private static func uniqueFile(in directory: URL, name: String) -> URL {
    var candidate = directory.appendingPathComponent(name)
    if !FileManager.default.fileExists(atPath: candidate.path) { return candidate }
    let nsName = name as NSString
    let ext = nsName.pathExtension
    let stem = nsName.deletingPathExtension
    var index = 1
    while FileManager.default.fileExists(atPath: candidate.path) {
      let suffix = ext.isEmpty ? "-\(index)" : "-\(index).\(ext)"
      candidate = directory.appendingPathComponent("\(stem)\(suffix)")
      index += 1
    }
    return candidate
  }

  private static func copyError(_ message: String) -> NSError {
    NSError(
      domain: "MobileFileBridge",
      code: 1,
      userInfo: [NSLocalizedDescriptionKey: message]
    )
  }
}
