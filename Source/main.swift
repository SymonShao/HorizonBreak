import Cocoa

// Keep audio resources out of the long-lived timer process.
func playCue(_ name:String, volume:String) {
    let player = Process()
    player.executableURL = URL(fileURLWithPath:"/usr/bin/afplay")
    player.arguments = ["-v",volume,"/System/Library/Sounds/\(name).aiff"]
    try? player.run()
}

func color(_ rgb:Int)->NSColor {
    NSColor(srgbRed: CGFloat(rgb >> 16)/255, green:CGFloat((rgb >> 8)&255)/255, blue:CGFloat(rgb&255)/255, alpha:1)
}
func stamp(_ time:Double)->String {
    let n = max(0,Int(ceil(time)))
    return String(format:"%02d:%02d",n/60,n%60)
}
class Cover:NSWindow {
    override var canBecomeKey:Bool { true }
    override func keyDown(with event:NSEvent) {
        if event.keyCode == 53 { controller.finish() }
    }
}
class Scene:NSView {
    var countdown = "03:00"
    override func draw(_ rect:NSRect) {
        let w = bounds.width, h = bounds.height, s = min(w/720,h/640,1.5)
        let onlyTime = rect.minY > h*0.40 && rect.maxY < h*0.69
        NSGradient(colors:[color(0xffc990),color(0x387882),color(0x0b283d)])!.draw(in:bounds,angle:90)
        if !onlyTime {
        let r = 34*s
        color(0xffe2ad).setFill()
        NSBezierPath(ovalIn:NSRect(x:w*0.74-r,y:h*0.32-r,width:r*2,height:r*2)).fill()
        for (i,c) in [0x568387,0x30646c,0x184953,0x0b323e,0x082633].enumerated() {
            let p = NSBezierPath()
            p.move(to:.zero)
            for j in 0...500 {
                let x = CGFloat(j)/500, k = CGFloat(i)
                var y = 0.29 - k*0.052 + 0.051*cos(x*6.8+k*1.6)
                y += 0.019*sin(x*16+k*3) + 0.007*cos(x*37+k)
                y += 0.003*sin(x*95+k) + 0.001*cos(x*243)
                p.line(to:NSPoint(x:x*w,y:y*h))
            }
            p.line(to:NSPoint(x:w,y:0)); p.close(); color(c).setFill(); p.fill()
        }
        }
        func label(_ t:String,_ y:CGFloat,_ f:NSFont,_ alpha:CGFloat = 1) {
            let a:[NSAttributedString.Key:Any] = [.font:f,.foregroundColor:NSColor.white.withAlphaComponent(alpha)]
            let size = t.size(withAttributes:a)
            t.draw(at:NSPoint(x:(w-size.width)/2,y:h*y-size.height/2),withAttributes:a)
        }
        label("起身，望向远方",0.79,.systemFont(ofSize:32*s,weight:.medium))
        label("放松双肩，让视线停在远处",0.715,.systemFont(ofSize:16*s),0.85)
        label(countdown,0.55,.monospacedDigitSystemFont(ofSize:104*s,weight:.light))
        label("按 Esc 提前结束休息",0.072,.systemFont(ofSize:14*s),0.78)
    }
}

struct Session {
    var elapsed = 0.0
    mutating func advance(_ dt:Double, idle:Double, limit:Double, rest:Double, detect:Bool)->Bool {
        if detect && idle >= rest { elapsed = 0; return false }
        elapsed += max(0,dt)
        return elapsed >= limit
    }
}
class Controller:NSObject, NSApplicationDelegate, NSWindowDelegate {
    var timer: Timer?
    var child: Process?
    let renderer = CommandLine.arguments.contains("--render-break")
    func schedule(_ delay:Double) {
        timer?.invalidate()
        let next = Timer(timeInterval:max(0.02,delay),repeats:false) { _ in self.tick() }
        next.tolerance = min(0.5,delay*0.04)
        timer = next
        RunLoop.main.add(next,forMode:.common)
    }
    func windowWillClose(_ notification:Notification) {
        panel = nil
        tick()
    }
    func windowDidChangeOcclusionState(_ notification:Notification) {
        if panel != nil { tick() }
    }
    func applicationWillTerminate(_ notification:Notification) {
        if child?.isRunning == true { child?.terminate() }
    }
    lazy var counter = NSTextField(labelWithString:"")
    lazy var caption = NSTextField(labelWithString:"")
    lazy var pauseButton = NSButton(title:"暂停计时",target:nil,action:nil)
    var panel:NSWindow!
    let prefs = UserDefaults.standard
    lazy var item = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
    var work:Double { min(240,max(5,prefs.double(forKey:"work")))*60 }
    var rest:Double { min(240,max(1,prefs.double(forKey:"rest")))*60 }
    var detect:Bool { prefs.bool(forKey:"detect") }
    var session = Session()
    var paused = false, editing = false
    var blocked = Set<String>()
    var windows = [Cover]()
    var end:Double?
    var now:Double { ProcessInfo.processInfo.systemUptime }
    var last = 0.0
    var previous:NSRunningApplication?
    var observers = [NSObjectProtocol]()
    func setupPanel() {
        panel = NSWindow(contentRect:NSRect(x:0,y:0,width:400,height:245),styleMask:[.titled,.closable,.miniaturizable],backing:.buffered,defer:false)
        panel.delegate = self
        panel.title = "远眺"
        panel.isReleasedWhenClosed = false
        panel.center()
        for (label,y,size) in [(caption,190,15),(counter,108,54)] {
            label.frame = NSRect(x:0,y:CGFloat(y),width:400,height:CGFloat(size+18))
            label.alignment = .center
            label.font = .monospacedDigitSystemFont(ofSize:CGFloat(size),weight:.medium)
            panel.contentView?.addSubview(label)
        }
        let buttons = [NSButton(title:"现在休息",target:self,action:#selector(start)),pauseButton,NSButton(title:"设置…",target:self,action:#selector(settings))]
        pauseButton.target = self
        pauseButton.action = #selector(toggle)
        for (i,b) in buttons.enumerated() {
            b.frame = NSRect(x:CGFloat(20+121*i),y:60,width:118,height:36)
            panel.contentView?.addSubview(b)
        }
        let note = NSTextField(labelWithString:"关闭窗口后继续计时，点击 Dock 图标可重新打开")
        note.textColor = .secondaryLabelColor
        note.alignment = .center
        note.frame = NSRect(x:0,y:20,width:400,height:23)
        panel.contentView?.addSubview(note)
    }
    func setupMenu() {
        let bar = NSMenu()
        let entry = NSMenuItem()
        bar.addItem(entry)
        entry.submenu = NSMenu()
        entry.submenu?.addItem(withTitle:"退出远眺",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        NSApp.mainMenu = bar
    }
    @objc func reveal() {
        if end != nil || editing { return }
        if panel == nil { setupPanel() }
        panel.deminiaturize(nil)
        NSApp.activate(ignoringOtherApps:true)
        panel.makeKeyAndOrderFront(nil)
        tick()
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool {
        reveal()
        return true
    }
    func applicationDidFinishLaunching(_ notification:Notification) {
        if renderer {
            guard let until = Double(CommandLine.arguments.last ?? ""), until > now else { exit(0) }
            end = until
            show()
            tick()
            return
        }
        prefs.register(defaults:["work":45,"rest":3,"detect":true])
        item.button?.image = NSImage(systemSymbolName:"mountain.2",accessibilityDescription:"远眺")
        item.button?.font = .monospacedDigitSystemFont(ofSize:13,weight:.regular)
        menu()
        let nc = NSWorkspace.shared.notificationCenter
        func watch(_ center:NotificationCenter,_ name:Notification.Name,_ key:String,_ off:Bool) {
            observers.append(center.addObserver(forName:name,object:nil,queue:.main) { _ in
                if off { self.blocked.insert(key); self.finish() }
                else { self.blocked.remove(key); self.last = self.now; self.tick() }
            })
        }
        watch(nc,NSWorkspace.willSleepNotification,"sleep",true)
        watch(nc,NSWorkspace.didWakeNotification,"sleep",false)
        watch(nc,NSWorkspace.screensDidSleepNotification,"display",true)
        watch(nc,NSWorkspace.screensDidWakeNotification,"display",false)
        watch(nc,NSWorkspace.sessionDidResignActiveNotification,"user",true)
        watch(nc,NSWorkspace.sessionDidBecomeActiveNotification,"user",false)
        let dc = DistributedNotificationCenter.default()
        watch(dc,.init("com.apple.screenIsLocked"),"lock",true)
        watch(dc,.init("com.apple.screenIsUnlocked"),"lock",false)
        last = now
        setupMenu()
        if CommandLine.arguments.contains("--background") { tick() } else { reveal() }
    }
    func menu() {
        let m = NSMenu()
        func add(_ name:String,_ action:Selector,_ key:String = "") {
            m.addItem(withTitle:name,action:action,keyEquivalent:key).target = self
        }
        add("打开远眺",#selector(reveal))
        add("现在休息（\(stamp(rest))）",#selector(start))
        add(paused ? "继续计时" : "暂停计时",#selector(toggle))
        add("重新计时",#selector(finish))
        m.addItem(.separator())
        add("设置…",#selector(settings),",")
        add("退出远眺",#selector(quit),"q")
        item.menu = m
    }
    @objc func toggle() { paused.toggle(); last = now; menu(); tick() }
    @objc func quit() { NSApp.terminate(nil) }
    func tick() {
        timer?.invalidate()
        let t = now, dt = t-last
        last = t
        guard blocked.isEmpty && !editing else { return }
        if let end {
            if t >= end {
                // Only the renderer reaches this branch on natural completion.
                // Esc and cancellation go straight to finish().
                if renderer { playCue("Glass",volume:"0.35") }
                finish()
                return
            }
            if renderer {
                let remaining = end-t
                let value = stamp(remaining)
                for window in windows {
                    if let v = window.contentView as? Scene, v.countdown != value {
                        v.countdown = value
                        v.setNeedsDisplay(NSRect(x:0,y:v.bounds.height*0.43,width:v.bounds.width,height:v.bounds.height*0.24))
                    }
                }
                schedule(remaining-ceil(remaining)+1)
            } else { schedule(end-t+1) }
            return
        }
        let idle = detect && !paused ? CGEventSource.secondsSinceLastEventType(.combinedSessionState,eventType:unsafeBitCast(UInt32.max, to:CGEventType.self)) : 0
        let before = work-session.elapsed
        if !paused && session.advance(dt,idle:idle,limit:work,rest:rest,detect:detect) { start(); return }
        let left = work-session.elapsed
        if (before > 5 && left <= 5) || (before > 3 && left <= 3) || (before > 1 && left <= 1) { playCue("Tink",volume:"0.12") }
        let visible = panel?.occlusionState.contains(.visible) == true
        if visible {
            let value = stamp(left)
            if counter.stringValue != value { counter.stringValue = value }
            let title = paused ? "已暂停" : "距离下次休息 · 休息时长 " + stamp(rest)
            if caption.stringValue != title { caption.stringValue = title }
            let button = paused ? "继续计时" : "暂停计时"
            if pauseButton.title != button { pauseButton.title = button }
        }
        let title = paused ? " 已暂停" : (left <= 60 ? " "+stamp(left) : " "+String(Int(ceil(left/60)))+"分")
        if item.button?.title != title { item.button?.title = title }
        guard !paused else { return }
        let step:Double = visible || left <= 60 ? 1 : 60
        var delay = left - (ceil(left/step)-1)*step
        if detect {
            // Wake at the idle threshold, including when input stops between ticks.
            if idle >= rest { delay = min(5,rest/4) }
            else { delay = min(delay,rest-idle) }
        }
        schedule(delay)
    }
    @objc func start() {
        guard end == nil && blocked.isEmpty && !editing else { return }
        previous = NSWorkspace.shared.frontmostApplication
        let until = now+rest
        end = until
        let process = Process()
        process.executableURL = Bundle.main.executableURL
        process.arguments = ["--render-break",String(until)]
        process.terminationHandler = { [weak self] finished in
            DispatchQueue.main.async {
                guard let self, self.child === finished else { return }
                self.child = nil
                self.finish()
            }
        }
        child = process
        do {
            try process.run()
            schedule(rest+1)
        } catch {
            child = nil
            end = nil
            paused = true
            menu()
            NSAlert(error:error).runModal()
            finish()
        }
    }
    func applicationDidChangeScreenParameters(_ notification:Notification) {
        if renderer && end != nil { show() }
    }
    func show() {
        for w in windows { w.orderOut(nil) }
        windows.removeAll()
        for screen in NSScreen.screens {
            let w = Cover(contentRect:screen.frame,styleMask:.borderless,backing:.buffered,defer:false)
            w.hasShadow = false
            w.level = .screenSaver
            w.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.stationary]
            let view = Scene(frame:NSRect(origin:.zero,size:screen.frame.size))
            view.countdown = stamp((end ?? now)-now)
            w.contentView = view
            windows.append(w)
            w.orderFrontRegardless()
        }
        NSApp.activate(ignoringOtherApps:true)
        windows.first?.makeKeyAndOrderFront(nil)
    }
    @objc func finish() {
        if renderer { NSApp.terminate(nil); return }
        end = nil
        let old = child
        child = nil
        if old?.isRunning == true { old?.terminate() }
        previous = nil
        session = Session(); last = now
        tick()
    }
    @objc func settings() {
        guard end == nil && !editing else { return }
        editing = true
        defer { editing = false; last = now; tick() }
        NSApp.activate(ignoringOtherApps:true)
        let alert = NSAlert()
        alert.messageText = "远眺 · 休息设置"
        alert.informativeText = "工作 5–240 分钟，休息 1–240 分钟。保存后重新计时。"
        let box = NSView(frame:NSRect(x:0,y:0,width:340,height:116))
        func field(_ name:String,_ value:Double,_ y:CGFloat)->NSTextField {
            let l = NSTextField(labelWithString:name)
            l.frame = NSRect(x:0,y:y,width:175,height:22)
            let f = NSTextField(string:String(format:"%g",value/60))
            f.frame = NSRect(x:186,y:y,width:115,height:24)
            box.addSubview(l); box.addSubview(f); return f
        }
        let a = field("连续使用（分钟）",work,83), b = field("休息时长（分钟）",rest,48)
        let check = NSButton(checkboxWithTitle:"无键鼠操作达到休息时长时，重新计时",target:nil,action:nil)
        check.state = detect ? .on : .off
        check.sizeToFit(); box.addSubview(check)
        alert.accessoryView = box
        alert.addButton(withTitle:"保存"); alert.addButton(withTitle:"取消")
        alert.window.initialFirstResponder = a
        while alert.runModal() == .alertFirstButtonReturn {
            guard let x = Double(a.stringValue),let y = Double(b.stringValue),
                  (5...240).contains(x),(1...240).contains(y) else {
                alert.informativeText = "请检查时长。工作 5–240 分钟，休息 1–240 分钟。"; continue
            }
            prefs.set(x,forKey:"work"); prefs.set(y,forKey:"rest")
            prefs.set(check.state == .on,forKey:"detect")
            finish(); menu(); break
        }
    }
}
let app = NSApplication.shared
let controller = Controller()
if controller.renderer { app.setActivationPolicy(.accessory) }
app.delegate = controller
app.run()
