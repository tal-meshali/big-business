#import <UIKit/UIKit.h>
#include <godot_cpp/classes/engine.hpp>
#include <godot_cpp/classes/object.hpp>
#include <godot_cpp/core/class_db.hpp>

using namespace godot;

// The phone's own light tick, for a finger passing from tab to tab. Godot's
// vibrate_handheld() is a buzz, far too much for that.
class BBHaptics : public Object {
	GDCLASS(BBHaptics, Object)
	UISelectionFeedbackGenerator *generator = nil;

protected:
	static void _bind_methods() { ClassDB::bind_method(D_METHOD("tick"), &BBHaptics::tick); }

public:
	void tick() {
		if (!NSThread.isMainThread) return;
		if (!generator) generator = [UISelectionFeedbackGenerator new];
		[generator selectionChanged];
		[generator prepare];
	}
};

static BBHaptics *haptics = nullptr;
void register_haptics() {
	GDREGISTER_CLASS(BBHaptics);
	haptics = memnew(BBHaptics);
	Engine::get_singleton()->register_singleton("BBHaptics", haptics);
}
void unregister_haptics() {
	Engine::get_singleton()->unregister_singleton("BBHaptics");
	memdelete(haptics);
	haptics = nullptr;
}
