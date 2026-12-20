load(":configs/pebble_le.bzl", "pebble_le_config")
load(":configs/pebble_le_debug.bzl", "pebble_le_debug_config")
load(":kleaf-scripts/le_build.bzl", "define_typical_le_build")
load(":moto_product.bzl", "build_target")

target_name = "pebble-le"

def define_pebble_le():
    # LE uses a Qualcomm-only vendor_boot_image(build_boot = True) API.
    # Avoid loading those rules when building an Android product.
    if build_target != target_name:
        return

    define_typical_le_build(
        name = target_name,
        build_config = "build.config.msm.pebble.le",
        debug_config = pebble_le_debug_config,
        config = pebble_le_config,
        debug_kwargs = {
            "config_path": "configs/pebble_le_debug.bzl",
        },
        perf_kwargs = {
            "config_path": "configs/pebble_le.bzl",
        },
    )
