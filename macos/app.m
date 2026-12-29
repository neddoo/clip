#import "clip.h"
#import <Carbon/Carbon.h>

@interface ClipApp : NSObject <NSApplicationDelegate>
@property (nonatomic) uint64_t history;
@property (nonatomic) NSPasteboard *board;
@property (nonatomic) NSInteger change;
@property (nonatomic) NSStatusItem *status;
@property (nonatomic) NSMenuItem *pauseItem;
@property (nonatomic) ClipPicker *picker;
@property (nonatomic) NSTimer *timer;
@property (nonatomic) EventHotKeyRef hotKey;
@property (nonatomic) EventHandlerRef handler;
- (void)togglePicker:(id)sender;
@end

static OSStatus hotKeyPressed(EventHandlerCallRef next, EventRef event, void *context) {
    (void)next;
    EventHotKeyID key;
    if (GetEventParameter(event, kEventParamDirectObject, typeEventHotKeyID, NULL,
                          sizeof(key), NULL, &key) != noErr || key.signature != 'Clip')
        return eventNotHandledErr;
    [(__bridge ClipApp *)context togglePicker:nil];
    return noErr;
}

static NSImage *clipMenuIcon(void) {
    NSImage *image = [NSImage imageWithSize:NSMakeSize(18, 18) flipped:YES drawingHandler:^BOOL(NSRect rect) {
        // Trace the app icon's ribbon with slightly wider gaps at menu bar size.
        NSPoint outer = NSMakePoint(-157, 0), top = NSMakePoint(197, 47), inner = NSMakePoint(-142, 0);
        NSBezierPath *path = [NSBezierPath bezierPath];
        [path moveToPoint:NSMakePoint(122, -170)];
        [path appendBezierPathWithArcWithCenter:outer radius:170 startAngle:270 endAngle:90 clockwise:YES];
        [path appendBezierPathWithArcWithCenter:top radius:123 startAngle:90 endAngle:-90 clockwise:YES];
        [path appendBezierPathWithArcWithCenter:inner radius:76 startAngle:270 endAngle:90 clockwise:YES];
        [path lineToPoint:NSMakePoint(98, 76)];
        [path lineToPoint:NSMakePoint(142, 18)];
        [path appendBezierPathWithArcWithCenter:inner radius:18 startAngle:90 endAngle:270];
        [path appendBezierPathWithArcWithCenter:top radius:65 startAngle:-90 endAngle:90];
        [path appendBezierPathWithArcWithCenter:outer radius:112 startAngle:90 endAngle:270];
        [path lineToPoint:NSMakePoint(166, -112)];
        [path closePath];

        NSAffineTransform *transform = [NSAffineTransform transform];
        [transform translateXBy:NSMidX(rect) - 0.2 yBy:NSMidY(rect) - 0.72];
        [transform scaleBy:1.0 / 36];
        [transform rotateByDegrees:-45];
        [path transformUsingAffineTransform:transform];
        [NSColor.whiteColor setFill];
        [path fill];
        return YES;
    }];
    image.template = YES;
    image.accessibilityDescription = @"Clip";
    return image;
}

@implementation ClipApp

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    self.picker = [ClipPicker new];
    self.picker.history = self.history;
    __weak ClipApp *app = self;
    self.picker.onChoose = ^(NSUInteger index) { [app copyItem:index]; };

    EventTypeSpec pressed = {kEventClassKeyboard, kEventHotKeyPressed};
    EventHotKeyID key = {'Clip', 1};
    EventTargetRef target = GetApplicationEventTarget();
    if (InstallEventHandler(target, hotKeyPressed, 1, &pressed, (__bridge void *)self, &_handler) == noErr)
        RegisterEventHotKey(kVK_Space, optionKey, key, target, 0, &_hotKey);

    self.status = [NSStatusBar.systemStatusBar statusItemWithLength:NSSquareStatusItemLength];
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Clip"];
    NSMenuItem *show = [menu addItemWithTitle:@"Show Clipboard" action:@selector(togglePicker:) keyEquivalent:@""];
    show.target = self;
    if (self.hotKey) {
        show.keyEquivalent = @" ";
        show.keyEquivalentModifierMask = NSEventModifierFlagOption;
    } else {
        [menu addItemWithTitle:@"⌥Space unavailable — shortcut in use" action:NULL keyEquivalent:@""];
    }
    [menu addItem:NSMenuItem.separatorItem];
    self.pauseItem = [menu addItemWithTitle:@"" action:@selector(togglePause:) keyEquivalent:@""];
    self.pauseItem.target = self;
    NSMenu *sizes = [[NSMenu alloc] initWithTitle:@"History Size"];
    NSMenuItem *size = [menu addItemWithTitle:sizes.title action:NULL keyEquivalent:@""];
    size.submenu = sizes;
    NSInteger saved = [NSUserDefaults.standardUserDefaults integerForKey:@"HistorySize"];
    for (NSNumber *n in @[@5, @25, @50]) {
        NSString *title = [NSString stringWithFormat:@"%@ Items", n];
        NSMenuItem *item = [sizes addItemWithTitle:title action:@selector(setHistorySize:) keyEquivalent:@""];
        item.target = self;
        item.tag = n.integerValue;
    }
    [self setHistorySize:[sizes itemWithTag:saved] ?: [sizes itemWithTag:25]];
    [menu addItemWithTitle:@"Clear History" action:@selector(clearHistory:) keyEquivalent:@""].target = self;
    [menu addItem:NSMenuItem.separatorItem];
    [menu addItemWithTitle:@"Quit Clip" action:@selector(terminate:) keyEquivalent:@"q"].target = NSApp;
    self.status.menu = menu;
    [self updateRecording];
}

- (void)togglePause:(id)sender {
    [NSUserDefaults.standardUserDefaults setBool:self.timer != nil forKey:@"Paused"];
    [self updateRecording];
}

- (void)updateRecording {
    [self.timer invalidate];
    self.timer = nil;
    BOOL paused = [NSUserDefaults.standardUserDefaults boolForKey:@"Paused"];
    self.pauseItem.title = paused ? @"Resume Recording" : @"Pause Recording";
    self.status.button.image = paused
        ? [NSImage imageWithSystemSymbolName:@"pause.circle" accessibilityDescription:@"Clip — Recording paused"]
        : clipMenuIcon();
    self.status.button.toolTip = paused ? @"Clip — Recording paused" : @"Clip";
    if (!paused) {
        // Start at the current change count so copies made while paused stay private.
        self.change = self.board.changeCount;
        self.timer = [NSTimer scheduledTimerWithTimeInterval:0.3 target:self
                              selector:@selector(poll:) userInfo:nil repeats:YES];
        self.timer.tolerance = 0.05;
    }
}

- (void)setHistorySize:(NSMenuItem *)choice {
    for (NSMenuItem *item in choice.menu.itemArray)
        item.state = item == choice ? NSControlStateValueOn : NSControlStateValueOff;
    [NSUserDefaults.standardUserDefaults setInteger:choice.tag forKey:@"HistorySize"];
    clip_set_limit(self.history, choice.tag);
    if (self.picker.visible) [self.picker refresh];
}

- (void)clearHistory:(id)sender {
    self.change = self.board.changeCount;
    clip_clear(self.history);
    [self.picker orderOut:nil];
}

- (void)poll:(NSTimer *)timer {
    NSInteger count = self.board.changeCount;
    if (!self.timer || count == self.change) return;
    self.change = count;
    if (clip_capture(self.board, count, self.history) && self.picker.visible)
        [self.picker refresh];
}

- (void)copyItem:(NSUInteger)index {
    if (!clip_choose(self.history, (uintptr_t)(__bridge void *)self.board, index)) {
        NSBeep();
        return;
    }
    self.change = self.board.changeCount;
    [self.picker orderOut:nil];
}

- (void)togglePicker:(id)sender {
    if (self.picker.visible) {
        [self.picker orderOut:nil];
        return;
    }
    [self poll:nil];
    self.picker.emptyMessage = self.timer ? @"Copy text or an image to start your history." : @"Clipboard recording is paused.";
    if (@available(macOS 15.4, *)) {
        if (self.timer && self.board.accessBehavior == NSPasteboardAccessBehaviorAlwaysDeny)
            self.picker.emptyMessage = @"Allow Clip to paste from other apps in System Settings.";
    }
    [self.picker show];
}

- (void)applicationWillTerminate:(NSNotification *)notification {
    [self.timer invalidate];
    if (self.hotKey) UnregisterEventHotKey(self.hotKey);
    if (self.handler) RemoveEventHandler(self.handler);
}
@end

uint8_t clip_run(uint64_t handle) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        __attribute__((objc_precise_lifetime)) ClipApp *app = [ClipApp new];
        app.history = handle;
        app.board = NSPasteboard.generalPasteboard;
        NSApp.delegate = app;
        [NSApp run];
        return 0;
    }
}
