#import "clip.h"
#import <Carbon/Carbon.h>

static NSString *const ShortcutKey = @"ClipboardShortcut";
static NSString *const HistoryKey = @"HistorySize";
static const NSEventModifierFlags ShortcutModifiers = NSEventModifierFlagControl |
    NSEventModifierFlagOption | NSEventModifierFlagShift | NSEventModifierFlagCommand;

static UInt32 carbonModifiers(NSEventModifierFlags flags) {
    UInt32 result = 0;
    if (flags & NSEventModifierFlagControl) result |= controlKey;
    if (flags & NSEventModifierFlagOption) result |= optionKey;
    if (flags & NSEventModifierFlagShift) result |= shiftKey;
    if (flags & NSEventModifierFlagCommand) result |= cmdKey;
    return result;
}

static BOOL systemShortcut(UInt32 code, UInt32 modifiers) {
    CFArrayRef shortcuts = NULL;
    if (CopySymbolicHotKeys(&shortcuts) != noErr) return NO;
    for (NSDictionary *entry in CFBridgingRelease(shortcuts)) {
        if ([entry[(__bridge NSString *)kHISymbolicHotKeyEnabled] boolValue] &&
            [entry[(__bridge NSString *)kHISymbolicHotKeyCode] unsignedIntValue] == code &&
            [entry[(__bridge NSString *)kHISymbolicHotKeyModifiers] unsignedIntValue] == modifiers)
            return YES;
    }
    return NO;
}

static NSString *shortcutTitle(NSString *key, NSEventModifierFlags flags) {
    NSMutableString *title = [NSMutableString string];
    if (flags & NSEventModifierFlagControl) [title appendString:@"⌃"];
    if (flags & NSEventModifierFlagOption) [title appendString:@"⌥"];
    if (flags & NSEventModifierFlagShift) [title appendString:@"⇧"];
    if (flags & NSEventModifierFlagCommand) [title appendString:@"⌘"];
    NSDictionary *names = @{@" ": @"Space", @"\r": @"Return", @"\t": @"Tab", @"\x7f": @"Delete",
                            @"\uF700": @"↑", @"\uF701": @"↓", @"\uF702": @"←", @"\uF703": @"→"};
    NSString *name = names[key] ?: key.uppercaseString;
    unichar c = [key characterAtIndex:0];
    if (c >= NSF1FunctionKey && c <= NSF35FunctionKey)
        name = [NSString stringWithFormat:@"F%d", c - NSF1FunctionKey + 1];
    return [title stringByAppendingFormat:@" %@", name];
}

@interface ClipSettings ()
- (void)shortcutPressed;
@end

static OSStatus hotKeyPressed(EventHandlerCallRef next, EventRef event, void *context) {
    (void)next;
    EventHotKeyID key;
    if (GetEventParameter(event, kEventParamDirectObject, typeEventHotKeyID, NULL,
                          sizeof(key), NULL, &key) != noErr || key.signature != 'Clip')
        return eventNotHandledErr;
    [(__bridge ClipSettings *)context shortcutPressed];
    return noErr;
}

@implementation ClipSettings {
    uint64_t _history;
    NSMenuItem *_showItem;
    NSButton *_recorder;
    NSButton *_reset;
    NSTextField *_hint;
    NSPopUpButton *_sizes;
    BOOL _recording;
    EventHotKeyRef _hotKey;
    EventHandlerRef _handler;
    UInt32 _code;
    NSEventModifierFlags _flags;
    NSString *_key;
}

- (instancetype)initWithShowItem:(NSMenuItem *)item history:(uint64_t)history {
    self = [super initWithContentRect:NSMakeRect(0, 0, 400, 200)
                           styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable
                             backing:NSBackingStoreBuffered defer:NO];
    if (!self) return nil;
    _history = history;
    _showItem = item;
    self.title = @"Clip Settings";
    self.releasedWhenClosed = NO;
    self.collectionBehavior = NSWindowCollectionBehaviorMoveToActiveSpace;
    [self center];

    [self addLabel:@"Keyboard shortcut" y:154];
    _recorder = [NSButton buttonWithTitle:@"" target:self action:@selector(toggleRecording:)];
    _recorder.frame = NSMakeRect(200, 148, 140, 32);
    _recorder.accessibilityLabel = @"Change keyboard shortcut";
    [self.contentView addSubview:_recorder];
    _reset = [NSButton buttonWithImage:[NSImage imageWithSystemSymbolName:@"arrow.counterclockwise"
                                            accessibilityDescription:@"Restore Option–Space"]
                                target:self action:@selector(restoreDefault:)];
    _reset.frame = NSMakeRect(344, 148, 36, 32);
    _reset.toolTip = @"Restore Option–Space";
    [self.contentView addSubview:_reset];
    _hint = [self addLabel:@"" y:120];
    _hint.font = [NSFont systemFontOfSize:12];

    [self addLabel:@"History size" y:83];
    _sizes = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(200, 77, 180, 32) pullsDown:NO];
    _sizes.accessibilityLabel = @"History size";
    for (NSNumber *n in @[@5, @25, @50]) {
        [_sizes addItemWithTitle:[NSString stringWithFormat:@"%@ items", n]];
        _sizes.lastItem.tag = n.integerValue;
    }
    _sizes.target = self;
    _sizes.action = @selector(changeHistorySize:);
    [self.contentView addSubview:_sizes];
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if (![_sizes selectItemWithTag:[defaults integerForKey:HistoryKey]]) [_sizes selectItemWithTag:25];
    clip_set_limit(_history, _sizes.selectedTag);

    NSBox *rule = [[NSBox alloc] initWithFrame:NSMakeRect(22, 60, 356, 1)];
    rule.boxType = NSBoxSeparator;
    [self.contentView addSubview:rule];
    NSString *version = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"0.1.0";
    NSTextField *label = [self addLabel:[@"Version " stringByAppendingString:version] y:20];
    label.textColor = NSColor.secondaryLabelColor;
    label.font = [NSFont systemFontOfSize:12];
    NSButton *done = [NSButton buttonWithTitle:@"Done" target:self action:@selector(performClose:)];
    done.frame = NSMakeRect(298, 14, 82, 32);
    done.keyEquivalent = @"\r";
    [self.contentView addSubview:done];

    NSDictionary *saved = [defaults dictionaryForKey:ShortcutKey];
    if (![saved[@"key"] isKindOfClass:NSString.class] || [saved[@"key"] length] != 1 ||
        ![saved[@"code"] isKindOfClass:NSNumber.class] || ![saved[@"flags"] isKindOfClass:NSNumber.class] ||
        !([saved[@"flags"] unsignedIntegerValue] & (ShortcutModifiers & ~NSEventModifierFlagShift)))
        saved = nil;
    _key = saved ? saved[@"key"] : @" ";
    _code = saved ? [saved[@"code"] unsignedIntValue] : kVK_Space;
    _flags = saved ? [saved[@"flags"] unsignedIntegerValue] : NSEventModifierFlagOption;
    EventTypeSpec pressed = {kEventClassKeyboard, kEventHotKeyPressed};
    InstallEventHandler(GetApplicationEventTarget(), hotKeyPressed, 1, &pressed, (__bridge void *)self, &_handler);
    [self applyKey:_key code:_code flags:_flags];
    return self;
}

- (NSTextField *)addLabel:(NSString *)title y:(CGFloat)y {
    NSTextField *label = [NSTextField labelWithString:title];
    label.frame = NSMakeRect(22, y, 356, 20);
    [self.contentView addSubview:label];
    return label;
}

- (void)changeHistorySize:(id)sender {
    [self finishRecording];
    [NSUserDefaults.standardUserDefaults setInteger:_sizes.selectedTag forKey:HistoryKey];
    clip_set_limit(_history, _sizes.selectedTag);
}

- (void)finishRecording {
    _recording = NO;
    _recorder.title = shortcutTitle(_key, _flags);
    _reset.enabled = !_hotKey || _code != kVK_Space || _flags != NSEventModifierFlagOption;
    _hint.textColor = _hotKey ? NSColor.secondaryLabelColor : NSColor.systemRedColor;
    _hint.stringValue = _hotKey ? @"Click the shortcut to change it." : @"Shortcut unavailable. Click to choose another.";
}

- (void)toggleRecording:(id)sender {
    if (_recording) {
        [self finishRecording];
        return;
    }
    _recording = YES;
    _recorder.title = @"Press keys…";
    _hint.textColor = NSColor.secondaryLabelColor;
    _hint.stringValue = @"Use ⌃, ⌥ or ⌘ with a key. Press Esc to cancel.";
}

- (void)restoreDefault:(id)sender {
    [self applyKey:@" " code:kVK_Space flags:NSEventModifierFlagOption];
}

- (void)applyKey:(NSString *)key code:(UInt32)code flags:(NSEventModifierFlags)flags {
    if (_hotKey && code == _code && flags == _flags) {
        [self finishRecording];
        return;
    }
    // Keep the current binding until the replacement has been accepted.
    EventHotKeyRef replacement = NULL;
    UInt32 modifiers = carbonModifiers(flags);
    EventHotKeyID identifier = {'Clip', 1};
    if (!_handler || systemShortcut(code, modifiers) ||
        RegisterEventHotKey(code, modifiers, identifier, GetApplicationEventTarget(),
                            kEventHotKeyExclusive, &replacement) != noErr) {
        [self finishRecording];
        _hint.textColor = NSColor.systemRedColor;
        _hint.stringValue = [NSString stringWithFormat:@"%@ is unavailable. Try another shortcut.", shortcutTitle(key, flags)];
        if (!_hotKey) _showItem.subtitle = @"Shortcut unavailable — open Settings to change it";
        return;
    }
    if (_hotKey) UnregisterEventHotKey(_hotKey);
    _hotKey = replacement;
    _code = code;
    _flags = flags;
    _key = key;
    _showItem.subtitle = nil;
    _showItem.keyEquivalent = key;
    _showItem.keyEquivalentModifierMask = flags;
    [NSUserDefaults.standardUserDefaults setObject:@{@"key": key, @"code": @(code), @"flags": @(flags)}
                                           forKey:ShortcutKey];
    [self finishRecording];
}

- (void)shortcutPressed {
    if (_recording) [self finishRecording];
    else [NSApp sendAction:_showItem.action to:_showItem.target from:self];
}

// Capture only key presses delivered to this window while the recorder is active.
- (void)sendEvent:(NSEvent *)event {
    if (!_recording || event.type != NSEventTypeKeyDown) {
        [super sendEvent:event];
        return;
    }
    if (event.isARepeat) return;
    if (event.keyCode == kVK_Escape) {
        [self finishRecording];
        return;
    }
    NSEventModifierFlags flags = event.modifierFlags & ShortcutModifiers;
    NSString *key = [event charactersByApplyingModifiers:0].lowercaseString;
    if (!(flags & ~NSEventModifierFlagShift) || key.length != 1) {
        _hint.stringValue = @"Include Control, Option or Command. Esc cancels.";
        return;
    }
    if (flags == NSEventModifierFlagCommand && [@"acvxzqw,12345" containsString:key]) {
        _hint.stringValue = @"That shortcut is reserved. Try adding Shift or Option.";
        return;
    }
    [self applyKey:key code:event.keyCode flags:flags];
}

- (void)resignKeyWindow {
    [self finishRecording];
    [super resignKeyWindow];
}

- (void)close {
    [self finishRecording];
    [super close];
}

- (void)cancelOperation:(id)sender {
    if (_recording) [self finishRecording];
    else [self performClose:sender];
}

- (void)invalidateShortcut {
    if (_hotKey) UnregisterEventHotKey(_hotKey);
    if (_handler) RemoveEventHandler(_handler);
    _hotKey = NULL;
    _handler = NULL;
}
@end
