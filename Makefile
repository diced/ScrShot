NAME=ScrShot
APP_NAME=$(NAME).app
BIN_NAME=$(NAME)
BUILD_DIR=.build/release
SDK_PATH=$(shell xcrun --show-sdk-path --sdk macos)
ARCH=$(shell uname -m)
TARGET=$(ARCH)-apple-macos14.0

all: clean gen_icon build sign

gen_icon:
	@echo "Generating white AppIcon.icns..."
	@echo 'import AppKit; let config = NSImage.SymbolConfiguration(pointSize: 512, weight: .regular).applying(.init(paletteColors: [.white])); if let image = NSImage(systemSymbolName: "camera.viewfinder", accessibilityDescription: nil)?.withSymbolConfiguration(config) { let tiffData = image.tiffRepresentation; let bitmapImage = NSBitmapImageRep(data: tiffData!); let pngData = bitmapImage?.representation(using: .png, properties: [:]); try? pngData?.write(to: URL(fileURLWithPath: "master.png")) }' > render.swift
	swift render.swift
	mkdir -p ScrShot.iconset
	sips -z 16 16     master.png --out ScrShot.iconset/icon_16x16.png
	sips -z 32 32     master.png --out ScrShot.iconset/icon_16x16@2x.png
	sips -z 32 32     master.png --out ScrShot.iconset/icon_32x32.png
	sips -z 64 64     master.png --out ScrShot.iconset/icon_32x32@2x.png
	sips -z 128 128   master.png --out ScrShot.iconset/icon_128x128.png
	sips -z 256 256   master.png --out ScrShot.iconset/icon_128x128@2x.png
	sips -z 256 256   master.png --out ScrShot.iconset/icon_256x256.png
	sips -z 512 512   master.png --out ScrShot.iconset/icon_256x256@2x.png
	sips -z 512 512   master.png --out ScrShot.iconset/icon_512x512.png
	sips -z 1024 1024 master.png --out ScrShot.iconset/icon_512x512@2x.png
	iconutil -c icns ScrShot.iconset -o AppIcon.icns
	rm -rf ScrShot.iconset master.png render.swift

build:
	@echo "Compiling $(NAME)..."
	swift build -c release
	mkdir -p $(APP_NAME)/Contents/MacOS
	mkdir -p $(APP_NAME)/Contents/Resources
	cp $(BUILD_DIR)/$(BIN_NAME) $(APP_NAME)/Contents/MacOS/$(NAME)
	cp AppIcon.icns $(APP_NAME)/Contents/Resources/
	cp Info.plist $(APP_NAME)/Contents/

sign:
	codesign --force --options runtime --entitlements entitlements.plist --sign - $(APP_NAME)

clean:
	rm -rf $(APP_NAME) $(BIN_NAME) AppIcon.icns
