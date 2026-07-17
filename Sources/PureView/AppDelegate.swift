import AppKit
import UniformTypeIdentifiers

final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let projectURL = URL(string: "https://github.com/Wind0o/PureView")!
    private static let releasesURL = URL(string: "https://github.com/Wind0o/PureView/releases")!

    private let viewer = ViewerWindowController()
    private var receivedOpenRequest = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMainMenu()
        NSApp.activate(ignoringOtherApps: true)

        if let argument = CommandLine.arguments.dropFirst().first {
            let url = URL(fileURLWithPath: argument)
            if FileManager.default.fileExists(atPath: url.path) {
                receivedOpenRequest = true
                viewer.open(url)
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self, !self.receivedOpenRequest, self.viewer.window?.isVisible != true else { return }
            self.openDocument(nil)
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let first = urls.first else { return }
        receivedOpenRequest = true
        viewer.open(first)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    @objc private func openDocument(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.title = "打开图片"
        panel.prompt = "打开"
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.image]
        if panel.runModal() == .OK, let url = panel.url {
            receivedOpenRequest = true
            viewer.open(url)
        } else if viewer.window?.isVisible != true {
            NSApp.terminate(nil)
        }
    }

    @objc private func previousImage(_ sender: Any?) { viewer.navigate(by: -1) }
    @objc private func nextImage(_ sender: Any?) { viewer.navigate(by: 1) }
    @objc private func fitImage(_ sender: Any?) { viewer.resetZoom() }
    @objc private func revealInFinder(_ sender: Any?) { viewer.revealCurrentImage() }
    @objc private func toggleFullscreen(_ sender: Any?) { viewer.toggleFullscreen() }

    @objc private func showInteractionGuide(_ sender: Any?) {
        let alert = NSAlert()
        alert.messageText = "PureView 操作"
        alert.informativeText = """
        滚轮：切换上一张 / 下一张
        Control + 滚轮：以指针位置缩放
        方向键或空格：切换图片
        + / -：放大或缩小
        双击：沉浸全屏；放大后双击恢复
        Esc 或 ⌘0：恢复适应窗口
        放大后拖动：平移图片
        """
        alert.addButton(withTitle: "知道了")
        alert.runModal()
    }

    @objc private func openProjectWebsite(_ sender: Any?) {
        NSWorkspace.shared.open(Self.projectURL)
    }

    @objc private func openReleasesWebsite(_ sender: Any?) {
        NSWorkspace.shared.open(Self.releasesURL)
    }

    @objc private func setAsDefaultImageViewer(_ sender: Any?) {
        let alert = NSAlert()
        alert.messageText = "将 PureView 设为常用图片的默认查看器？"
        alert.informativeText = """
        JPEG、PNG、GIF、WebP、HEIC、AVIF、TIFF、BMP、SVG、PSD 和 RAW 等常见图片会默认用 PureView 打开。

        macOS 可能逐项请求同意；已经设置成功的格式不会重复询问。
        """
        alert.addButton(withTitle: "设为默认")
        alert.addButton(withTitle: "取消")
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        DefaultImageAppService.setCurrentBundleAsDefault { error in
            DispatchQueue.main.async {
                let result = NSAlert()
                if let error {
                    result.alertStyle = .warning
                    result.messageText = "未能设置默认应用"
                    result.informativeText = error.localizedDescription
                } else {
                    result.messageText = "PureView 已设为默认图片查看器"
                    result.informativeText = "以后双击常见图片会直接用 PureView 打开。"
                }
                result.runModal()
            }
        }
    }

    private func buildMainMenu() {
        let mainMenu = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "关于 PureView", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(
            withTitle: "设为常用图片默认应用…",
            action: #selector(setAsDefaultImageViewer(_:)),
            keyEquivalent: ""
        ).target = self
        appMenu.addItem(.separator())
        let servicesItem = NSMenuItem(title: "服务", action: nil, keyEquivalent: "")
        let servicesMenu = NSMenu(title: "服务")
        servicesItem.submenu = servicesMenu
        appMenu.addItem(servicesItem)
        NSApp.servicesMenu = servicesMenu
        appMenu.addItem(.separator())
        appMenu.addItem(
            withTitle: "隐藏 PureView",
            action: #selector(NSApplication.hide(_:)),
            keyEquivalent: "h"
        )
        let hideOthers = appMenu.addItem(
            withTitle: "隐藏其他",
            action: #selector(NSApplication.hideOtherApplications(_:)),
            keyEquivalent: "h"
        )
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(
            withTitle: "全部显示",
            action: #selector(NSApplication.unhideAllApplications(_:)),
            keyEquivalent: ""
        )
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "退出 PureView", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)

        let fileItem = NSMenuItem()
        let fileMenu = NSMenu(title: "文件")
        fileMenu.addItem(
            withTitle: "打开图片…",
            action: #selector(openDocument(_:)),
            keyEquivalent: "o"
        ).target = self
        let revealItem = fileMenu.addItem(
            withTitle: "在访达中显示",
            action: #selector(revealInFinder(_:)),
            keyEquivalent: "r"
        )
        revealItem.target = self
        revealItem.keyEquivalentModifierMask = [.command, .shift]
        fileMenu.addItem(.separator())
        fileMenu.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        fileItem.submenu = fileMenu
        mainMenu.addItem(fileItem)

        let viewItem = NSMenuItem()
        let viewMenu = NSMenu(title: "显示")
        viewMenu.addItem(
            withTitle: "上一张",
            action: #selector(previousImage(_:)),
            keyEquivalent: "["
        ).target = self
        viewMenu.addItem(
            withTitle: "下一张",
            action: #selector(nextImage(_:)),
            keyEquivalent: "]"
        ).target = self
        viewMenu.addItem(
            withTitle: "适应窗口",
            action: #selector(fitImage(_:)),
            keyEquivalent: "0"
        ).target = self
        viewMenu.addItem(.separator())
        let fullscreenItem = viewMenu.addItem(
            withTitle: "进入全屏",
            action: #selector(toggleFullscreen(_:)),
            keyEquivalent: "f"
        )
        fullscreenItem.target = self
        fullscreenItem.keyEquivalentModifierMask = [.command, .control]
        viewItem.submenu = viewMenu
        mainMenu.addItem(viewItem)

        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: "窗口")
        windowMenu.addItem(withTitle: "最小化", action: #selector(NSWindow.miniaturize(_:)), keyEquivalent: "m")
        windowItem.submenu = windowMenu
        mainMenu.addItem(windowItem)

        let helpItem = NSMenuItem()
        let helpMenu = NSMenu(title: "帮助")
        helpMenu.addItem(
            withTitle: "PureView 操作帮助",
            action: #selector(showInteractionGuide(_:)),
            keyEquivalent: "?"
        ).target = self
        helpMenu.addItem(.separator())
        helpMenu.addItem(
            withTitle: "PureView GitHub",
            action: #selector(openProjectWebsite(_:)),
            keyEquivalent: ""
        ).target = self
        helpMenu.addItem(
            withTitle: "查看最新版本",
            action: #selector(openReleasesWebsite(_:)),
            keyEquivalent: ""
        ).target = self
        helpItem.submenu = helpMenu
        mainMenu.addItem(helpItem)
        NSApp.helpMenu = helpMenu

        NSApp.mainMenu = mainMenu
    }
}
