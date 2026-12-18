# SPDX-License-Identifier: GPL-2.0-only

"""Prepare the matching GKI module archive for the wukong distribution."""

def normalize_archive(ctx, hermetic, src):
    """Drop Kbuild's absolute build link without changing signed modules."""
    dest = ctx.actions.declare_file(ctx.label.name + "/" + src.basename)
    ctx.actions.run_shell(
        mnemonic = "WukongModuleArchive",
        inputs = [src],
        tools = hermetic.deps,
        outputs = [dest],
        arguments = [src.path, dest.path],
        # Kleaf's hermetic tar already fixes uid, gid, mtime and sort order.
        command = hermetic.setup + r"""
            stage=$(mktemp -d "$2.tmp.XXXXXXXX")
            trap 'rm -rf "$stage"' EXIT
            tar xf "$1" -C "$stage" --exclude='*/lib/modules/*/build'
            if [[ -n "$(find "$stage" -type l -print)" ]]; then
                echo "Unexpected symlink in GKI module archive" >&2
                exit 1
            fi
            find "$stage" -type d -exec chmod 755 {} +
            find "$stage" -type f -exec chmod 644 {} +
            tar cf - -C "$stage" . | gzip -n > "$2"
        """,
    )
    return dest
