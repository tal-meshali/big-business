// BBPhotoPicker: the iOS Photos picker (PHPickerViewController) for Godot.
//
// GDScript: Engine.get_singleton("BBPhotoPicker").pick(max_side)
// then the signal picked(path) with a PNG or JPEG in the app's temporary
// folder (scaled so its long side is at most max_side, in sRGB), failed(reason),
// or cancelled(). PHPicker runs outside the app, so it needs no Photos
// permission prompt.
//
// Built by tools/ios-photo-picker.sh on a Mac; see ios/photo_picker/README.md.

#import <ImageIO/ImageIO.h>
#import <PhotosUI/PhotosUI.h>
#import <UIKit/UIKit.h>

#include <gdextension_interface.h>
#include <godot_cpp/classes/engine.hpp>
#include <godot_cpp/classes/object.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/godot.hpp>

using namespace godot;

class BBPhotoPicker;

@interface BBPhotoPickerDelegate : NSObject <PHPickerViewControllerDelegate, UIAdaptivePresentationControllerDelegate>
@property(nonatomic, assign) BBPhotoPicker *owner;
@property(nonatomic, assign) NSInteger maxSide;
@end

class BBPhotoPicker : public Object {
	GDCLASS(BBPhotoPicker, Object);

	BBPhotoPickerDelegate *delegate = nil;

protected:
	static void _bind_methods() {
		ClassDB::bind_method(D_METHOD("pick", "max_side"), &BBPhotoPicker::pick);
		ADD_SIGNAL(MethodInfo("picked", PropertyInfo(Variant::STRING, "path")));
		ADD_SIGNAL(MethodInfo("failed", PropertyInfo(Variant::STRING, "reason")));
		ADD_SIGNAL(MethodInfo("cancelled"));
	}

public:
	~BBPhotoPicker() {
		if (delegate != nil) {
			delegate.owner = nullptr;
		}
	}

	// Called on the main thread by the delegate.
	void send_picked(NSString *path) {
		call_deferred("emit_signal", "picked", String::utf8(path.UTF8String));
	}
	void send_failed(NSString *reason) {
		call_deferred("emit_signal", "failed", String::utf8(reason.UTF8String));
	}
	void send_cancelled() {
		call_deferred("emit_signal", "cancelled");
	}

	void pick(int max_side) {
		if (@available(iOS 14, *)) {
			if (delegate == nil) {
				delegate = [BBPhotoPickerDelegate new];
				delegate.owner = this;
			}
			delegate.maxSide = max_side > 0 ? max_side : 2048;
			PHPickerConfiguration *config = [[PHPickerConfiguration alloc] init];
			config.filter = [PHPickerFilter imagesFilter];
			config.selectionLimit = 1;
			PHPickerViewController *picker = [[PHPickerViewController alloc] initWithConfiguration:config];
			picker.delegate = delegate;
			// A swipe down closes the sheet without didFinishPicking on some iOS versions.
			picker.presentationController.delegate = delegate;
			UIViewController *top = top_controller();
			if (top == nil) {
				send_failed(@"no window");
				return;
			}
			if ([top isKindOfClass:[PHPickerViewController class]]) {
				// A second quick tap while a picker is up or still closing:
				// answer, so the game does not wait for this one forever.
				send_cancelled();
				return;
			}
			[top presentViewController:picker animated:YES completion:nil];
		} else {
			send_failed(@"needs iOS 14");
		}
	}

	static UIViewController *top_controller() {
		UIWindow *window = nil;
		for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
			if (![scene isKindOfClass:[UIWindowScene class]]) {
				continue;
			}
			for (UIWindow *w in ((UIWindowScene *)scene).windows) {
				if (w.isKeyWindow) {
					window = w;
				}
			}
		}
		UIViewController *top = window.rootViewController;
		while (top.presentedViewController != nil) {
			top = top.presentedViewController;
		}
		return top;
	}
};

@implementation BBPhotoPickerDelegate

- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
	[picker dismissViewControllerAnimated:YES completion:nil];
	if (results.count == 0) {
		if (self.owner != nullptr) {
			self.owner->send_cancelled();
		}
		return;
	}
	NSItemProvider *provider = results.firstObject.itemProvider;
	if (![provider hasItemConformingToTypeIdentifier:@"public.image"]) {
		[self fail:@"not a picture"];
		return;
	}
	NSInteger maxSide = self.maxSide;
	// WHY the file, not a UIImage: a UIImage of a 48 MP photo takes ~190 MB.
	// ImageIO reads only a thumbnail of the size we need (HEIC included).
	[provider loadFileRepresentationForTypeIdentifier:@"public.image"
									completionHandler:^(NSURL *url, NSError *error) {
										// A background thread, and `url` is gone after this block:
										// write our copy here, signal on the main thread.
										NSString *path = url != nil ? [BBPhotoPickerDelegate write:url maxSide:maxSide] : nil;
										NSString *reason = error != nil ? error.localizedDescription : @"could not read the picture";
										dispatch_async(dispatch_get_main_queue(), ^{
											if (path != nil) {
												if (self.owner != nullptr) {
													self.owner->send_picked(path);
												}
											} else {
												[self fail:reason];
											}
										});
									}];
}

- (void)presentationControllerDidDismiss:(UIPresentationController *)presentationController {
	if (self.owner != nullptr) {
		self.owner->send_cancelled();
	}
}

- (void)fail:(NSString *)reason {
	if (self.owner != nullptr) {
		self.owner->send_failed(reason);
	}
}

// Reads the picture at `url` upright (photos carry a rotation flag), at
// most maxSide on its long side, redraws it in plain 8-bit sRGB (Godot
// ignores colour profiles, so a Display P3 photo would look off), and saves
// it: PNG when it has see-through parts (a logo), else JPEG (a photo).
// Returns the file path, or nil.
+ (NSString *)write:(NSURL *)url maxSide:(NSInteger)maxSide {
	CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
	if (source == NULL) {
		return nil;
	}
	NSDictionary *options = @{
		(id)kCGImageSourceCreateThumbnailFromImageAlways : @YES,
		(id)kCGImageSourceCreateThumbnailWithTransform : @YES,
		(id)kCGImageSourceThumbnailMaxPixelSize : @(maxSide),
		(id)kCGImageSourceShouldCacheImmediately : @YES,
	};
	CGImageRef thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
	CFRelease(source);
	if (thumb == NULL) {
		return nil;
	}
	size_t width = CGImageGetWidth(thumb);
	size_t height = CGImageGetHeight(thumb);
	CGImageAlphaInfo alpha = CGImageGetAlphaInfo(thumb);
	BOOL hasAlpha = alpha == kCGImageAlphaFirst || alpha == kCGImageAlphaLast ||
			alpha == kCGImageAlphaPremultipliedFirst || alpha == kCGImageAlphaPremultipliedLast;
	CGColorSpaceRef srgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
	CGContextRef ctx = CGBitmapContextCreate(NULL, width, height, 8, 0, srgb,
			hasAlpha ? kCGImageAlphaPremultipliedLast : kCGImageAlphaNoneSkipLast);
	CGColorSpaceRelease(srgb);
	if (ctx == NULL) {
		CGImageRelease(thumb);
		return nil;
	}
	CGContextDrawImage(ctx, CGRectMake(0, 0, width, height), thumb);
	CGImageRelease(thumb);
	CGImageRef flat = CGBitmapContextCreateImage(ctx);
	CGContextRelease(ctx);
	if (flat == NULL) {
		return nil;
	}
	UIImage *image = [UIImage imageWithCGImage:flat];
	CGImageRelease(flat);
	NSData *data = hasAlpha ? UIImagePNGRepresentation(image) : UIImageJPEGRepresentation(image, 0.9);
	if (data == nil) {
		return nil;
	}
	NSString *name = [NSString stringWithFormat:@"bb_pick_%@.%@", NSUUID.UUID.UUIDString, hasAlpha ? @"png" : @"jpg"];
	NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:name];
	return [data writeToFile:path atomically:YES] ? path : nil;
}

@end

void register_bottom_controls();
void unregister_bottom_controls();

static BBPhotoPicker *singleton = nullptr;

static void initialize_module(ModuleInitializationLevel level) {
	if (level != MODULE_INITIALIZATION_LEVEL_SCENE) {
		return;
	}
	register_bottom_controls();
	GDREGISTER_CLASS(BBPhotoPicker);
	singleton = memnew(BBPhotoPicker);
	Engine::get_singleton()->register_singleton("BBPhotoPicker", singleton);
}

static void uninitialize_module(ModuleInitializationLevel level) {
	if (level != MODULE_INITIALIZATION_LEVEL_SCENE || singleton == nullptr) {
		return;
	}
	unregister_bottom_controls();
	Engine::get_singleton()->unregister_singleton("BBPhotoPicker");
	memdelete(singleton);
	singleton = nullptr;
}

extern "C" {
GDExtensionBool GDE_EXPORT bb_photo_picker_init(GDExtensionInterfaceGetProcAddress get_proc_address,
		GDExtensionClassLibraryPtr library, GDExtensionInitialization *initialization) {
	GDExtensionBinding::InitObject init(get_proc_address, library, initialization);
	init.register_initializer(initialize_module);
	init.register_terminator(uninitialize_module);
	init.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
	return init.init();
}
}
