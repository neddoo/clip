APP := build/Clip.app
ICONSET := build/Clip.iconset
ICON := $(APP)/Contents/Resources/Clip.icns

.PHONY: app clip run

app: clip $(ICON)
	mkdir -p $(APP)/Contents/MacOS
	install -m 755 clip $(APP)/Contents/MacOS/Clip
	cp macos/Info.plist $(APP)/Contents/Info.plist
	codesign --force --sign - $(APP)

clip:
	blood build

$(ICON): macos/assets/Clip.png
	mkdir -p $(ICONSET) $(dir $@)
	@set -e; for size in 16 32 128 256 512; do \
		base=$(ICONSET)/icon_$${size}x$${size}; \
		sips -Z $$size $< --out $$base.png >/dev/null; \
		sips -Z $$((size * 2)) $< --out $$base@2x.png >/dev/null; \
	done
	iconutil -c icns -o $@ $(ICONSET)

run: app
	open $(APP)
