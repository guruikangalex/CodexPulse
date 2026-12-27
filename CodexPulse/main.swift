import SwiftUI
import AppKit
import WidgetKit

final class Delegate:NSObject,NSApplicationDelegate {
    let model=Monitor()
    var item:NSStatusItem!
    var window:NSWindow!
    var timer:Timer?
    var lastReload=Date.distantPast
    var lastQuota:Double?
    func applicationDidFinishLaunching(_ notification:Notification) {
        let host=NSHostingView(rootView:PulseView(m:model))
        window=NSWindow(contentRect:NSRect(x:0,y:0,width:678,height:684),
                        styleMask:[.titled,.closable,.miniaturizable],backing:.buffered,defer:false)
        window.title="Codex Pulse"
        window.isReleasedWhenClosed=false
        window.appearance=NSAppearance(named:.darkAqua)
        window.backgroundColor=NSColor(srgbRed:0.06,green:0.09,blue:0.14,alpha:1)
        window.isMovableByWindowBackground=true
        window.collectionBehavior=[.moveToActiveSpace]
        window.contentView=host
        window.center()
        model.onHelp={ [weak self] in self?.instructions() }
        model.onChange={ [weak self] in self?.updateItem() }
        item=NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
        let img=NSImage(systemSymbolName:"waveform.path.ecg",accessibilityDescription:"Codex Pulse")
        img?.isTemplate=true
        item.button?.image=img
        item.button?.imagePosition = .imageLeading
        item.button?.font = .monospacedDigitSystemFont(ofSize:12,weight:.medium)
        let menu=NSMenu()
        func add(_ label:String,_ sel:Selector,_ key:String="") {
            let i=menu.addItem(withTitle:label,action:sel,keyEquivalent:key)
            i.target=self
        }
        add("打开 Codex Pulse",#selector(show))
        add("如何添加桌面小组件",#selector(instructions))
        add("刷新并通知小组件",#selector(forceUpdate),"r")
        add("关闭主窗口",#selector(closeWindow),"w")
        menu.addItem(.separator())
        add("退出 Codex Pulse",#selector(quit),"q")
        let bar=NSMenu()
        let root=bar.addItem(withTitle:"Codex Pulse",action:nil,keyEquivalent:"")
        root.submenu=menu
        NSApp.mainMenu=bar
        item.menu=menu.copy() as? NSMenu
        show()
        refresh()
        timer=Timer.scheduledTimer(withTimeInterval:60,repeats:true){ [weak self] _ in self?.refresh() }
        timer?.tolerance=4
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(refresh),name:NSWorkspace.didWakeNotification,object:nil)
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows:Bool)->Bool {
        show()
        return false
    }
    func application(_ application:NSApplication,open urls:[URL]) {
        if urls.contains(where:{$0.scheme=="codexpulse"}) {show()}
    }
    @objc func show() {
        guard let window else{return}
        if window.isMiniaturized {window.deminiaturize(nil)}
        if window.screen==nil {window.center()}
        NSApp.unhide(nil)
        NSApp.activate(ignoringOtherApps:true)
        window.makeKeyAndOrderFront(nil)
    }
    @objc func instructions(){
        show()
        let alert=NSAlert()
        alert.messageText="把 Codex Pulse 加到桌面"
        alert.informativeText="在桌面空白处右键，选择「编辑小组件」，搜索 Codex Pulse。选好尺寸后点按组件，再点「完成」。\n\n点按组件可打开本面板。关闭红色窗口按钮后仍会同步。退出应用会停止采集。小组件的显示时间由 macOS 调度。"
        alert.addButton(withTitle:"知道了")
        alert.beginSheetModal(for:window)
    }
    func updateItem(){
        let last=model.snap?.points.last
        let ok=(last?[2] ?? 0)>Date().timeIntervalSince1970
        item.button?.title=ok ? " "+number(last?[1],0,"%"):" —"
        item.button?.toolTip=model.error.isEmpty ? "Codex Pulse · 周额度剩余 · 最近读数 "+(last.map{dateText($0[0])} ?? "暂无") : model.error
        guard let s=model.snap,model.error.isEmpty else{return}
        do {
            let r=Reading(s)
            try r.save()
            model.widgetError=""
            let elapsed=Date().timeIntervalSince(lastReload)
            if elapsed>=900 || (elapsed>=300 && r.remaining != lastQuota) {
                WidgetCenter.shared.reloadTimelines(ofKind:pulseKind)
                lastReload=Date();lastQuota=r.remaining
            }
        } catch {
            model.widgetError="未能同步到小组件 · 请检查组件容器权限（\((error as NSError).code)）"
        }
    }
    @objc func closeWindow(){window.performClose(nil)}
    @objc func forceUpdate(){lastReload = .distantPast;refresh()}
    @objc func refresh(){model.refresh()}
    @objc func quit(){NSApp.terminate(nil)}
}

@MainActor func preview() throws {
    let m=Monitor()
    let s=try JSONDecoder().decode(Snapshot.self,from:Data(contentsOf:URL(fileURLWithPath:".pulse/preview.json")))
    m.snap=s
    func save<V:View>(_ v:V,_ name:String)throws {
        let renderer=ImageRenderer(content:v)
        renderer.scale=2
        let image=renderer.cgImage!
        try NSBitmapImageRep(cgImage:image).representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:".pulse/\(name).png"))
    }
    try save(PulseView(m:m),"dashboard")
    let entry=PulseEntry(date:Date(),data:Reading(s))
    for f in [WidgetFamily.systemSmall,.systemMedium,.systemLarge] {
        let face=WidgetFace(entry:entry,family:f)
            .padding(15).frame(width:f == .systemSmall ? 156:334,height:f == .systemLarge ? 354:156)
            .environment(\.colorScheme,.dark)
            .background(LinearGradient(colors:[Color(red:0.068,green:0.18,blue:0.22),Color(red:0.05,green:0.07,blue:0.13)],startPoint:.topLeading,endPoint:.bottomTrailing))
            .clipShape(RoundedRectangle(cornerRadius:20))
        try save(face,"widget-\(f)")
    }
}
let app=NSApplication.shared
let delegate=Delegate()
if CommandLine.arguments.contains("--preview") {
    try MainActor.assumeIsolated {try preview()}
} else {
    app.setActivationPolicy(.regular)
    app.delegate=delegate
    app.run()
}
