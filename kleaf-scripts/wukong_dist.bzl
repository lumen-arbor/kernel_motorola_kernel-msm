load("@rules_pkg//pkg:install.bzl", "pkg_install")
load("@rules_pkg//pkg:mappings.bzl", "pkg_files", "strip_prefix")
load("//build/kernel/kleaf:hermetic_tools.bzl", "hermetic_genrule", "hermetic_toolchain")
load("//build/kernel/kleaf:kernel.bzl", "kernel_build_output")
load(":kleaf-scripts/wukong_archive.bzl", "normalize_archive")

_KERNEL = "//common:kernel_aarch64"
_GKI_MODULES = "//common:kernel_aarch64_modules"

# Product selection for wukong_g
_MOTO_MODULES = [
    "//motorola/kernel/modules/drivers/input/misc/vl53lb:art_perf_vl53lb",
    "//motorola/kernel/modules/drivers/input/touchscreen/goodix_thp:art_perf_goodix_brl_thp",
    "//motorola/kernel/modules/drivers/input/touchscreen/touchscreen_mmi:art_perf_touchscreen_mmi",
    "//motorola/kernel/modules/drivers/misc/hall:art_perf_hall_phone_case",
    "//motorola/kernel/modules/drivers/misc/mmi_sys_temp:art_perf_mmi_sys_temp",
    "//motorola/kernel/modules/drivers/misc/sarsensor/awinic/aw965xx:art_perf_aw965xx_sar",
    "//motorola/kernel/modules/drivers/misc/sarsensor/semtech/sx9377_multi:art_perf_sx9377_multi",
    "//motorola/kernel/modules/drivers/misc/utag:art_perf_utags",
    "//motorola/kernel/modules/drivers/mmi_annotate:art_perf_mmi_annotate",
    "//motorola/kernel/modules/drivers/mmi_info:art_perf_mmi_info",
    "//motorola/kernel/modules/drivers/mmi_relay:art_perf_mmi_relay",
    "//motorola/kernel/modules/drivers/moto_binder:art_perf_moto_binder",
    "//motorola/kernel/modules/drivers/moto_f_usbnet:art_perf_moto_f_usbnet",
    "//motorola/kernel/modules/drivers/moto_mmap_fault:art_perf_moto_mmap_fault",
    "//motorola/kernel/modules/drivers/moto_reboot_reason:art_perf_moto_reboot_reason",
    "//motorola/kernel/modules/drivers/moto_sched:art_perf_moto_sched",
    "//motorola/kernel/modules/drivers/moto_uimem:art_perf_moto_uimem",
    "//motorola/kernel/modules/drivers/power/bm_adsp_ulog:art_perf_bm_adsp_ulog",
    "//motorola/kernel/modules/drivers/power/mmi_glink_charger:art_perf_mmi_glink_charger",
    "//motorola/kernel/modules/drivers/power/qpnp_adaptive_charge:art_perf_qpnp_adaptive_charge",
    "//motorola/kernel/modules/drivers/power/qti_glink_charger_v2:art_perf_qti_glink_charger_v2",
    "//motorola/kernel/modules/drivers/regulator/cam_aw37004:art_perf_cam_aw37004",
    "//motorola/kernel/modules/drivers/regulator/cam_aw37004_2nd:art_perf_cam_aw37004_2nd",
    "//motorola/kernel/modules/drivers/sensors:art_perf_sensors_class",
    "//motorola/kernel/modules/drivers/sys_monitor:art_perf_sys_monitor",
    "//motorola/kernel/modules/drivers/watchdogtest:art_perf_watchdogtest",
    "//motorola/kernel/modules/drivers/wonder:art_perf_wonder",
]

# Modules the product loads in the first stage on top of
# modules.list.msm.art, as the stock A172CW.36-35-1 build does.
_FIRST_STAGE_EXTRA = [
    "stm_st54se_gpio.ko",
    "smcinvoke_dlkm.ko",
]

# GKI modules the soc-repo modules of the same names replace, and the
# GKI modules depending on them.
_REPLACED_GKI_MODULES = [
    "coresight",
    "coresight-etm4x",
    "coresight-funnel",
    "coresight-replicator",
    "coresight-trbe",
]

_MODULE_LISTS = [
    "vendor_boot.modules.load",
    "vendor_dlkm.modules.load",
    "vendor_dlkm.modules.blocklist",
    "system_dlkm.modules.load",
    "system_dlkm.modules.blocklist",
]

_KERNEL_FILES = _MODULE_LISTS + [
    "Image",
    "Image.gz",
    "Image.lz4",
    "Image.lzma",
    "Image.zst",
    "System.map",
    "art-v2-wukong-base.dtb",
    "art-wukong-base.dtb",
    "dtb.img",
    "dtbo.img",
    "modules.builtin",
    "modules.builtin.modinfo",
    "modules_staging_dir.tar.gz",
    "vmlinux",
    "vmlinux.symvers",
]

_RENAME = {
    "kernel_aarch64_Module.symvers": "Module.symvers",
    "kernel_aarch64_dot_config": ".config",
}

def _sign_module(ctx, hermetic, src):
    # sign-file accepts a separate destination. Never mutate the input or
    # append another signature to a module already signed by its producer.
    dest = ctx.actions.declare_file(ctx.label.name + "/" + src.basename)
    ctx.actions.run_shell(
        mnemonic = "WukongSignModule",
        inputs = [src, ctx.file.key, ctx.file.cert],
        tools = depset([ctx.file.sign_file], transitive = [hermetic.deps]),
        outputs = [dest],
        arguments = [ctx.file.sign_file.path, ctx.file.key.path, ctx.file.cert.path, src.path, dest.path],
        execution_requirements = {"no-remote": "1"},
        command = hermetic.setup + r"""
            set -eo pipefail
            trailer=$(tail -c 28 "$4" | LC_ALL=C tr -d '\000')
            if [[ "$trailer" == '~Module signature appended~' ]]; then
                echo "Already signed upstream: $4" >&2
                exit 1
            fi
            exec "$1" sha256 "$2" "$3" "$4" "$5"
        """,
    )
    return dest

def _external_modules_impl(ctx):
    # Each DDK target can also provide symvers and Kleaf check markers.
    # Share the exact unsigned set with the KMI extraction target.
    modules = {}
    checks = []
    for target in ctx.attr.srcs:
        found = False
        for src in target.files.to_list():
            if src.basename.endswith(".check_no_remaining"):
                checks.append(src)
            if src.extension != "ko":
                continue
            if src.basename in modules:
                fail("Duplicate module: {} and {}".format(modules[src.basename].short_path, src.short_path))
            modules[src.basename] = src
            found = True
        if not found:
            fail("No modules in {}".format(target.label))

    return [
        DefaultInfo(files = depset(modules.values())),
        OutputGroupInfo(_validation = depset(checks)),
    ]

_external_modules = rule(
    implementation = _external_modules_impl,
    attrs = {"srcs": attr.label_list(mandatory = True, allow_empty = False)},
)

def _dist_inputs_impl(ctx):
    hermetic = hermetic_toolchain.get(ctx)
    files = {}
    checks = []
    for src in ctx.files.kernel:
        name = src.basename
        if name.endswith("_checked"):
            checks.append(src)
            continue
        if name in _RENAME:
            name = _RENAME[name]
            dest = ctx.actions.declare_file(ctx.label.name + "/" + name)
            ctx.actions.symlink(output = dest, target_file = src)
            src = dest
        elif name not in _KERNEL_FILES:
            continue
        elif name == "modules_staging_dir.tar.gz":
            src = normalize_archive(ctx, hermetic, src)
        if name in files:
            fail("Duplicate kernel output: " + name)
        files[name] = src

    for name in _KERNEL_FILES + list(_RENAME.values()):
        if name not in files:
            fail("Missing kernel output: " + name)

    for src in ctx.files.modules:
        files[src.basename] = _sign_module(ctx, hermetic, src)

    # The external modules replace the GKI modules of the same names.
    for src in ctx.files.gki_modules:
        if src.basename not in files:
            files[src.basename] = src
        elif src.basename[:-len(".ko")] not in _REPLACED_GKI_MODULES:
            fail("An external module replaces GKI " + src.basename)

    # Keep Kleaf's checks in the build without installing their marker files.
    return [
        DefaultInfo(files = depset(files.values())),
        OutputGroupInfo(_validation = depset(checks)),
    ]

_dist_inputs = rule(
    implementation = _dist_inputs_impl,
    toolchains = [hermetic_toolchain.type],
    attrs = {
        "kernel": attr.label_list(mandatory = True),
        "modules": attr.label(mandatory = True),
        "gki_modules": attr.label(mandatory = True),
        "sign_file": attr.label(mandatory = True, allow_single_file = True),
        "key": attr.label(mandatory = True, allow_single_file = True),
        "cert": attr.label(mandatory = True, allow_single_file = True),
    },
)

def define_wukong_dist():
    for name, out in [
        ("wukong_sign_file", "scripts/sign-file"),
        ("wukong_signing_key", "certs/signing_key.pem"),
        ("wukong_signing_cert", "certs/signing_key.x509"),
    ]:
        kernel_build_output(
            name = name,
            kernel_build = _KERNEL,
            out = out,
            visibility = ["//visibility:private"],
        )

    _external_modules(
        name = "wukong_external_modules",
        srcs = [
            ":art_perf_all_modules",
            ":art_perftp_dist_files",
        ] + _MOTO_MODULES,
        tags = ["manual"],
        visibility = ["//soc-repo/wukong:__pkg__"],
    )

    # Qualcomm's lists only name the soc-repo modules. The order of the
    # additions doesn't matter, as modprobe loads dependencies first. The
    # distribution is flat, so the lists hold file names.
    hermetic_genrule(
        name = "wukong_module_lists",
        srcs = [
            ":art_perf_all_modules",
            ":art_perf_initramfs",
            ":art_perf_system_dlkm",
            ":art_perf_vendor_dlkm",
            ":wukong_external_modules",
            _GKI_MODULES,
        ],
        outs = ["wukong_module_lists/" + name for name in _MODULE_LISTS],
        cmd = """
            set -eo pipefail
            out=$(RULEDIR)/wukong_module_lists
            for f in $(SRCS); do
                case $${{f##*/}} in
                *.modules.blocklist) cat $$f > $$out/$${{f##*/}} ;;
                vendor_boot.modules.load | *_dlkm.modules.load)
                    sed 's|.*/||' $$f > $$out/$${{f##*/}} ;;
                esac
            done
            names() {{
                for f in "$$@"; do
                    case $$f in *.ko) echo $${{f##*/}} ;; esac
                done | LC_ALL=C sort
            }}
            # Qualcomm's lists name the soc-repo modules.
            cat $$out/vendor_*.modules.load | LC_ALL=C sort \\
                | cmp - <(names $(locations :art_perf_all_modules))
            printf '%s\\n' {first_stage} >> $$out/vendor_boot.modules.load
            listed=$$(cat $$out/vendor_*.modules.load)
            names $(locations :wukong_external_modules) | grep -vxF "$$listed" \\
                >> $$out/vendor_dlkm.modules.load
            grep -vxF {replaced_files} $$out/system_dlkm.modules.load > $$out/system
            mv $$out/system $$out/system_dlkm.modules.load
            # Block the GKI modules system_dlkm doesn't load, as Qualcomm's
            # system_dlkm_modprobe.sh loads all the modules it finds.
            keep=$$(cat $$out/system_dlkm.modules.load
                    sed -n 's/^blocklist \\(.*\\)/\\1.ko/p' $$out/system_dlkm.modules.blocklist)
            names $(locations {gki}) | grep -vxF "$$keep" \\
                | sed 's/^/blocklist /; s/\\.ko$$//' >> $$out/system_dlkm.modules.blocklist
            cat $$out/vendor_*.modules.load | LC_ALL=C sort \\
                | cmp - <(names $(locations :wukong_external_modules))
        """.format(
            first_stage = " ".join(_FIRST_STAGE_EXTRA),
            gki = _GKI_MODULES,
            replaced_files = " ".join(["-e {}.ko".format(name) for name in _REPLACED_GKI_MODULES]),
        ),
        tags = ["manual"],
    )

    _dist_inputs(
        name = "wukong_dist_inputs",
        sign_file = ":wukong_sign_file",
        key = ":wukong_signing_key",
        cert = ":wukong_signing_cert",
        kernel = [
            _KERNEL,
            "//common:kernel_aarch64_modules_staging_archive",
            ":art_perf_techpack_dt_images",
            ":wukong_module_lists",
        ],
        modules = ":wukong_external_modules",
        gki_modules = _GKI_MODULES,
        tags = ["manual"],
    )

    pkg_files(
        name = "wukong_dist_files",
        srcs = [":wukong_dist_inputs"],
        strip_prefix = strip_prefix.files_only(),
        tags = ["manual"],
    )

    pkg_install(
        name = "wukong_dist",
        srcs = [":wukong_dist_files"],
        destdir = "out/wukong/dist",
        tags = ["manual"],
    )
