class_name AdService
extends Node
## Abstraction for Google AdMob (via Poing Studios Godot AdMob plugin) with a
## built-in dev/desktop mock and Wi-Fi-only gating: top banner and rewarded ads
## are only shown/available when connected to Wi-Fi.

signal rewarded_ad_completed(earned_reward: bool)
signal wifi_status_changed(is_wifi: bool)

# Official Google AdMob test IDs (used automatically in debug/dev builds).
const TEST_ADMOB_APP_ID := "ca-app-pub-3940256099942544~3347511713"
const TEST_BANNER_AD_UNIT_ID := "ca-app-pub-3940256099942544/6300978111"
const TEST_REWARDED_AD_UNIT_ID := "ca-app-pub-3940256099942544/5224354917"

# Live production AdMob IDs (used automatically in release/production exports).
const PROD_ADMOB_APP_ID := "ca-app-pub-4407412952598459~9942703380"
const PROD_BANNER_AD_UNIT_ID := "ca-app-pub-4407412952598459/1106354919"
const PROD_REWARDED_AD_UNIT_ID := "ca-app-pub-4407412952598459/8193885321"

const WIFI_POLL_INTERVAL_SECONDS := 3.0

const POING_MOBILE_ADS_SCRIPT := "res://addons/admob/gdscript/src/api/MobileAds.gd"
const POING_AD_VIEW_SCRIPT := "res://addons/admob/gdscript/src/api/AdView.gd"
const POING_AD_SIZE_SCRIPT := "res://addons/admob/gdscript/src/api/core/AdSize.gd"
const POING_AD_POSITION_SCRIPT := "res://addons/admob/gdscript/src/api/core/AdPosition.gd"
const POING_AD_REQUEST_SCRIPT := "res://addons/admob/gdscript/src/api/core/AdRequest.gd"
const POING_REWARDED_LOADER_SCRIPT := "res://addons/admob/gdscript/src/api/RewardedAdLoader.gd"
const POING_REWARDED_LOAD_CB_SCRIPT := "res://addons/admob/gdscript/src/api/listeners/RewardedAdLoadCallback.gd"
const POING_ON_REWARD_SCRIPT := "res://addons/admob/gdscript/src/api/listeners/OnUserEarnedRewardListener.gd"
const POING_FULLSCREEN_CB_SCRIPT := "res://addons/admob/gdscript/src/api/listeners/FullScreenContentCallback.gd"

## Set true in headless unit tests to resolve mock rewarded ads synchronously.
var instant_mock_ads: bool = false
var mock_ad_delay_seconds: float = 1.2
var mock_reward_succeeds: bool = true

## Optional test/dev override: -1 = real platform check, 0 = force no Wi-Fi, 1 = force Wi-Fi.
var wifi_override: int = -1

var _using_native_admob: bool = false
var _admob_initialized: bool = false
var _wifi_connected: bool = false
var _banner_view: Variant = null
var _rewarded_ad: Variant = null
var _is_showing_rewarded: bool = false
var _earned_reward_this_show: bool = false
var _wifi_timer: Timer = null


func _ready() -> void:
	_wifi_connected = _check_wifi_connection()
	_detect_native_admob()
	if _wifi_connected:
		_ensure_ads_loaded()

	_wifi_timer = Timer.new()
	_wifi_timer.wait_time = WIFI_POLL_INTERVAL_SECONDS
	_wifi_timer.autostart = true
	_wifi_timer.one_shot = false
	_wifi_timer.timeout.connect(refresh_wifi_status)
	add_child(_wifi_timer)


func is_native_admob_available() -> bool:
	return _using_native_admob


func is_wifi_connected() -> bool:
	return _wifi_connected


func refresh_wifi_status() -> bool:
	var current: bool = _check_wifi_connection()
	if current != _wifi_connected:
		_wifi_connected = current
		_apply_wifi_state_to_native_ads()
		wifi_status_changed.emit(_wifi_connected)
	return _wifi_connected


func set_wifi_override(mode: int) -> void:
	wifi_override = mode
	refresh_wifi_status()


func is_rewarded_ad_ready() -> bool:
	if not _wifi_connected or _is_showing_rewarded:
		return false
	if _using_native_admob:
		return _rewarded_ad != null
	return true


func get_banner_unit_id() -> String:
	if OS.is_debug_build() or PROD_BANNER_AD_UNIT_ID.is_empty():
		return TEST_BANNER_AD_UNIT_ID
	return PROD_BANNER_AD_UNIT_ID


func get_rewarded_unit_id() -> String:
	if OS.is_debug_build() or PROD_REWARDED_AD_UNIT_ID.is_empty():
		return TEST_REWARDED_AD_UNIT_ID
	return PROD_REWARDED_AD_UNIT_ID


func show_rewarded_ad() -> void:
	if _is_showing_rewarded:
		return
	if not refresh_wifi_status():
		rewarded_ad_completed.emit(false)
		return

	_is_showing_rewarded = true
	_earned_reward_this_show = false

	if _using_native_admob and _rewarded_ad != null:
		var reward_listener_script := load(POING_ON_REWARD_SCRIPT)
		var listener: Variant = reward_listener_script.new()
		listener.on_user_earned_reward = func(_reward_item: Variant) -> void:
			_earned_reward_this_show = true
		_rewarded_ad.show(listener)
		return

	# Dev / desktop mock rewarded ad flow.
	if instant_mock_ads or DisplayServer.get_name() == "headless":
		_finish_mock_rewarded_ad()
	else:
		var timer := get_tree().create_timer(mock_ad_delay_seconds)
		timer.timeout.connect(_finish_mock_rewarded_ad)


func _finish_mock_rewarded_ad() -> void:
	_is_showing_rewarded = false
	rewarded_ad_completed.emit(mock_reward_succeeds)


func _check_wifi_connection() -> bool:
	if wifi_override == 0:
		return false
	if wifi_override == 1:
		return true
	if OS.get_name() == "Android":
		return _is_android_connected_to_wifi()
	# On desktop/editor dev builds, default to connected so banner & mock ads can be tested.
	return true


func _is_android_connected_to_wifi() -> bool:
	if not Engine.has_singleton("AndroidRuntime"):
		return false
	var android_runtime := Engine.get_singleton("AndroidRuntime")
	if android_runtime == null:
		return false

	var activity: Variant = android_runtime.getActivity()
	if activity == null:
		return false

	var cm: Variant = activity.getSystemService("connectivity")
	if cm == null:
		return false

	var active_network: Variant = cm.getActiveNetwork()
	if active_network == null:
		return false

	var caps: Variant = cm.getNetworkCapabilities(active_network)
	if caps == null:
		return false

	# NetworkCapabilities.TRANSPORT_WIFI = 1, NET_CAPABILITY_INTERNET = 12
	var transport_wifi: int = 1
	var cap_internet: int = 12
	var NetCaps: Variant = JavaClassWrapper.wrap("android.net.NetworkCapabilities")
	if NetCaps != null:
		transport_wifi = int(NetCaps.TRANSPORT_WIFI)
		cap_internet = int(NetCaps.NET_CAPABILITY_INTERNET)

	var has_wifi: bool = bool(caps.hasTransport(transport_wifi))
	var has_internet: bool = bool(caps.hasCapability(cap_internet))
	return has_wifi and has_internet


func _detect_native_admob() -> void:
	if OS.get_name() != "Android" and OS.get_name() != "iOS":
		return
	if not ResourceLoader.exists(POING_MOBILE_ADS_SCRIPT):
		return
	if not Engine.has_singleton("PoingGodotAdMob"):
		return
	_using_native_admob = true


func _ensure_ads_loaded() -> void:
	if not _using_native_admob or not _wifi_connected:
		return
	if not _admob_initialized:
		var mobile_ads := load(POING_MOBILE_ADS_SCRIPT)
		if mobile_ads == null:
			return
		mobile_ads.initialize()
		_admob_initialized = true
	if _banner_view == null:
		_load_top_banner_native()
	elif _banner_view.has_method("show"):
		_banner_view.show()
	if _rewarded_ad == null:
		_load_rewarded_native()


func _apply_wifi_state_to_native_ads() -> void:
	if not _using_native_admob:
		return
	if _wifi_connected:
		_ensure_ads_loaded()
	else:
		if _banner_view != null and _banner_view.has_method("hide"):
			_banner_view.hide()


func _load_top_banner_native() -> void:
	if not _using_native_admob or not _wifi_connected:
		return
	if not (ResourceLoader.exists(POING_AD_VIEW_SCRIPT) and ResourceLoader.exists(POING_AD_SIZE_SCRIPT) and ResourceLoader.exists(POING_AD_POSITION_SCRIPT) and ResourceLoader.exists(POING_AD_REQUEST_SCRIPT)):
		return

	var ad_view_script := load(POING_AD_VIEW_SCRIPT)
	var ad_size_script := load(POING_AD_SIZE_SCRIPT)
	var ad_pos_script := load(POING_AD_POSITION_SCRIPT)
	var ad_req_script := load(POING_AD_REQUEST_SCRIPT)

	var banner_size: Variant = ad_size_script.get_current_orientation_anchored_adaptive_banner_ad_size(ad_size_script.FULL_WIDTH)
	_banner_view = ad_view_script.new(get_banner_unit_id(), banner_size, ad_pos_script.TOP)
	_banner_view.load_ad(ad_req_script.new())


func _load_rewarded_native() -> void:
	if not _using_native_admob or not _wifi_connected:
		return
	if not (ResourceLoader.exists(POING_REWARDED_LOADER_SCRIPT) and ResourceLoader.exists(POING_REWARDED_LOAD_CB_SCRIPT) and ResourceLoader.exists(POING_AD_REQUEST_SCRIPT)):
		return

	var loader_script := load(POING_REWARDED_LOADER_SCRIPT)
	var load_cb_script := load(POING_REWARDED_LOAD_CB_SCRIPT)
	var req_script := load(POING_AD_REQUEST_SCRIPT)

	var load_cb: Variant = load_cb_script.new()
	load_cb.on_ad_failed_to_load = func(_err: Variant) -> void:
		_rewarded_ad = null
	load_cb.on_ad_loaded = func(ad: Variant) -> void:
		_rewarded_ad = ad
		if ResourceLoader.exists(POING_FULLSCREEN_CB_SCRIPT):
			var fs_cb_script := load(POING_FULLSCREEN_CB_SCRIPT)
			var fs_cb: Variant = fs_cb_script.new()
			fs_cb.on_ad_dismissed_full_screen_content = func() -> void:
				var earned := _earned_reward_this_show
				_is_showing_rewarded = false
				if _rewarded_ad != null and _rewarded_ad.has_method("destroy"):
					_rewarded_ad.destroy()
				_rewarded_ad = null
				rewarded_ad_completed.emit(earned)
				if _wifi_connected:
					_load_rewarded_native()
			fs_cb.on_ad_failed_to_show_full_screen_content = func(_err: Variant) -> void:
				_is_showing_rewarded = false
				if _rewarded_ad != null and _rewarded_ad.has_method("destroy"):
					_rewarded_ad.destroy()
				_rewarded_ad = null
				rewarded_ad_completed.emit(false)
				if _wifi_connected:
					_load_rewarded_native()
			_rewarded_ad.full_screen_content_callback = fs_cb

	var loader: Variant = loader_script.new()
	loader.load(get_rewarded_unit_id(), req_script.new(), load_cb)


func _exit_tree() -> void:
	if _banner_view != null and _banner_view.has_method("destroy"):
		_banner_view.destroy()
	_banner_view = null
	if _rewarded_ad != null and _rewarded_ad.has_method("destroy"):
		_rewarded_ad.destroy()
	_rewarded_ad = null
