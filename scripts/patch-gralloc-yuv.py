#!/usr/bin/env python3
import argparse
import pathlib


def replace_once(source: str, old: str, new: str, description: str) -> str:
    if new in source:
        return source
    if source.count(old) != 1:
        raise SystemExit(f"Unexpected {description}")
    return source.replace(old, new)


def patch_gralloc(source: str) -> str:
    old_switch = """        case HAL_PIXEL_FORMAT_RGB_565:
        case HAL_PIXEL_FORMAT_RAW16:
            bytesPerPixel = 2;
            break;
        default:
            return -EINVAL;
"""
    new_switch = """        case HAL_PIXEL_FORMAT_RGB_565:
        case HAL_PIXEL_FORMAT_RAW16:
            bytesPerPixel = 2;
            break;
        case HAL_PIXEL_FORMAT_YCbCr_422_SP:
        case HAL_PIXEL_FORMAT_YCrCb_420_SP:
        case HAL_PIXEL_FORMAT_YCbCr_420_888:
        case HAL_PIXEL_FORMAT_YV12: {
            const size_t stride = align(width, 16);
            const size_t alignedHeight = align(height, 2);
            const size_t ySize = stride * alignedHeight;
            const size_t chromaStride = align(stride / 2, 16);
            const size_t chromaSize = chromaStride * (alignedHeight / 2);
            const size_t size = ySize + chromaSize * 2 + 4;

            int err;
            if (usage & GRALLOC_USAGE_HW_FB) {
                return -EINVAL;
            }
            err = gralloc_alloc_buffer(dev, size, usage, pHandle);
            if (err == 0) {
                private_handle_t* handle =
                        const_cast<private_handle_t*>(
                                reinterpret_cast<const private_handle_t*>(*pHandle));
                handle->width = width;
                handle->height = height;
                handle->stride = stride;
                handle->format = format;
                *pStride = stride;
            }
            return err;
        }
        default:
            return -EINVAL;
"""
    allocation_only_switch = """        case HAL_PIXEL_FORMAT_RGB_565:
        case HAL_PIXEL_FORMAT_RAW16:
            bytesPerPixel = 2;
            break;
        case HAL_PIXEL_FORMAT_YCbCr_422_SP:
        case HAL_PIXEL_FORMAT_YCrCb_420_SP:
        case HAL_PIXEL_FORMAT_YCbCr_420_888:
        case HAL_PIXEL_FORMAT_YV12: {
            const size_t stride = align(width, 16);
            const size_t alignedHeight = align(height, 2);
            const size_t ySize = stride * alignedHeight;
            const size_t chromaStride = align(stride / 2, 16);
            const size_t chromaSize = chromaStride * (alignedHeight / 2);
            const size_t size = ySize + chromaSize * 2 + 4;

            int err;
            if (usage & GRALLOC_USAGE_HW_FB) {
                return -EINVAL;
            }
            err = gralloc_alloc_buffer(dev, size, usage, pHandle);
            if (err == 0) {
                *pStride = stride;
            }
            return err;
        }
        default:
            return -EINVAL;
"""
    if old_switch in source:
        source = source.replace(old_switch, new_switch)
    elif allocation_only_switch in source:
        source = source.replace(allocation_only_switch, new_switch)
    elif new_switch not in source:
        raise SystemExit("Unexpected gralloc allocation switch")

    source = source.replace(
        "reinterpret_cast<private_handle_t*>(*pHandle)",
        "const_cast<private_handle_t*>(reinterpret_cast<const private_handle_t*>(*pHandle))",
    )
    source = replace_once(
        source,
        """extern int gralloc_unlock(gralloc_module_t const* module,
        buffer_handle_t handle);

extern int gralloc_register_buffer""",
        """extern int gralloc_unlock(gralloc_module_t const* module,
        buffer_handle_t handle);

extern int gralloc_lock_ycbcr(gralloc_module_t const* module,
        buffer_handle_t handle, int usage,
        int l, int t, int w, int h,
        android_ycbcr* ycbcr);

extern int gralloc_register_buffer""",
        "gralloc lock_ycbcr declaration",
    )
    source = replace_once(
        source,
        """        .lock = gralloc_lock,
        .unlock = gralloc_unlock,
    },""",
        """        .lock = gralloc_lock,
        .unlock = gralloc_unlock,
        .lock_ycbcr = gralloc_lock_ycbcr,
    },""",
        "gralloc lock_ycbcr module export",
    )
    source = replace_once(
        source,
        """    *pStride = stride;
    return 0;
}

static int gralloc_free""",
        """    private_handle_t* handle =
            const_cast<private_handle_t*>(reinterpret_cast<const private_handle_t*>(*pHandle));
    handle->width = width;
    handle->height = height;
    handle->stride = stride;
    handle->format = format;
    *pStride = stride;
    return 0;
}

static int gralloc_free""",
        "gralloc RGB handle metadata",
    )
    return source


def patch_handle(source: str) -> str:
    return replace_once(
        source,
        """    uint64_t base __attribute__((aligned(8)));
    int     pid;

#ifdef __cplusplus
""",
        """    uint64_t base __attribute__((aligned(8)));
    int     pid;
    int     width;
    int     height;
    int     stride;
    int     format;

#ifdef __cplusplus
""",
        "gralloc handle metadata fields",
    ).replace(
        """    private_handle_t(int fd, int size, int flags) :
        fd(fd), magic(sMagic), flags(flags), size(size), offset(0),
        base(0), pid(getpid())
""",
        """    private_handle_t(int fd, int size, int flags) :
        fd(fd), magic(sMagic), flags(flags), size(size), offset(0),
        base(0), pid(getpid()), width(0), height(0), stride(0), format(0)
""",
        1,
    )


def patch_mapper(source: str) -> str:
    marker = """int gralloc_unlock(gralloc_module_t const* /*module*/,
        buffer_handle_t handle)
"""
    lock_ycbcr = """int gralloc_lock_ycbcr(gralloc_module_t const* /*module*/,
        buffer_handle_t handle, int /*usage*/,
        int l, int t, int /*w*/, int /*h*/,
        android_ycbcr* ycbcr)
{
    if (private_handle_t::validate(handle) < 0) {
        return -EINVAL;
    }

    private_handle_t* hnd = (private_handle_t*)handle;
    if (!hnd->base || hnd->width <= 0 || hnd->height <= 0 || hnd->stride <= 0) {
        return -EINVAL;
    }

    const int yStride = hnd->stride;
    const int alignedHeight = (hnd->height + 1) & ~1;
    const int chromaStride = ((yStride / 2 + 15) & ~15);
    const size_t ySize = static_cast<size_t>(yStride) * alignedHeight;
    uint8_t* base = reinterpret_cast<uint8_t*>(hnd->base);
    const int chromaY = t / 2 * chromaStride + l / 2;
    const size_t pixelOffset = static_cast<size_t>(t) * yStride + l;

    ycbcr->y = base + pixelOffset;
    ycbcr->ystride = yStride;
    ycbcr->cstride = chromaStride;

    switch (hnd->format) {
        case HAL_PIXEL_FORMAT_YV12:
            ycbcr->cr = base + ySize + chromaY;
            ycbcr->cb = reinterpret_cast<uint8_t*>(ycbcr->cr) +
                    chromaStride * (alignedHeight / 2);
            ycbcr->chroma_step = 1;
            break;
        case HAL_PIXEL_FORMAT_YCrCb_420_SP:
            ycbcr->cr = base + ySize + chromaY * 2;
            ycbcr->cb = reinterpret_cast<uint8_t*>(ycbcr->cr) + 1;
            ycbcr->chroma_step = 2;
            break;
        case HAL_PIXEL_FORMAT_YCbCr_420_888:
            ycbcr->cb = base + ySize + chromaY * 2;
            ycbcr->cr = reinterpret_cast<uint8_t*>(ycbcr->cb) + 1;
            ycbcr->chroma_step = 2;
            break;
        case HAL_PIXEL_FORMAT_YCbCr_422_SP:
            ycbcr->cb = base + ySize + t * chromaStride * 2 + l;
            ycbcr->cr = reinterpret_cast<uint8_t*>(ycbcr->cb) + 1;
            ycbcr->chroma_step = 2;
            break;
        default:
            return -EINVAL;
    }
    return 0;
}

"""
    source = source.replace(
        "case HAL_PIXEL_FORMAT_YCbCr_420_SP:",
        "case HAL_PIXEL_FORMAT_YCbCr_420_888:",
    )
    source = source.replace(
        "ycbcr->cb = ycbcr->cr + chromaStride * (alignedHeight / 2);",
        "ycbcr->cb = reinterpret_cast<uint8_t*>(ycbcr->cr) + "
        "chromaStride * (alignedHeight / 2);",
    )
    source = source.replace(
        "ycbcr->cb = ycbcr->cr + 1;",
        "ycbcr->cb = reinterpret_cast<uint8_t*>(ycbcr->cr) + 1;",
    ).replace(
        "ycbcr->cr = ycbcr->cb + 1;",
        "ycbcr->cr = reinterpret_cast<uint8_t*>(ycbcr->cb) + 1;",
    )
    if lock_ycbcr in source:
        return source
    if source.count(marker) != 1:
        raise SystemExit("Unexpected mapper unlock function")
    return source.replace(marker, lock_ycbcr + marker)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", type=pathlib.Path, required=True)
    args = parser.parse_args()

    source_dir = args.source.parent
    (source_dir / "gralloc.cpp").write_text(patch_gralloc(args.source.read_text()))
    (source_dir / "gralloc_priv.h").write_text(
        patch_handle((source_dir / "gralloc_priv.h").read_text())
    )
    (source_dir / "mapper.cpp").write_text(
        patch_mapper((source_dir / "mapper.cpp").read_text())
    )
    print(f"Applied YUV allocation and mapping patches: {source_dir}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
