# SPDX-License-Identifier: GPL-2.0
"""External module selections for the wukong distribution."""

def _techpack_files_impl(ctx):
    packages = []
    for package in ctx.attr.srcs:
        if not any([file.extension == "ko" for file in package.files.to_list()]):
            fail("No modules in {}".format(package.label))
        packages.append(package.files)
    return [DefaultInfo(files = depset(transitive = packages))]

_techpack_files = rule(
    implementation = _techpack_files_impl,
    attrs = {"srcs": attr.label_list(mandatory = True, allow_empty = False)},
)

def define_techpack_modules(target, msm_target, variant):
    if target != "art_perf":
        return

    techpack_targets = [
        "//vendor/qcom/opensource/audio-kernel:{}_dist_files".format(target),
        "//vendor/qcom/opensource/bt-kernel:{}_bt-kernel_dist_files".format(target),
        "//vendor/qcom/opensource/camera-kernel:{}_dist_files".format(target),
        "//vendor/qcom/opensource/data-kernel/drivers/smem-mailbox:{}_dist_files".format(target),
        "//vendor/qcom/opensource/dataipa:{}_dist_files".format(target),
        "//vendor/qcom/opensource/datarmnet:{}_dist_files".format(target),
        "//vendor/qcom/opensource/datarmnet-ext/aps:{}_dist_files".format(target),
        "//vendor/qcom/opensource/datarmnet-ext/mem:{}_rmnet_files".format(target),
        "//vendor/qcom/opensource/datarmnet-ext/offload:{}_dist_files".format(target),
        "//vendor/qcom/opensource/datarmnet-ext/perf:{}_dist_files".format(target),
        "//vendor/qcom/opensource/datarmnet-ext/perf_tether:{}_dist_files".format(target),
        "//vendor/qcom/opensource/datarmnet-ext/sch:{}_dist_files".format(target),
        "//vendor/qcom/opensource/datarmnet-ext/shs:{}_dist_files".format(target),
        "//vendor/qcom/opensource/datarmnet-ext/wlan:{}_dist_files".format(target),
        "//vendor/qcom/opensource/display-drivers:{}_dist_files".format(target),
        "//vendor/qcom/opensource/dsp-kernel:{}_dist_files".format(target),
        "//vendor/qcom/opensource/eva-kernel:{}_dist_files".format(target),
        "//vendor/qcom/opensource/fingerprint:{}_qbt_handler_dist_files".format(target),
        "//vendor/qcom/opensource/graphics-kernel:{}_msm_kgsl_dist_files".format(target),
        "//vendor/qcom/opensource/mm-drivers/hfi_core:{}_dist_files".format(target),
        "//vendor/qcom/opensource/mm-drivers/hw_fence:{}_dist_files".format(target),
        "//vendor/qcom/opensource/mm-drivers/msm_ext_display:{}_dist_files".format(target),
        "//vendor/qcom/opensource/mm-drivers/sync_fence:{}_dist_files".format(target),
        "//vendor/qcom/opensource/mmrm-driver:{}_mmrm_driver_files".format(target),
        "//vendor/qcom/opensource/synx-kernel:{}_dist_files".format(target),
        "//vendor/qcom/opensource/synx-core:{}_dist_files".format(target),
        "//vendor/qcom/opensource/wlan/platform:{}_dist_files".format(target),
        "//vendor/st/opensource/eSE-driver:{}_dist_files".format(target),
        "//vendor/st/opensource/driver:{}_dist_files".format(target),
        "//vendor/nxp/opensource/driver:{}_dist_files".format(target),
    ]

    # Take only the modules the product installs from the packages that
    # also build test modules or modules for other hardware. securemsm
    # leaves out the tests and qseecom_dlkm, as Qualcomm's product
    # makefile does. wukong uses Motorola's touch drivers rather than
    # touch-drivers.
    techpack_targets += [
        "//vendor/qcom/opensource/securemsm-kernel:{}_{}".format(target, module)
        for module in [
            "hdcp_qseecom_dlkm",
            "qce50_dlkm",
            "qcedev-mod_dlkm",
            "qcrypto-msm_dlkm",
            "qrng_dlkm",
            "smcinvoke_dlkm",
            "smmu_proxy_dlkm",
            "tmecom-intf_dlkm",
            "tz_log_dlkm",
        ]
    ] + [
        "//vendor/qcom/opensource/video-driver:{}_msm_video".format(target),
        "//vendor/qcom/opensource/wlan/qcacld-3.0:{}_qca_cld_fig-v2".format(target),
    ]

    # Keep each package's files intact until wukong_dist validates and
    # signs the modules. Several packages also supply a Module.symvers.
    _techpack_files(
        name = target + "tp_dist_files",
        srcs = techpack_targets,
        visibility = ["//visibility:private"],
    )
