#import "clip.h"

static const CGFloat Width = 580, Header = 64, RowHeight = 42, Inset = 8;

@interface ClipContent : NSView
@end
@implementation ClipContent
- (BOOL)isFlipped { return YES; }
@end

// Draw a single-line button so the whole row is clickable without taking
// focus away from the field editor.
@interface ClipRow : NSButton
@property (nonatomic) NSString *shortcut;
@end

@implementation ClipRow
- (void)drawRect:(NSRect)dirty {
    BOOL selected = self.state == NSControlStateValueOn || self.highlighted;
    NSColor *secondary = selected ? NSColor.alternateSelectedControlTextColor : NSColor.secondaryLabelColor;
    NSColor *primary = selected ? secondary : NSColor.labelColor;
    if (selected) {
        [NSColor.selectedContentBackgroundColor setFill];
        [[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds, 0, 1)
                                         xRadius:8 yRadius:8] fill];
    }
    NSImage *icon = self.image;
    if (icon.isTemplate) {
        icon = [icon imageWithSymbolConfiguration:
            [NSImageSymbolConfiguration configurationWithHierarchicalColor:secondary]];
    }
    NSSize size = icon.size;
    if (!self.image.isTemplate && size.width && size.height) {
        CGFloat scale = 30 / MAX(size.width, size.height);
        size = NSMakeSize(size.width * scale, size.height * scale);
    }
    NSRect rect = NSMakeRect(round(23 - size.width / 2), round((RowHeight - size.height) / 2),
                             size.width, size.height);
    [icon drawInRect:rect fromRect:NSZeroRect operation:NSCompositingOperationSourceOver
            fraction:1 respectFlipped:YES hints:nil];
    NSMutableParagraphStyle *style = [NSMutableParagraphStyle new];
    style.lineBreakMode = NSLineBreakByTruncatingTail;
    [self.title drawInRect:NSMakeRect(44, 11, NSWidth(self.bounds) - 132, 21)
            withAttributes:@{NSFontAttributeName: [NSFont systemFontOfSize:15],
                             NSForegroundColorAttributeName: primary, NSParagraphStyleAttributeName: style}];
    NSString *hint = selected ? @"Copy  ↩" : self.shortcut;
    NSDictionary *attrs = @{NSFontAttributeName: [NSFont systemFontOfSize:13 weight:NSFontWeightMedium],
                            NSForegroundColorAttributeName: secondary};
    [hint drawAtPoint:NSMakePoint(NSWidth(self.bounds) - 14 - [hint sizeWithAttributes:attrs].width, 13)
       withAttributes:attrs];
}
@end

@implementation ClipPicker {
    NSTextField *_query;
    NSTextField *_empty;
    NSMutableArray<ClipRow *> *_rows;
    NSInteger _selected;
}

- (instancetype)init {
    self = [super initWithContentRect:NSMakeRect(0, 0, Width, Header + 2 * Inset + RowHeight)
                           styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel
                             backing:NSBackingStoreBuffered defer:NO];
    if (!self) return nil;
    self.title = @"Clip";
    self.level = NSFloatingWindowLevel;
    self.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary;
    self.hidesOnDeactivate = NO;
    self.opaque = NO;
    self.backgroundColor = NSColor.clearColor;
    self.hasShadow = YES;
    self.releasedWhenClosed = NO;
    self.contentView = [[ClipContent alloc] initWithFrame:self.contentView.bounds];
    NSView *body = self.contentView;
    body.wantsLayer = YES;
    body.layer.cornerRadius = 16;
    body.layer.masksToBounds = YES;
    NSBox *background = [[NSBox alloc] initWithFrame:body.bounds];
    background.boxType = NSBoxCustom;
    background.borderWidth = 0;
    background.fillColor = NSColor.windowBackgroundColor;
    background.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [body addSubview:background];

    NSImageView *glass = [NSImageView imageViewWithImage:
        [NSImage imageWithSystemSymbolName:@"magnifyingglass" accessibilityDescription:nil]];
    glass.frame = NSMakeRect(20, 20, 24, 24);
    glass.imageScaling = NSImageScaleProportionallyUpOrDown;
    glass.contentTintColor = NSColor.secondaryLabelColor;
    [body addSubview:glass];
    _query = [[NSTextField alloc] initWithFrame:NSMakeRect(54, 17, Width - 74, 31)];
    _query.placeholderString = @"Search clipboard";
    _query.accessibilityLabel = @"Search clipboard";
    _query.font = [NSFont systemFontOfSize:24];
    _query.bordered = NO;
    _query.drawsBackground = NO;
    _query.usesSingleLineMode = YES;
    _query.focusRingType = NSFocusRingTypeNone;
    _query.delegate = self;
    [body addSubview:_query];
    NSBox *rule = [[NSBox alloc] initWithFrame:NSMakeRect(0, Header - 1, Width, 1)];
    rule.boxType = NSBoxSeparator;
    [body addSubview:rule];
    _empty = [NSTextField labelWithString:@""];
    _empty.frame = NSMakeRect(20, Header + 18, Width - 40, 22);
    _empty.textColor = NSColor.secondaryLabelColor;
    _empty.font = [NSFont systemFontOfSize:15];
    [body addSubview:_empty];
    _rows = [NSMutableArray new];
    return self;
}

- (BOOL)canBecomeKeyWindow { return YES; }

- (void)resignKeyWindow {
    [super resignKeyWindow];
    if (self.visible) [self orderOut:nil];
}

- (void)orderOut:(id)sender {
    [super orderOut:sender];
    _query.stringValue = @"";
    [self removeRows];
}

- (void)show {
    NSScreen *screen = NSScreen.mainScreen;
    for (NSScreen *candidate in NSScreen.screens)
        if (NSPointInRect(NSEvent.mouseLocation, candidate.frame)) screen = candidate;
    NSRect area = screen.visibleFrame;
    [self refresh];
    [self setFrameTopLeftPoint:NSMakePoint(round(NSMidX(area) - Width / 2),
                                          round(NSMaxY(area) - area.size.height * 0.26))];
    [self makeKeyAndOrderFront:nil];
    [self makeFirstResponder:_query];
}

- (void)removeRows {
    for (ClipRow *row in _rows) [row removeFromSuperview];
    [_rows removeAllObjects];
}

- (void)addRow:(NSUInteger)index preview:(NSString *)preview image:(NSImage *)image {
    ClipRow *row = [ClipRow buttonWithTitle:preview target:self action:@selector(chooseRow:)];
    row.frame = NSMakeRect(Inset, Header + Inset + RowHeight * _rows.count, Width - 2 * Inset, RowHeight);
    row.tag = index;
    row.bordered = NO;
    row.refusesFirstResponder = YES;
    row.shortcut = [NSString stringWithFormat:@"⌘%lu", _rows.count + 1];
    row.image = image;
    row.accessibilityLabel = preview;
    [self.contentView addSubview:row];
    [_rows addObject:row];
}

- (void)refresh {
    [self removeRows];
    NSData *query = [_query.stringValue dataUsingEncoding:NSUTF8StringEncoding];
    clip_search(self.history, (uintptr_t)(__bridge void *)self, query.bytes, query.length);
    _empty.hidden = _rows.count > 0;
    _empty.stringValue = query.length ? @"No matching clips." : self.emptyMessage;
    NSRect frame = self.frame;
    CGFloat height = Header + Inset * 2 + RowHeight * MAX(1, _rows.count);
    frame.origin.y = NSMaxY(frame) - height;
    frame.size.height = height;
    [self setFrame:frame display:YES];
    [self selectRow:0];
}

- (void)selectRow:(NSInteger)index {
    if (!_rows.count) return;
    NSInteger count = _rows.count;
    _selected = (index + count) % count;
    for (NSInteger i = 0; i < count; i++)
        _rows[i].state = i == _selected ? NSControlStateValueOn : NSControlStateValueOff;
}

- (void)chooseRow:(ClipRow *)row {
    self.onChoose(row.tag);
}

- (void)controlTextDidChange:(NSNotification *)notification {
    [self refresh];
}

- (BOOL)control:(NSControl *)control textView:(NSTextView *)view doCommandBySelector:(SEL)command {
    if (command == @selector(moveUp:)) [self selectRow:_selected - 1];
    else if (command == @selector(moveDown:)) [self selectRow:_selected + 1];
    else if (command == @selector(cancelOperation:)) [self orderOut:nil];
    else if (command == @selector(insertNewline:)) {
        if (_rows.count) [self chooseRow:_rows[_selected]];
    } else return NO;
    return YES;
}

- (BOOL)performKeyEquivalent:(NSEvent *)event {
    // Ignore Caps Lock and the keypad flag.
    NSEventModifierFlags modifiers = NSEventModifierFlagControl | NSEventModifierFlagOption |
        NSEventModifierFlagShift | NSEventModifierFlagCommand;
    if ((event.modifierFlags & modifiers) == NSEventModifierFlagCommand) {
        NSString *key = event.charactersIgnoringModifiers.lowercaseString;
        NSInteger number = key.integerValue;
        if (number >= 1 && number <= (NSInteger)_rows.count) {
            [self chooseRow:_rows[number - 1]];
            return YES;
        }
        // A menu bar agent has no Edit menu to handle these key equivalents.
        NSDictionary *edit = @{@"a": @"selectAll:", @"x": @"cut:", @"c": @"copy:", @"v": @"paste:"};
        if (edit[key]) return [NSApp sendAction:NSSelectorFromString(edit[key]) to:_query.currentEditor from:self];
    }
    return [super performKeyEquivalent:event];
}
@end

void clip_add_row(uintptr_t panel, uint64_t index, const void *preview, size_t length,
                  const void *symbol, size_t symbolLength) {
    ClipPicker *picker = (__bridge ClipPicker *)(void *)panel;
    NSString *name = [[NSString alloc] initWithBytes:symbol length:symbolLength encoding:NSUTF8StringEncoding];
    [picker addRow:index
           preview:[[NSString alloc] initWithBytes:preview length:length encoding:NSUTF8StringEncoding]
             image:[NSImage imageWithSystemSymbolName:name accessibilityDescription:nil]];
}

void clip_add_image(uintptr_t panel, uint64_t index, const void *label, size_t length,
                    const void *thumbnail, size_t thumbnailLength) {
    ClipPicker *picker = (__bridge ClipPicker *)(void *)panel;
    NSData *png = [NSData dataWithBytes:thumbnail length:thumbnailLength];
    [picker addRow:index
           preview:[[NSString alloc] initWithBytes:label length:length encoding:NSUTF8StringEncoding]
             image:[[NSImage alloc] initWithData:png]];
}

void clip_add_color(uintptr_t panel, uint64_t index, const void *preview, size_t length, uint32_t rgba) {
    ClipPicker *picker = (__bridge ClipPicker *)(void *)panel;
    NSColor *color = [NSColor colorWithSRGBRed:(rgba >> 24) / 255.0
                                       green:((rgba >> 16) & 255) / 255.0
                                        blue:((rgba >> 8) & 255) / 255.0
                                       alpha:(rgba & 255) / 255.0];
    // Inset the swatch within the same 30-point canvas used for image previews.
    NSImage *swatch = [NSImage imageWithSize:NSMakeSize(30, 30) flipped:NO drawingHandler:^BOOL(NSRect bounds) {
        NSRect rect = NSInsetRect(bounds, 4, 4);
        NSBezierPath *path = [NSBezierPath bezierPathWithRoundedRect:rect xRadius:5 yRadius:5];
        [path addClip];
        if (color.alphaComponent < 1) {
            [NSColor.whiteColor setFill];
            NSRectFill(rect);
            [[NSColor colorWithWhite:0.72 alpha:1] setFill];
            for (int y = 0; y < 6; y++)
                for (int x = y % 2; x < 6; x += 2)
                    NSRectFill(NSMakeRect(rect.origin.x + x * 4, rect.origin.y + y * 4, 4, 4));
        }
        [color setFill];
        [path fill];
        [[NSColor.labelColor colorWithAlphaComponent:0.24] setStroke];
        [path stroke];
        return YES;
    }];
    [picker addRow:index
           preview:[[NSString alloc] initWithBytes:preview length:length encoding:NSUTF8StringEncoding]
             image:swatch];
}
