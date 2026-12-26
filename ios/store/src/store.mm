// BBStore: App Store purchases for Godot, through RevenueCat's SDK.
//
// GDScript side: client/scripts/net/purchases.gd. The Android plugin
// (android/store) has the same methods and signals. Every signal carries one
// JSON object, with what was asked about in "for". Built by tools/ios-store.sh on a Mac; see docs/store-setup.md.

#import <Foundation/Foundation.h>
#import <RevenueCat/RevenueCat.h>
#import <RevenueCat/RevenueCat-Swift.h>

#include <gdextension_interface.h>
#include <godot_cpp/classes/engine.hpp>
#include <godot_cpp/classes/object.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/godot.hpp>

using namespace godot;

static NSString *ns(const String &s) {
	return [NSString stringWithUTF8String:s.utf8().get_data()];
}

class BBStore : public Object {
	GDCLASS(BBStore, Object);

	// The products behind the prices on screen: Apple sells a product object,
	// not an id.
	NSMutableDictionary<NSString *, RCStoreProduct *> *products = [NSMutableDictionary new];

protected:
	static void _bind_methods() {
		ClassDB::bind_method(D_METHOD("start", "key", "user_id"), &BBStore::start);
		ClassDB::bind_method(D_METHOD("load_prices", "ids"), &BBStore::load_prices);
		ClassDB::bind_method(D_METHOD("buy", "product_id", "user_id"), &BBStore::buy);
		ClassDB::bind_method(D_METHOD("restore", "user_id"), &BBStore::restore);
		ADD_SIGNAL(MethodInfo("started", PropertyInfo(Variant::STRING, "json")));
		ADD_SIGNAL(MethodInfo("prices", PropertyInfo(Variant::STRING, "json")));
		ADD_SIGNAL(MethodInfo("bought", PropertyInfo(Variant::STRING, "json")));
		ADD_SIGNAL(MethodInfo("restored", PropertyInfo(Variant::STRING, "json")));
	}

public:
	// RevenueCat answers on the main thread, where the game runs too; the
	// signal is deferred so the game hears it between two frames.
	void send(const char *signal, NSDictionary *body) {
		NSData *data = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];
		NSString *json = data != nil ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : @"{}";
		call_deferred("emit_signal", signal, String::utf8(json.UTF8String));
	}

	void send_started(NSString *user, NSError *error) {
		send("started", @{@"for" : user, @"ok" : @(error == nil), @"error" : error.localizedDescription ?: @""});
	}

	void send_bought(NSString *product, NSString *result, NSError *error) {
		send("bought", @{@"for" : product, @"result" : result, @"error" : error.localizedDescription ?: @""});
	}

	// The first call sets the SDK up; later ones switch the player.
	void start(const String &key, const String &user_id) {
		NSString *user = ns(user_id);
		if (!RCPurchases.isConfigured) {
			[RCPurchases configureWithAPIKey:ns(key) appUserID:user];
			send_started(user, nil);
			return;
		}
		[RCPurchases.sharedPurchases logIn:user
				completion:^(RCCustomerInfo *info, BOOL created, NSError *error) {
					send_started(user, error);
				}];
	}

	void load_prices(const String &ids) {
		NSString *asked = ns(ids);
		if (!RCPurchases.isConfigured) {
			send("prices", @{@"for" : asked, @"prices" : @{}});
			return;
		}
		NSArray<NSString *> *list = [asked componentsSeparatedByString:@","];
		[RCPurchases.sharedPurchases getProductsWithIdentifiers:list
				completion:^(NSArray<RCStoreProduct *> *found) {
					NSMutableDictionary *prices = [NSMutableDictionary new];
					for (RCStoreProduct *p in found) {
						products[p.productIdentifier] = p;
						prices[p.productIdentifier] = p.localizedPriceString;
					}
					send("prices", @{@"for" : asked, @"prices" : prices});
				}];
	}

	// WHY: a sign-in the game gave up on may still have gone through since,
	// and a payment must not go to another player.
	bool holds(const String &user_id) {
		return RCPurchases.isConfigured && [RCPurchases.sharedPurchases.appUserID isEqualToString:ns(user_id)];
	}

	void buy(const String &product_id, const String &user_id) {
		NSString *asked = ns(product_id);
		RCStoreProduct *product = products[asked];
		if (!holds(user_id)) {
			send("bought", @{@"for" : asked, @"result" : @"failed", @"error" : @"wrong player"});
			return;
		}
		if (product == nil) {
			send("bought", @{@"for" : asked, @"result" : @"failed", @"error" : @"no such product"});
			return;
		}
		[RCPurchases.sharedPurchases purchaseProduct:product
				withCompletion:^(RCStoreTransaction *sale, RCCustomerInfo *info, NSError *error, BOOL cancelled) {
					if (cancelled) {
						send_bought(asked, @"cancelled", nil);
					} else if (error == nil) {
						send_bought(asked, @"bought", nil);
					} else if (error.code == RCPaymentPendingError) {
						send_bought(asked, @"pending", error);
					} else {
						send_bought(asked, @"failed", error);
					}
				}];
	}

	void restore(const String &user_id) {
		if (!holds(user_id)) {
			send("restored", @{@"ok" : @NO, @"error" : @"wrong player"});
			return;
		}
		[RCPurchases.sharedPurchases restorePurchasesWithCompletion:^(RCCustomerInfo *info, NSError *error) {
			send("restored", @{@"ok" : @(error == nil), @"error" : error.localizedDescription ?: @""});
		}];
	}
};

static BBStore *singleton = nullptr;

static void initialize_module(ModuleInitializationLevel level) {
	if (level != MODULE_INITIALIZATION_LEVEL_SCENE) {
		return;
	}
	GDREGISTER_CLASS(BBStore);
	singleton = memnew(BBStore);
	Engine::get_singleton()->register_singleton("BBStore", singleton);
}

static void uninitialize_module(ModuleInitializationLevel level) {
	if (level != MODULE_INITIALIZATION_LEVEL_SCENE || singleton == nullptr) {
		return;
	}
	Engine::get_singleton()->unregister_singleton("BBStore");
	memdelete(singleton);
	singleton = nullptr;
}

extern "C" {
GDExtensionBool GDE_EXPORT bb_store_init(GDExtensionInterfaceGetProcAddress get_proc_address,
		GDExtensionClassLibraryPtr library, GDExtensionInitialization *initialization) {
	GDExtensionBinding::InitObject init(get_proc_address, library, initialization);
	init.register_initializer(initialize_module);
	init.register_terminator(uninitialize_module);
	init.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
	return init.init();
}
}
