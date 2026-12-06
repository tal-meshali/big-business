// BBPhotoPicker: the iOS Photos picker (PHPickerViewController) for Godot.
//
// GDScript: Engine.get_singleton("BBPhotoPicker").pick(max_side)
// then the signal picked(path) with a PNG or JPEG in the app's temporary
// folder (scaled so its long side is at most max_side), or failed(reason).
// Nothing is sent when the player cancels. PHPicker runs outside the app,
// so it needs no Photos permission prompt.
//
// Built by tools/ios-photo-picker.sh on a Mac; see ios/photo_picker/README.md.

#import <PhotosUI/PhotosUI.h>
#import <UIKit/UIKit.h>

#include <gdextension_interface.h>
#include <godot_cpp/classes/engine.hpp>
#include <godot_cpp/classes/object.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/godot.hpp>

using namespace godot;

class BBPhotoPicker;

@interface BBPhotoPickerDelegate : NSObject <PHPickerViewControllerDelegate>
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
			UIViewController *top = top_controller();
			if (top == nil) {
				send_failed(@"no window");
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
		if (window == nil) {
			window = UIApplication.sharedApplication.windows.firstObject;
		}
		UIViewController *top = window.rootViewController;
		while (top.presentedViewController != nil) {
			top = top.presentedViewController;
		}
		return top;
	}
};

@implementation BBPhotoPickerDelegate

- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results API_AVAILABLE(ios(14)) {
	[picker dismissViewControllerAnimated:YES completion:nil];
	if (results.count == 0) {
		return; // Cancelled.
	}
	NSItemProvider *provider = results.firstObject.itemProvider;
	if (![provider canLoadObjectOfClass:[UIImage class]]) {
		[self fail:@"not a picture"];
		return;
	}
	NSInteger maxSide = self.maxSide;
	[provider loadObjectOfClass:[UIImage class]
			completionHandler:^(__kindof id<NSItemProviderReading> object, NSError *error) {
				// A background thread: write the file here, signal on the main thread.
				UIImage *image = [object isKindOfClass:[UIImage class]] ? (UIImage *)object : nil;
				NSString *path = image != nil ? [BBPhotoPickerDelegate write:image maxSide:maxSide] : nil;
				dispatch_async(dispatch_get_main_queue(), ^{
					if (path != nil) {
						if (self.owner != nullptr) {
							self.owner->send_picked(path);
						}
					} else {
						[self fail:error != nil ? error.localizedDescription : @"could not read the picture"];
					}
				});
			}];
}

- (void)fail:(NSString *)reason {
	if (self.owner != nullptr) {
		self.owner->send_failed(reason);
	}
}

// Draws the picture upright (photos carry a rotation flag), scaled to
// maxSide, and saves it: PNG when it has see-through parts (a logo), else
// JPEG (a photo). Returns the file path, or nil.
+ (NSString *)write:(UIImage *)image maxSide:(NSInteger)maxSide {
	CGSize size = image.size;
	CGFloat longSide = MAX(size.width, size.height);
	if (longSide <= 0) {
		return nil;
	}
	CGFloat f = MIN(1.0, (CGFloat)maxSide / longSide);
	CGSize target = CGSizeMake(MAX(1.0, round(size.width * f)), MAX(1.0, round(size.height * f)));
	CGImageAlphaInfo alpha = CGImageGetAlphaInfo(image.CGImage);
	BOOL hasAlpha = alpha == kCGImageAlphaFirst || alpha == kCGImageAlphaLast ||
			alpha == kCGImageAlphaPremultipliedFirst || alpha == kCGImageAlphaPremultipliedLast;
	UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
	format.scale = 1.0;
	format.opaque = !hasAlpha;
	UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:target format:format];
	NSData *data = nil;
	if (hasAlpha) {
		data = [renderer PNGDataWithActions:^(UIGraphicsImageRendererContext *ctx) {
			[image drawInRect:CGRectMake(0, 0, target.width, target.height)];
		}];
	} else {
		data = [renderer JPEGDataWithCompressionQuality:0.9
												actions:^(UIGraphicsImageRendererContext *ctx) {
													[image drawInRect:CGRectMake(0, 0, target.width, target.height)];
												}];
	}
	NSString *name = [NSString stringWithFormat:@"bb_pick_%@.%@", NSUUID.UUID.UUIDString, hasAlpha ? @"png" : @"jpg"];
	NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:name];
	return [data writeToFile:path atomically:YES] ? path : nil;
}

@end

static BBPhotoPicker *singleton = nullptr;

static void initialize_module(ModuleInitializationLevel level) {
	if (level != MODULE_INITIALIZATION_LEVEL_SCENE) {
		return;
	}
	GDREGISTER_CLASS(BBPhotoPicker);
	singleton = memnew(BBPhotoPicker);
	Engine::get_singleton()->register_singleton("BBPhotoPicker", singleton);
}

static void uninitialize_module(ModuleInitializationLevel level) {
	if (level != MODULE_INITIALIZATION_LEVEL_SCENE || singleton == nullptr) {
		return;
	}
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
