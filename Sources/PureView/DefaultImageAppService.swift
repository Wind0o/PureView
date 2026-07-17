import AppKit
import UniformTypeIdentifiers

enum DefaultImageAppService {
    static func setCurrentBundleAsDefault(completion: @escaping (Error?) -> Void) {
        let bundleURL = Bundle.main.bundleURL
        guard bundleURL.pathExtension.lowercased() == "app" else {
            completion(NSError(
                domain: "PureView",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "请先从 PureView.app 启动，再设置默认应用。"]
            ))
            return
        }
        guard let bundleIdentifier = Bundle.main.bundleIdentifier else {
            completion(NSError(
                domain: "PureView",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: "无法读取 PureView 的 Bundle Identifier。"]
            ))
            return
        }

        let types = ImageCatalog.defaultHandlerContentTypes.filter {
            defaultBundleIdentifier(for: $0) != bundleIdentifier
        }
        guard !types.isEmpty else {
            completion(nil)
            return
        }
        var pending = Set(types.map(\.identifier))

        func finalize() {
            let unresolved = types.filter {
                defaultBundleIdentifier(for: $0) != bundleIdentifier
            }.map(\.identifier)
            if unresolved.isEmpty {
                completion(nil)
            } else {
                completion(NSError(
                    domain: "PureView",
                    code: 3,
                    userInfo: [
                        NSLocalizedDescriptionKey: "这些格式未能设置：\(unresolved.joined(separator: ", "))"
                    ]
                ))
            }
        }

        for type in types {
            NSWorkspace.shared.setDefaultApplication(
                at: bundleURL,
                toOpen: type,
                completion: { _ in
                    DispatchQueue.main.async {
                        pending.remove(type.identifier)
                        if pending.isEmpty {
                            finalize()
                        }
                    }
                }
            )
        }
    }

    private static func defaultBundleIdentifier(for type: UTType) -> String? {
        guard let appURL = NSWorkspace.shared.urlForApplication(toOpen: type) else { return nil }
        return Bundle(url: appURL)?.bundleIdentifier
    }
}
