"""Install MakeHuman CC0 asset packs into MPFB's user data and list what's available.
Run: blender -b --python tools/blender/install_mh_packs.py -- <dir with *_cc0.zip>"""
import os
import sys
import bpy  # noqa: F401  (MPFB needs Blender running)
from bl_ext.blender_org.mpfb.services.assetservice import AssetService
from bl_ext.blender_org.mpfb.services.locationservice import LocationService

pack_dir = sys.argv[sys.argv.index("--") + 1]
data_dir = LocationService.get_user_data()
for name in sorted(os.listdir(pack_dir)):
    if name.endswith("_cc0.zip"):
        AssetService.fix_and_extract_asset_pack_zip(os.path.join(pack_dir, name), data_dir)
        print("INSTALLED", name)
for kind in ["clothes", "skins", "hair", "eyes", "eyebrows", "eyelashes", "proxymeshes"]:
    d = os.path.join(data_dir, kind)
    if os.path.isdir(d):
        print("ASSETS", kind, ":", ", ".join(sorted(os.listdir(d))))
