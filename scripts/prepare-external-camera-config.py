#!/usr/bin/env python3
import argparse
import pathlib
import subprocess
import xml.etree.ElementTree as ET


def extract_default(vendor_image: pathlib.Path, destination: pathlib.Path) -> None:
    destination.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(
        [
            "/usr/sbin/debugfs",
            str(vendor_image),
            "-R",
            f"dump etc/external_camera_config.xml {destination}",
        ],
        check=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--vendor-image",
        type=pathlib.Path,
        default=pathlib.Path("/var/lib/waydroid/images/vendor.img"),
    )
    parser.add_argument(
        "--output",
        type=pathlib.Path,
        default=pathlib.Path("out/external_camera_config.xml"),
    )
    args = parser.parse_args()

    args.output.parent.mkdir(parents=True, exist_ok=True)
    extract_default(args.vendor_image, args.output)

    parser_impl = ET.XMLParser(target=ET.TreeBuilder(insert_comments=True))
    tree = ET.parse(args.output, parser=parser_impl)
    video_buffers = tree.find("./Device/NumVideoBuffers")
    if video_buffers is None:
        raise SystemExit("NumVideoBuffers is missing from vendor external camera config")
    video_buffers.set("count", "2")
    tree.write(args.output, encoding="UTF-8", xml_declaration=True)

    print(f"Prepared two-buffer external camera config: {args.output}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
