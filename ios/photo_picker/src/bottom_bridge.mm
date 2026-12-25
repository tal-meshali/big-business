#import "bottom_controls.h"
#import "pick_menu.h"
#include <godot_cpp/classes/engine.hpp>
#include <godot_cpp/classes/object.hpp>
#include <godot_cpp/core/class_db.hpp>

using namespace godot;

static NSString *text(Variant value) {
	return [NSString stringWithUTF8String:String(value).utf8().get_data()];
}

static UIView *game_view() {
	UIView *host = nil;
	for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
		if (![scene isKindOfClass:UIWindowScene.class] || scene.activationState != UISceneActivationStateForegroundActive) continue;
		for (UIWindow *window in ((UIWindowScene *)scene).windows) {
			if (window.isKeyWindow) host = window.rootViewController.view;
		}
	}
	return host;
}

// Godot drives the iOS scene tree on the main thread. Do not call back
// into the tree from UIKit's touch handler. Consume taps on the next frame.
class BBBottomControls : public Object {
	GDCLASS(BBBottomControls, Object)
	NSMutableDictionary<NSNumber *, BBBottomRow *> *rows = [NSMutableDictionary dictionary];

protected:
	static void _bind_methods() {
		ClassDB::bind_method(D_METHOD("has_glass"), &BBBottomControls::has_glass);
		ClassDB::bind_method(D_METHOD("present", "owner", "frame", "items"), &BBBottomControls::present);
		ClassDB::bind_method(D_METHOD("take_press", "owner"), &BBBottomControls::take_press);
		ClassDB::bind_method(D_METHOD("hide", "owner"), &BBBottomControls::hide);
		ClassDB::bind_method(D_METHOD("dismiss", "owner"), &BBBottomControls::dismiss);
		ClassDB::bind_method(D_METHOD("set_haptics", "on"), &BBBottomControls::set_haptics);
		ClassDB::bind_method(D_METHOD("show_menu", "key", "titles", "picked"), &BBBottomControls::show_menu);
		ClassDB::bind_method(D_METHOD("take_menu"), &BBBottomControls::take_menu);
		ClassDB::bind_method(D_METHOD("close_menu"), &BBBottomControls::close_menu);
		ClassDB::bind_method(D_METHOD("tick"), &BBBottomControls::tick);
	}

public:
	bool has_glass() const {
		if (@available(iOS 26.0, *)) return true;
		return false;
	}

	bool present(int64_t id, Rect2 frame, Array items) {
		if (!NSThread.isMainThread) return false;
		UIView *host = game_view();
		if (!host || CGRectIsEmpty(host.bounds)) return false;
		CGSize size = host.bounds.size;
		CGRect rect = CGRectMake(frame.position.x * size.width, frame.position.y * size.height,
			frame.size.x * size.width, frame.size.y * size.height);
		NSMutableArray *buttons = [NSMutableArray array];
		for (int i = 0; i < items.size(); ++i) {
			Dictionary item = items[i];
			[buttons addObject:@{@"title": text(item["title"]), @"symbol": text(item["symbol"]),
				@"badge": text(item["badge"]), @"enabled": @(bool(item["enabled"])),
				@"index": @(int(item["index"]))}];
		}
		BBBottomRow *old = rows[@(id)];
		if (old && old.superview == host && [old updateFrame:rect items:buttons]) {
			if (old.away) [old fadeIn];
			return true;
		}
		BBBottomRow *row = [[BBBottomRow alloc] initWithFrame:rect items:buttons];
		rows[@(id)] = row;
		[host addSubview:row];
		BOOL shown = old && !old.away;
		[old removeFromSuperview];
		if (!shown) [row fadeIn];
		return true;
	}

	int take_press(int64_t id) {
		BBBottomRow *row = rows[@(id)];
		if (!row) return -1;
		int index = (int)row.pending;
		if (index >= 0) row.pending = -1;
		return index;
	}

	// Under a sheet: kept, and shown again by the next present().
	void hide(int64_t id) { [rows[@(id)] fadeOut]; }

	void dismiss(int64_t id) {
		[rows[@(id)] removeFromSuperview];
		[rows removeObjectForKey:@(id)];
	}

	// `key` as a share of the screen, like present()'s frame.
	bool show_menu(Rect2 key, PackedStringArray titles, int picked) {
		UIView *host = NSThread.isMainThread ? game_view() : nil;
		if (!host || CGRectIsEmpty(host.bounds)) return false;
		CGSize size = host.bounds.size;
		NSMutableArray<NSString *> *names = [NSMutableArray array];
		for (int i = 0; i < titles.size(); ++i) [names addObject:text(titles[i])];
		return BBShowPickMenu(host, CGRectMake(key.position.x * size.width, key.position.y * size.height,
			key.size.x * size.width, key.size.y * size.height), names, picked);
	}
	int take_menu() { return (int)BBTakePickMenu(); }
	void close_menu() { BBClosePickMenu(); }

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
