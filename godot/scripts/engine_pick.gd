extends Node
## Engine auto-pick. One download, the best engine this computer can run:
##   Apple Silicon Mac with 16 GB+ and the Unreal build installed -> hand off to Unreal (photoreal Vancouver).
##   Every other computer -> stay here in Godot (runs on a 2017 iMac with 8 GB; drops to OpenGL on old GPUs).
##   Phones play the Three.js web game (the landing page and Android app send them there).
## Force Godot with `-- --engine=godot`; QA runs never hand off.
const UNREAL_APPS := ["/Applications/Vancouver Vice Unreal.app", "~/Applications/Vancouver Vice Unreal.app"]

## HD lighting (Godot's full renderer) needs a strong graphics card. The renderer is picked before any script runs, from
## user://video.cfg, so a computer that can't take HD writes that file on its first launch and starts again, once, in the
## first second. Settings > Graphics > HD lighting writes the same file.
const VIDEO := "user://video.cfg"

static func set_hd(on: bool) -> void:
	var f := FileAccess.open(VIDEO, FileAccess.WRITE)
	if f: f.store_string("[rendering]\n\nrenderer/rendering_method=\"%s\"\n" % ("forward_plus" if on else "mobile"))

static func is_hd() -> bool: return RenderingServer.get_current_rendering_method() == "forward_plus"

## Apple Silicon or a graphics card of its own, and more than 8 GB of memory.
static func can_run_hd(ram_gb: float, arm_mac: bool, own_card: bool) -> bool: return ram_gb >= 11.5 and (arm_mac or own_card)

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if OS.has_feature("pc") and DisplayServer.get_name() != "headless" and not "--qa" in args and is_hd() and not FileAccess.file_exists(VIDEO) and not "--rendering-method" in OS.get_cmdline_args():
		var hd := can_run_hd(OS.get_memory_info().get("physical", 0) / 1073741824.0, OS.get_name() == "macOS" and Engine.get_architecture_name() == "arm64", RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_DISCRETE_GPU)
		set_hd(hd)
		if not hd: OS.set_restart_on_exit(true, OS.get_cmdline_args()); get_tree().quit(); return
	if "--engine=godot" in args or "--qa" in args or OS.get_name() != "macOS": return
	if OS.get_environment("SteamAppId") != "" or OS.get_environment("SteamGameId") != "": return  # started from Steam: this is the game he bought, never open another app
	var app := unreal_app()
	if app != "" and can_run_unreal():
		OS.create_process("/usr/bin/open", ["-a", app]); get_tree().quit()

static func can_run_unreal() -> bool:
	var ram_gb: float = OS.get_memory_info().get("physical", 0) / 1073741824.0
	return Engine.get_architecture_name() == "arm64" and ram_gb >= 15.5

static func unreal_app() -> String:
	for p in UNREAL_APPS:
		var path: String = p.replace("~", OS.get_environment("HOME"))
		if DirAccess.dir_exists_absolute(path): return path
	return ""
