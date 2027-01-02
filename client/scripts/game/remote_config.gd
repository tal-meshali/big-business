class_name RemoteConfig
## Server-side switches from the `get_remote_config` RPC
## (server/src/match/remote_config.ts). The defaults match the server's, so
## the lobby behaves the same before the first answer arrives or offline.

const DEFAULTS := {
	"shopEnabled": true,
	"pushEnabled": true,
	"designerEnabled": true,
	"plusEnabled": false,
	"companiesEnabled": true,
}

static var shop_enabled: bool = DEFAULTS["shopEnabled"]
static var push_enabled: bool = DEFAULTS["pushEnabled"]
## Designer unlock (custom card art) offered in the shop.
static var designer_enabled: bool = DEFAULTS["designerEnabled"]
## Plus subscription offered in the shop (off at launch, decision D5).
static var plus_enabled: bool = DEFAULTS["plusEnabled"]
## Founder unlock (custom companies) offered in the shop.
static var companies_enabled: bool = DEFAULTS["companiesEnabled"]


## Applies a server answer; keys that are missing or of the wrong type keep
## their current value.
static func apply(data: Dictionary) -> void:
	if data.get("shopEnabled") is bool:
		shop_enabled = data["shopEnabled"]
	if data.get("pushEnabled") is bool:
		push_enabled = data["pushEnabled"]
	if data.get("designerEnabled") is bool:
		designer_enabled = data["designerEnabled"]
	if data.get("plusEnabled") is bool:
		plus_enabled = data["plusEnabled"]
	if data.get("companiesEnabled") is bool:
		companies_enabled = data["companiesEnabled"]


static func reset() -> void:
	shop_enabled = DEFAULTS["shopEnabled"]
	push_enabled = DEFAULTS["pushEnabled"]
	designer_enabled = DEFAULTS["designerEnabled"]
	plus_enabled = DEFAULTS["plusEnabled"]
	companies_enabled = DEFAULTS["companiesEnabled"]
