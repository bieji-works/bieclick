import AppKit
import SwiftUI
import Carbon

final class Panel:NSPanel {
    override var canBecomeKey:Bool {true}
    override var canBecomeMain:Bool {true}
    override func cancelOperation(_ sender: Any?) {orderOut(nil)}
}
@MainActor final class App: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let m = Model()
    var panel: Panel!
    var mini: NSPanel!
    var status: NSStatusItem!
    var hotKey:EventHotKeyRef?
    var monitor: Any?, dismiss:Any?
    var pending:DispatchWorkItem?
    var picked = ""
    let resultWidth: CGFloat = 392
    var measuredLookupID: UUID?
    var measuredHeight: CGFloat = 0
    var lastLayout = 0
    var placedAbove = false
    func applicationDidFinishLaunching(_ notification:Notification) {
        NSApp.setActivationPolicy(.accessory)
        let menu = NSMenu()
        let app = NSMenuItem();menu.addItem(app);app.submenu = NSMenu()
        app.submenu?.addItem(withTitle:"退出 bieclick",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        let edit = NSMenuItem();menu.addItem(edit);edit.submenu = NSMenu(title:"编辑")
        for (title,name,key) in [("撤销","undo:","z"),("重做","redo:","Z"),("剪切","cut:","x"),("复制","copy:","c"),("粘贴","paste:","v"),("全选","selectAll:","a")] {
            edit.submenu?.addItem(withTitle:title,action:NSSelectorFromString(name),keyEquivalent:key)
        }
        let win = NSMenuItem();menu.addItem(win);win.submenu = NSMenu(title:"窗口")
        win.submenu?.addItem(withTitle:"关闭",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
        NSApp.mainMenu = menu
        panel = Panel(contentRect:NSRect(x:0,y:0,width:resultWidth,height:58),styleMask:[.titled,.closable,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
        panel.title = "bieclick";panel.titleVisibility = .hidden;panel.titlebarAppearsTransparent = true
        for type in [NSWindow.ButtonType.closeButton,.miniaturizeButton,.zoomButton] {panel.standardWindowButton(type)?.isHidden = true}
        panel.isFloatingPanel = false;panel.hidesOnDeactivate = false;panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = true;panel.collectionBehavior = [.moveToActiveSpace,.fullScreenAuxiliary]
        let host = NSHostingView(rootView:Root(
            m:m,
            resizeLayout:{[weak self] value in self?.fitLayout(value)},
            resizeResult:{[weak self] h,id in self?.fitResult(h,for:id)}
        ))
        host.sizingOptions = []
        panel.contentView = host
        panel.minSize = NSSize(width:320,height:52);panel.setContentSize(NSSize(width:resultWidth,height:58));panel.center()
        panel.delegate = self
        m.resultPanel = panel
        status = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName:"cursorarrow.rays",accessibilityDescription:"bieclick")
        status.button?.toolTip = "bieclick"
        let popup = NSMenu()
        for (title,sel) in [("打开 bieclick     ⌃⌥B",#selector(openReader)),("生词本",#selector(openBook)),("设置…",#selector(openSetup)),("安装 PopClip 扩展…",#selector(addPop)),("退出 bieclick",#selector(quit))] {
            let b = popup.addItem(withTitle:title,action:sel,keyEquivalent:"");b.target = self
        }
        status.menu = popup
        NSApp.servicesProvider = self
        NSUpdateDynamicServices()
        mini = NSPanel(contentRect:NSRect(x:0,y:0,width:164,height:40),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        mini.isOpaque = false;mini.backgroundColor = .clear;mini.level = .popUpMenu
        mini.hasShadow = true;mini.hidesOnDeactivate = false;mini.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary]
        mini.contentView = NSHostingView(rootView:HStack(spacing:3){
            ForEach([Mode.explain,.translate]) {mode in
                Button{[weak self] in self?.useSelection(mode)}label:{Label(mode.rawValue,systemImage:mode.symbol)}.buttonStyle(.plain).padding(.horizontal,6)
            }
            Button{[weak self] in self?.mini.orderOut(nil)}label:{Image(systemName:"xmark").font(.caption)}.buttonStyle(.plain)
        }.padding(.horizontal,10).frame(height:38).background(.regularMaterial,in:Capsule()))
        monitor = NSEvent.addGlobalMonitorForEvents(matching:[.leftMouseUp]){[weak self] e in
            guard UserDefaults.standard.bool(forKey:"floatButton"),AXIsProcessTrusted() else{return}
            self?.pending?.cancel()
            let next = DispatchWorkItem{[weak self] in self?.capture()}
            self?.pending = next;DispatchQueue.main.asyncAfter(deadline:.now()+0.15,execute:next)
        }
        dismiss = NSEvent.addGlobalMonitorForEvents(matching:[.leftMouseDown,.rightMouseDown]){[weak self] _ in
            guard let self else {return}
            self.pending?.cancel();self.mini.orderOut(nil)
            if !self.m.pinned && self.m.page == .work {self.panel.orderOut(nil)}
        }
        var event = EventTypeSpec(eventClass:OSType(kEventClassKeyboard),eventKind:UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(),{_,_,_ in
            DispatchQueue.main.async {(NSApp.delegate as? App)?.hot()}
            return noErr
        },1,&event,nil,nil)
        let code = RegisterEventHotKey(UInt32(kVK_ANSI_B),UInt32(optionKey | controlKey),EventHotKeyID(signature:0x4249434C,id:1),GetApplicationEventTarget(),0,&hotKey)
        if code != noErr {popup.items.first?.title = "打开 bieclick";m.tip = "快捷键已被占用，请使用菜单栏。"}
        if !UserDefaults.standard.bool(forKey:"openedDirect122") {
            UserDefaults.standard.set(true,forKey:"openedDirect122");openReader()
        }
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool {openReader();return true}
    func clampedResultHeight(_ height: CGFloat, in bounds: NSRect) -> CGFloat {
        min(bounds.height - 12, min(440, max(58, ceil(height) + 4)))
    }
    func applyFrame(width: CGFloat, height: CGFloat, minSize: NSSize, bounds: NSRect) {
        let y = placedAbove ? panel.frame.minY : panel.frame.maxY - height
        var r = NSRect(x: panel.frame.minX, y: y, width: width, height: height)
        r.origin.x = max(bounds.minX + 4, min(bounds.maxX - width - 4, r.minX))
        r.origin.y = max(bounds.minY + 4, min(bounds.maxY - height - 4, r.minY))
        panel.minSize = minSize
        if panel.frame != r { panel.setFrame(r, display: true) }
    }
    func fitLayout(_ layout: Int) {
        let bounds = (panel.screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        if layout == 2 {
            placedAbove = false
            applyFrame(width: 512, height: min(bounds.height - 12, 650), minSize: NSSize(width: 464, height: 390), bounds: bounds)
        } else if layout == 0 {
            placedAbove = false
            applyFrame(width: resultWidth, height: 58, minSize: NSSize(width: 320, height: 52), bounds: bounds)
        } else {
            let h: CGFloat
            if measuredLookupID == m.lookupID && measuredHeight > 0 {
                h = clampedResultHeight(measuredHeight, in: bounds)
            } else if lastLayout == 1 && panel.isVisible {
                h = min(bounds.height - 12, min(440, max(58, panel.frame.height)))
            } else {
                h = 58
            }
            applyFrame(width: resultWidth, height: h, minSize: NSSize(width: 320, height: 52), bounds: bounds)
        }
        lastLayout = layout
    }
    func fitResult(_ height: CGFloat, for lookupID: UUID) {
        guard m.page == .work, m.workLayout == 1, lookupID == m.lookupID, height > 0 else { return }
        measuredLookupID = lookupID
        measuredHeight = height
        lastLayout = 1
        let bounds = (panel.screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        applyFrame(width: resultWidth, height: clampedResultHeight(height, in: bounds), minSize: NSSize(width: 320, height: 52), bounds: bounds)
    }
    func show(_ near:Bool = false) {
        m.showID = UUID()
        fitLayout(m.page != .work ? 2 : m.workLayout)
        mini.orderOut(nil)
        if near && !(m.pinned && panel.isVisible) {place(panel,offset:18)}
        NSApp.activate(ignoringOtherApps:true);panel.makeKeyAndOrderFront(nil)
    }
    func place(_ w:NSWindow,offset:CGFloat) {
        let pt = NSEvent.mouseLocation
        guard let rect = NSScreen.screens.first(where:{$0.frame.contains(pt)})?.visibleFrame else{return}
        let sz = w.frame.size
        let x = min(max(rect.minX+6,pt.x-45),rect.maxX-sz.width-6)
        var y = pt.y-sz.height-offset
        let flipped = y < rect.minY && pt.y+offset+sz.height<rect.maxY
        if flipped {y = pt.y+offset}
        if w === panel {placedAbove = flipped}
        w.setFrameOrigin(NSPoint(x:x,y:max(rect.minY+4,min(rect.maxY-sz.height-4,y))))
    }
    @objc func openReader(){m.reset();m.source = "";m.page = .work;show()}
    @objc func openSetup(){m.page = .settings;show()}
    @objc func openBook(){m.page = .book;show()}
    @objc func addPop(){installExtension()}
    @objc func quit(){NSApp.terminate(nil)}
    func focusedSelection()->String? {
        guard AXIsProcessTrusted(),let app = NSWorkspace.shared.frontmostApplication,app.processIdentifier != ProcessInfo.processInfo.processIdentifier else {return nil}
        let deny = (UserDefaults.standard.string(forKey:"excluded") ?? "").replacingOccurrences(of:"，",with:",").split(separator:",").map{String($0).clean.lowercased()}
        guard !deny.contains(app.localizedName?.lowercased() ?? ""),!deny.contains(app.bundleIdentifier?.lowercased() ?? "") else {return nil}
        var ref:CFTypeRef?
        let ax = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(ax,0.25)
        guard AXUIElementCopyAttributeValue(ax,kAXFocusedUIElementAttribute as CFString,&ref) == .success,let ref,CFGetTypeID(ref)==AXUIElementGetTypeID() else {return nil}
        let el = ref as! AXUIElement
        var role:CFTypeRef?
        AXUIElementCopyAttributeValue(el,kAXSubroleAttribute as CFString,&role)
        guard role as? String != "AXSecureTextField",let text = selection(el),!text.clean.isEmpty,text.count < 60000 else {return nil}
        m.previousElement = el;m.previousApp = app;m.original = text
        return text
    }
    func capture() {
        guard let text = focusedSelection() else {return}
        picked = text;place(mini,offset:12);mini.orderFrontRegardless()
    }
    func hot() {
        if let text = focusedSelection() {picked = text;useSelection(.translate)}
        else {openReader()}
    }
    func useSelection(_ choice:Mode) {
        guard !picked.isEmpty else{return}
        m.accept(picked,choice);show(true)
    }
    @objc func receive(_ p:NSPasteboard,userData:String,error:AutoreleasingUnsafeMutablePointer<NSString?>) {
        guard let text = p.string(forType:.string),!text.clean.isEmpty else {return}
        m.previousElement = nil
        if let original = focusedSelection(),original.clean != text.clean {m.previousElement = nil}
        m.accept(text,Mode(rawValue:userData) ?? .translate);show(true)
    }
}
MainActor.assumeIsolated {
let application = NSApplication.shared
let delegate = App()
application.delegate = delegate
withExtendedLifetime(delegate) { application.run() }
}
