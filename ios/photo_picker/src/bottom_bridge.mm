#import "bottom_controls.h"
#include <godot_cpp/classes/engine.hpp>
#include <godot_cpp/classes/object.hpp>
#include <godot_cpp/core/class_db.hpp>

using namespace godot;

static NSString *text(Variant value) {
	return [NSString stringWithUTF8String:String(value).utf8().get_data()];
}

// Godot drives the iOS scene tree on the main thread. Do not call back
// into the tree from UIKit's touch handler. Consume taps on the next frame.
class BBBottomControls : public Object {
	GDCLASS(BBBottomControls, Object)
	NSMutableDictionary<NSNumber *, BBBottomRow *> *rows = [NSMutableDictionary dictionary];

protected:
	static void _bind_methods() {
		ClassDB::bind_method(D_METHOD("supports_rows"), &BBBottomControls::supports_rows);
		ClassDB::bind_method(D_METHOD("has_glass"), &BBBottomControls::has_glass);
		ClassDB::bind_method(D_METHOD("present", "owner", "frame", "dock", "items"), &BBBottomControls::present);
		ClassDB::bind_method(D_METHOD("take_press", "owner"), &BBBottomControls::take_press);
		ClassDB::bind_method(D_METHOD("dismiss", "owner"), &BBBottomControls::dismiss);
		ClassDB::bind_method(D_METHOD("set_haptics", "on"), &BBBottomControls::set_haptics);
		ClassDB::bind_method(D_METHOD("tick"), &BBBottomControls::tick);
	}

public:
	bool supports_rows() const { return true; }

	bool has_glass() const {
		if (@available(iOS 26.0, *)) return true;
		return false;
	}

	bool present(int64_t id, Rect2 frame, bool dock, Array items) {
		if (!NSThread.isMainThread) return false;
		UIView *host = nil;
		for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
			if (![scene isKindOfClass:UIWindowScene.class] || scene.activationState != UISceneActivationStateForegroundActive) continue;
			for (UIWindow *window in ((UIWindowScene *)scene).windows) {
				if (window.isKeyWindow) host = window.rootViewController.view;
			}
		}
		if (!host || CGRectIsEmpty(host.bounds)) return false;
		CGSize size = host.bounds.size;
		CGRect rect = CGRectMake(frame.position.x * size.width, frame.position.y * size.height,
			frame.size.x * size.width, frame.size.y * size.height);
		NSMutableArray *buttons = [NSMutableArray array];
		for (int i = 0; i < items.size(); ++i) {
			Dictionary item = items[i];
			[buttons addObject:@{@"title": text(item["title"]), @"symbol": text(item["symbol"]),
				@"badge": text(item["badge"]), @"enabled": @(bool(item["enabled"])),
				@"primary": @(bool(item["primary"])), @"index": @(int(item["index"])),
				@"x": @(double(item["x"])), @"width": @(double(item["width"]))}];
		}
		BBBottomRow *old = rows[@(id)];
		if (old && old.superview == host && [old updateFrame:rect items:buttons]) return true;
		BBBottomRow *row = [[BBBottomRow alloc] initWithFrame:rect dock:dock items:buttons];
		rows[@(id)] = row;
		[host addSubview:row];
		if (old) [old removeFromSuperview];
		else [row fadeIn];
		return true;
	}

	int take_press(int64_t id) {
		BBBottomRow *row = rows[@(id)];
		if (!row) return -1;
		int index = (int)row.pending;
		if (index >= 0) row.pending = -1;
		return index;
	}

	void dismiss(int64_t id) {
		[rows[@(id)] fadeOut];
		[rows removeObjectForKey:@(id)];
	}

	void set_haptics(bool on) { BBSetHaptics(on); }
	void tick() { BBSelectionTick(); }

	~BBBottomControls() { for (BBBottomRow *row in rows.allValues) [row removeFromSuperview]; }
};

static BBBottomControls *controls = nullptr;
void register_bottom_controls() {
	GDREGISTER_CLASS(BBBottomControls);
	controls = memnew(BBBottomControls);
	Engine::get_singleton()->register_singleton("BBBottomControls", controls);
}
void unregister_bottom_controls() {
	Engine::get_singleton()->unregister_singleton("BBBottomControls");
	memdelete(controls);
	controls = nullptr;
}
