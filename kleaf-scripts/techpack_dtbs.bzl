"""Merge the tech-pack device tree overlays into the Art device trees."""

load("//build/kernel/kleaf:hermetic_tools.bzl", "hermetic_genrule")

# The vendor *-devicetree projects that Qualcomm's prepare_vendor.sh
# compiles and merges in an Android build.
_TECHPACK_DTBOS = [
    "//vendor/qcom/opensource/audio-devicetree:wukong_dtbos",
    "//vendor/qcom/opensource/biometrics/fingerprint-devicetree:wukong_dtbos",
    "//vendor/qcom/opensource/bt-devicetree:wukong_dtbos",
    "//vendor/qcom/opensource/camera-devicetree:wukong_dtbos",
    "//vendor/qcom/opensource/data-devicetree:wukong_dtbos",
    "//vendor/qcom/opensource/display-devicetree:wukong_dtbos",
    "//vendor/qcom/opensource/dsp-devicetree:wukong_dtbos",
    "//vendor/qcom/opensource/eSE-devicetree:wukong_dtbos",
    "//vendor/qcom/opensource/eva-devicetree:wukong_dtbos",
    "//vendor/qcom/opensource/graphics-devicetree:wukong_dtbos",
    "//vendor/qcom/opensource/mm-devicetree:wukong_dtbos",
    "//vendor/qcom/opensource/mmrm-devicetree:wukong_dtbos",
    "//vendor/qcom/opensource/nfc-devicetree:wukong_dtbos",
    "//vendor/qcom/opensource/synx-devicetree:wukong_dtbos",
    "//vendor/qcom/opensource/video-devicetree:wukong_dtbos",
    "//vendor/qcom/opensource/wlan-devicetree:wukong_dtbos",
]

_FDT_TOOLS = ["fdtget", "fdtput", "fdtoverlay", "fdtoverlaymerge"]

# The base devicetrees of Art in file name order, which dtb.img keeps.
# merge_dtbs.py keeps their names.
_ART_DTBS = ["art-v2-wukong-base.dtb", "art-wukong-base.dtb"]

def define_techpack_dtbs(target, msm_target):
    """Build the DTBs, dtb.img and dtbo.img with the tech-pack overlays.

    This does what Qualcomm's merge_dtbs.sh does after prepare_vendor.sh
    has compiled the vendor device trees: merge_dtbs.py merges them into
    the kernel platform's DTBs and DTBOs, then the DTBs are concatenated
    and the DTBOs packed with mkdtboimg, both in file name order.

    The overlays are the ones the vendor Kbuild files select for wukong,
    so only the Art targets get these rules.

    Args:
        target: The name of the dtb/dtbo rules, for example art_perf
        msm_target: The devicetree target, for example art
    """
    if msm_target != "art":
        return

    base = [
        "//qcom/opensource/devicetree:{}_dtb_bins".format(msm_target),
        "//qcom/opensource/devicetree:{}_dtbos".format(msm_target),
    ]
    out = "{}_techpack_dt".format(target)
    hermetic_genrule(
        name = "{}_techpack_dt_images".format(target),
        srcs = base + _TECHPACK_DTBOS,
        outs = [out + "/" + dtb for dtb in _ART_DTBS] + [
            out + "/dtb.img",
            out + "/dtbo.img",
        ],
        tools = [
            "kleaf-scripts/merge_dtbs.py",
            "kleaf-scripts/merge_dtbs_sorted.py",
        ] + ["@qcom_dtc//:" + tool for tool in _FDT_TOOLS],
        cmd = """
            set -e
            work=$$(mktemp -d)
            mkdir $$work/bin $$work/base $$work/techpack $$work/out
            for tool in {tools}; do
                ln -s $$PWD/$$tool $$work/bin/
            done
            # Name the base devicetrees as Kbuild does.
            for f in {base}; do
                cp $$f $$work/base/$${{f##*/{msm_target}_}}
            done
            for f in {techpack}; do
                d=$${{f#*/vendor/qcom/opensource/}}
                mkdir -p $$work/techpack/$${{d%/*}}
                cp $$f $$work/techpack/$$d
            done
            PATH=$$work/bin:$$PATH python3 \\
                $(location kleaf-scripts/merge_dtbs_sorted.py) \\
                $(location kleaf-scripts/merge_dtbs.py) \\
                --base $$work/base --techpack $$work/techpack --out $$work/out
            # merge_dtbs.py ignores the failures of its own overlay check.
            # Every board DTBO is for both Art DTBs, so apply each pair.
            for dtb in $$work/out/*.dtb; do
                for dtbo in $$work/out/*.dtbo; do
                    ufdt_apply_overlay $$dtb $$dtbo /dev/null
                done
            done
            dtbs=$$(cd $$work/out && echo $$(LC_ALL=C ls *.dtb))
            if [ "$$dtbs" != "{dtbs}" ]; then
                echo "Merged $$dtbs instead of {dtbs}" >&2
                exit 1
            fi
            for f in {dtbs}; do
                cp $$work/out/$$f $(RULEDIR)/{out}/$$f
            done
            cat {dtb_outs} > $(location {out}/dtb.img)
            mkdtboimg create $(location {out}/dtbo.img) --page_size=4096 \\
                $$(cd $$work/out && LC_ALL=C ls *.dtbo | sed "s|^|$$work/out/|")
            rm -rf $$work
        """.format(
            tools = " ".join(["$(location @qcom_dtc//:{})".format(tool) for tool in _FDT_TOOLS]),
            base = " ".join(["$(locations {})".format(label) for label in base]),
            techpack = " ".join(["$(locations {})".format(label) for label in _TECHPACK_DTBOS]),
            msm_target = msm_target,
            out = out,
            dtbs = " ".join(_ART_DTBS),
            dtb_outs = " ".join(["$(location {}/{})".format(out, dtb) for dtb in _ART_DTBS]),
        ),
    )
