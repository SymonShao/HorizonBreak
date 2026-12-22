#import <Cocoa/Cocoa.h>
#include "timer.h"

static double now(void){return NSProcessInfo.processInfo.systemUptime;}
static NSString *stamp(double t){
    int n=ceil(fmax(0,t));
    return [NSString stringWithFormat:@"%02d:%02d",n/60,n%60];
}
@interface Horizon:NSObject<NSApplicationDelegate,NSWindowDelegate>{
    Clock clockState;
    double work,rest;
    BOOL detect,editing;
    NSUInteger blocked;
    NSTimer *timer;
    NSTask *child;
    NSStatusItem *item;
    NSWindow *panel;
    NSTextField *counter,*caption;
    NSButton *pauseButton;
}
@end
@implementation Horizon
-(void)watch:(NSNotificationCenter*)center off:(NSString*)off on:(NSString*)on bit:(NSUInteger)bit {
    [center addObserverForName:off object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n){
        self->blocked|=bit; [self reset];
    }];
    [center addObserverForName:on object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n){
        self->blocked&=~bit; self->clockState.last=now(); [self tick];
    }];
}
-(void)applicationDidFinishLaunching:(NSNotification*)note {
    NSUserDefaults *d=NSUserDefaults.standardUserDefaults;
    [d registerDefaults:@{@"work":@45,@"rest":@3,@"detect":@YES}];
    work=fmin(240,fmax(5,[d doubleForKey:@"work"]))*60; rest=fmin(240,fmax(1,[d doubleForKey:@"rest"]))*60; detect=[d boolForKey:@"detect"];
    NSNotificationCenter *nc=NSWorkspace.sharedWorkspace.notificationCenter;
    [self watch:nc off:NSWorkspaceWillSleepNotification on:NSWorkspaceDidWakeNotification bit:1];
    [self watch:nc off:NSWorkspaceScreensDidSleepNotification on:NSWorkspaceScreensDidWakeNotification bit:2];
    [self watch:nc off:NSWorkspaceSessionDidResignActiveNotification on:NSWorkspaceSessionDidBecomeActiveNotification bit:4];
    [self watch:NSDistributedNotificationCenter.defaultCenter off:@"com.apple.screenIsLocked" on:@"com.apple.screenIsUnlocked" bit:8];
    item=[NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
    item.button.image=[NSImage imageWithSystemSymbolName:@"mountain.2" accessibilityDescription:@"远眺 C"];
    item.button.font=[NSFont monospacedDigitSystemFontOfSize:13 weight:NSFontWeightRegular];
    NSMenu *bar=[NSMenu new],*appMenu=[NSMenu new];
    [bar addItemWithTitle:@"远眺 C" action:nil keyEquivalent:@""].submenu=appMenu;
    [appMenu addItemWithTitle:@"退出远眺 C" action:@selector(terminate:) keyEquivalent:@"q"];
    NSApp.mainMenu=bar;
    [self menu];
    clockState.last=now();
    if([NSProcessInfo.processInfo.arguments containsObject:@"--background"]) [self tick];
    else [self reveal];
}
-(void)menu {
    NSMenu *m=[NSMenu new];
    void (^add)(NSString*,SEL)=^(NSString *name,SEL action){
        [m addItemWithTitle:name action:action keyEquivalent:@""].target=self;
    };
    add(@"打开远眺 C",@selector(reveal));
    add([NSString stringWithFormat:@"现在休息（%@）",stamp(rest)],@selector(start));
    add(clockState.paused?@"继续计时":@"暂停计时",@selector(toggle));
    add(@"重新计时",@selector(reset));
    [m addItem:NSMenuItem.separatorItem];
    add(@"设置…",@selector(settings));
    [m addItemWithTitle:@"退出远眺 C" action:@selector(terminate:) keyEquivalent:@"q"];
    item.menu=m;
}
-(BOOL)applicationShouldHandleReopen:(NSApplication*)app hasVisibleWindows:(BOOL)visible {
    [self reveal]; return YES;
}
-(void)reveal {
    if(child||editing)return;
    if(!panel){
        panel=[[NSWindow alloc]initWithContentRect:NSMakeRect(0,0,400,245) styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskMiniaturizable backing:NSBackingStoreBuffered defer:NO];
        panel.releasedWhenClosed=NO; panel.delegate=self; panel.title=@"远眺 C"; [panel center];
        NSTextField* (^label)(NSString*,int,int)=^(NSString *text,int y,int size){
            NSTextField *f=[NSTextField labelWithString:text];
            f.frame=NSMakeRect(0,y,400,size+18); f.alignment=NSTextAlignmentCenter;
            f.font=[NSFont monospacedDigitSystemFontOfSize:size weight:NSFontWeightMedium];
            [self->panel.contentView addSubview:f]; return f;
        };
        caption=label(@"",190,15); counter=label(@"",108,54);
        label(@"关闭窗口后继续计时，点击 Dock 图标可重新打开",14,12).textColor=NSColor.secondaryLabelColor;
        NSButton* (^button)(NSString*,int,SEL)=^(NSString *title,int x,SEL action){
            NSButton *b=[NSButton buttonWithTitle:title target:self action:action];
            b.frame=NSMakeRect(x,60,118,36); [self->panel.contentView addSubview:b]; return b;
        };
        button(@"现在休息",20,@selector(start));
        pauseButton=button(@"暂停计时",141,@selector(toggle));
        button(@"设置…",262,@selector(settings));
    }
    [NSApp activateIgnoringOtherApps:YES]; [panel makeKeyAndOrderFront:nil]; [self tick];
}
-(void)windowWillClose:(NSNotification*)n {
    panel.delegate=nil; panel=nil; counter=nil; caption=nil; pauseButton=nil; [self tick];
}
-(void)windowDidChangeOcclusionState:(NSNotification*)n { [self tick]; }
-(void)tick {
    [timer invalidate]; timer=nil;
    if(blocked||child||editing)return;
    BOOL visible=(panel.occlusionState&NSWindowOcclusionStateVisible)!=0;
    double idle=detect&&!clockState.paused?CGEventSourceSecondsSinceLastEventType(kCGEventSourceStateCombinedSessionState,kCGAnyInputEventType):0;
    double before=work-clockState.elapsed;
    double delay=advance(&clockState,now(),idle,work,rest,detect,visible);
    if(delay==0){[self start];return;}
    double left=work-clockState.elapsed;
    if((before>5 && left<=5) || (before>3 && left<=3) || (before>1 && left<=1)){
        NSTask *player=[NSTask new];
        player.executableURL=[NSURL fileURLWithPath:@"/usr/bin/afplay"];
        player.arguments=@[@"-v",@"0.12",@"/System/Library/Sounds/Tink.aiff"];
        [player launchAndReturnError:nil];
    }
    BOOL paused=clockState.paused;
    if(visible){
        counter.stringValue=stamp(left);
        NSString *title=paused?@"已暂停":[NSString stringWithFormat:@"距离下次休息 · 休息时长 %@",stamp(rest)];
        if(![caption.stringValue isEqual:title])caption.stringValue=title;
        NSString *button=paused?@"继续计时":@"暂停计时";
        if(![pauseButton.title isEqual:button])pauseButton.title=button;
    }
    NSString *value=paused?@" 已暂停":left<=60?[@" " stringByAppendingString:stamp(left)]:[NSString stringWithFormat:@" %d分",(int)ceil(left/60)];
    if(![item.button.title isEqual:value])item.button.title=value;
    if(delay<0)return;
    timer=[NSTimer timerWithTimeInterval:delay repeats:NO block:^(NSTimer *t){[self tick];}];
    timer.tolerance=fmin(.5,delay*.04);
    [NSRunLoop.mainRunLoop addTimer:timer forMode:NSRunLoopCommonModes];
}
-(void)toggle {
    if(!clockState.paused)[self tick];
    clockState.paused=!clockState.paused; clockState.last=now(); [self menu]; [self tick];
}
-(void)reset {
    NSTask *old=child; child=nil; if(old.running)[old terminate];
    clockState.elapsed=0; clockState.last=now(); [self tick];
}
-(void)applicationWillTerminate:(NSNotification*)note { if(child.running)[child terminate]; }
-(void)start {
    if(blocked||child||editing)return;
    [timer invalidate]; timer=nil;
    child=[NSTask new];
    child.executableURL=[NSBundle.mainBundle URLForAuxiliaryExecutable:@"Break"];
    child.arguments=@[@"--render-break",[@(now()+rest) stringValue]];
    __weak Horizon *weakSelf=self;
    child.terminationHandler=^(NSTask *done){
        dispatch_async(dispatch_get_main_queue(),^{Horizon *owner=weakSelf; if(owner && owner->child==done)[owner reset];});
    };
    NSError *error=nil;
    if(![child launchAndReturnError:&error]){
        child=nil; clockState.paused=true; [self menu]; [self reset]; [NSApp presentError:error];
    }
}
-(void)settings {
    if(child||editing)return;
    [self tick]; if(child)return;
    editing=YES; [timer invalidate]; [NSApp activateIgnoringOtherApps:YES];
    NSAlert *a=[NSAlert new]; a.messageText=@"远眺 C · 休息设置";
    a.informativeText=@"工作 5–240 分钟，休息 1–240 分钟。保存后重新计时。";
    NSView *box=[[NSView alloc]initWithFrame:NSMakeRect(0,0,340,116)];
    NSTextField* (^field)(NSString*,double,int)=^(NSString *name,double value,int y){
        NSTextField *l=[NSTextField labelWithString:name]; l.frame=NSMakeRect(0,y,175,22);
        NSTextField *f=[NSTextField textFieldWithString:[NSString stringWithFormat:@"%g",value/60]];
        f.frame=NSMakeRect(186,y,115,24); [box addSubview:l]; [box addSubview:f]; return f;
    };
    NSTextField *x=field(@"连续使用（分钟）",work,83),*y=field(@"休息时长（分钟）",rest,48);
    NSButton *check=[NSButton checkboxWithTitle:@"无键鼠操作达到休息时长时，重新计时" target:nil action:nil];
    check.state=detect; [check sizeToFit]; [box addSubview:check]; a.accessoryView=box;
    [a addButtonWithTitle:@"保存"]; [a addButtonWithTitle:@"取消"]; a.window.initialFirstResponder=x;
    while([a runModal]==NSAlertFirstButtonReturn){
        NSScanner *sx=[NSScanner scannerWithString:x.stringValue],*sy=[NSScanner scannerWithString:y.stringValue];
        double u,v;
        if([sx scanDouble:&u]&&sx.isAtEnd&&[sy scanDouble:&v]&&sy.isAtEnd&&u>=5&&u<=240&&v>=1&&v<=240){
            work=u*60; rest=v*60; detect=check.state==NSControlStateValueOn;
            NSUserDefaults *d=NSUserDefaults.standardUserDefaults;
            [d setDouble:u forKey:@"work"]; [d setDouble:v forKey:@"rest"]; [d setBool:detect forKey:@"detect"];
            clockState.elapsed=0; [self menu]; break;
        }
        a.informativeText=@"请检查时长。工作 5–240 分钟，休息 1–240 分钟。";
    }
    editing=NO; clockState.last=now(); [self tick];
}
@end
int main(void){
    @autoreleasepool {
        NSApplication *app=NSApplication.sharedApplication;
        __attribute__((objc_precise_lifetime)) Horizon *delegate=[Horizon new];
        app.delegate=delegate; [app run];
    }
    return 0;
}
