#import <AppKit/AppKit.h>

// Exports from src/main.blood. Strings cross the boundary as UTF-8 byte slices.
bool clip_record(uint64_t history, const void *bytes, size_t length);
bool clip_record_image(uint64_t history, const void *data, size_t length,
                       const void *thumbnail, size_t thumbnailLength, uint64_t width, uint64_t height);
void clip_set_limit(uint64_t history, uint64_t limit);
void clip_clear(uint64_t history);
void clip_search(uint64_t history, uintptr_t panel, const void *bytes, size_t length);
bool clip_choose(uint64_t history, uintptr_t board, uint64_t index);

bool clip_capture(NSPasteboard *board, NSInteger change, uint64_t history);

@interface ClipSettings : NSWindow
- (instancetype)initWithShowItem:(NSMenuItem *)item history:(uint64_t)history;
- (void)invalidateShortcut;
@end

@interface ClipPicker : NSPanel <NSTextFieldDelegate>
@property (nonatomic) uint64_t history;
@property (nonatomic) void (^onChoose)(NSUInteger index);
@property (nonatomic, copy) NSString *emptyMessage;
- (void)show;
- (void)refresh;
@end
