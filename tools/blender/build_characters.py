"""Builds one character as a rigged GLB with MPFB (MakeHuman for Blender), using CC0 MakeHuman assets
and the Mixamo-compatible rig, so Mixamo animations play on it directly.

Run (one character per Blender process):
  blender -b --python tools/blender/build_characters.py -- <character id> <output dir>
Ids: ba_muoi, chi_tu, hai_lua, sau_dom, ut_hoa, bay_rang, nam_lan, soldier_a, soldier_b. Clothes are recoloured in Godot (Humanoid).
"""
import os
import sys

import bpy
from bl_ext.blender_org.mpfb.services.humanservice import HumanService
from bl_ext.blender_org.mpfb.services.locationservice import LocationService
from bl_ext.blender_org.mpfb.services.targetservice import TargetService

DATA = LocationService.get_user_data()
TARGET_TRIS_BODY = 7000     # mobile budget per figure ≈ 12–14k triangles
TARGET_TRIS_ITEM = 2500     # each piece of clothing / helmet / boots (some CC0 props are 30–70k)

# MakeHuman macros: gender 0 = female … 1 = male; age 0.5 ≈ 25 years, 0.65 ≈ 40; height/weight/muscle 0–1
CHARACTERS = {
    "ba_muoi": {
        "macro": {"gender": 1.0, "age": 0.66, "muscle": 0.62, "weight": 0.42, "height": 0.42, "proportions": 0.6},
        "race": {"asian": 1.0, "african": 0.0, "caucasian": 0.0},
        "skin": "middleage_asian_male", "hair": "short04", "brows": "eyebrow007",
        "clothes": ["male_casualsuit03", "cortu_t-bar"], "dye": {"male_casualsuit03": (0.035, 0.035, 0.04)},
    },
    "chi_tu": {
        "macro": {"gender": 0.0, "age": 0.55, "muscle": 0.5, "weight": 0.4, "height": 0.36, "proportions": 0.6},
        "race": {"asian": 1.0, "african": 0.0, "caucasian": 0.0},
        "skin": "young_asian_female", "hair": "ponytail01", "brows": "eyebrow001",
        "clothes": ["female_casualsuit01", "cortu_t-bar"], "dye": {"female_casualsuit01": (0.035, 0.035, 0.04)},
    },
    "hai_lua": {
        "macro": {"gender": 1.0, "age": 0.47, "muscle": 0.55, "weight": 0.35, "height": 0.38, "proportions": 0.55},
        "race": {"asian": 1.0, "african": 0.0, "caucasian": 0.0},
        "skin": "young_asian_male", "hair": "short02", "brows": "eyebrow002",
        "clothes": ["male_casualsuit03", "cortu_t-bar"], "dye": {"male_casualsuit03": (0.035, 0.035, 0.04)},
    },
    # Allied cells in their own tunnels (Tổ Tây, Tổ Nam)
    "sau_dom": {
        "macro": {"gender": 1.0, "age": 0.55, "muscle": 0.6, "weight": 0.45, "height": 0.45, "proportions": 0.6},
        "race": {"asian": 1.0, "african": 0.0, "caucasian": 0.0},
        "skin": "young_asian_male", "hair": "short01", "brows": "eyebrow003",
        "clothes": ["male_casualsuit01", "cortu_t-bar"], "dye": {"male_casualsuit01": (0.05, 0.04, 0.035)},
    },
    "ut_hoa": {
        "macro": {"gender": 0.0, "age": 0.42, "muscle": 0.45, "weight": 0.35, "height": 0.32, "proportions": 0.6},
        "race": {"asian": 1.0, "african": 0.0, "caucasian": 0.0},
        "skin": "young_asian_female", "hair": "braid01", "brows": "eyebrow006",
        "clothes": ["female_casualsuit01", "cortu_t-bar"], "dye": {"female_casualsuit01": (0.03, 0.03, 0.03)},
    },
    "bay_rang": {
        "macro": {"gender": 1.0, "age": 0.8, "muscle": 0.45, "weight": 0.38, "height": 0.4, "proportions": 0.55},
        "race": {"asian": 1.0, "african": 0.0, "caucasian": 0.0},
        "skin": "old_asian_male", "hair": "short03", "brows": "eyebrow008",
        "clothes": ["male_casualsuit03", "cortu_t-bar"], "dye": {"male_casualsuit03": (0.04, 0.045, 0.07)},
    },
    "nam_lan": {
        "macro": {"gender": 0.0, "age": 0.6, "muscle": 0.5, "weight": 0.45, "height": 0.36, "proportions": 0.6},
        "race": {"asian": 1.0, "african": 0.0, "caucasian": 0.0},
        "skin": "middleage_asian_female", "hair": "bob01", "brows": "eyebrow009",
        "clothes": ["female_casualsuit01", "cortu_t-bar"], "dye": {"female_casualsuit01": (0.05, 0.04, 0.035)},
    },
    "soldier_a": {
        "macro": {"gender": 1.0, "age": 0.5, "muscle": 0.65, "weight": 0.5, "height": 0.62, "proportions": 0.6},
        "race": {"asian": 0.0, "african": 0.0, "caucasian": 1.0},
        "skin": "young_caucasian_male", "hair": "", "brows": "eyebrow004",  # helmet covers the hair
        "clothes": ["male_worksuit01", "culturalibre_male_boots", "mrgreaterthan_m1_helmet"], "dye": {"male_worksuit01": (0.2, 0.22, 0.12)},
    },
    "soldier_b": {
        "macro": {"gender": 1.0, "age": 0.55, "muscle": 0.7, "weight": 0.5, "height": 0.6, "proportions": 0.6},
        "race": {"asian": 0.0, "african": 1.0, "caucasian": 0.0},
        "skin": "young_african_male", "hair": "", "brows": "eyebrow005",
        "clothes": ["male_worksuit01", "culturalibre_male_boots", "mrgreaterthan_m1_helmet"], "dye": {"male_worksuit01": (0.24, 0.23, 0.14)},
    },
}


def mhclo(kind: str, name: str) -> str:
    return os.path.join(DATA, kind, name, name + ".mhclo")


def build(cid: str, out_dir: str):
    c = CHARACTERS[cid]
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    macro = TargetService.get_default_macro_info_dict()
    macro.update(c["macro"])
    macro["race"] = c["race"]
    basemesh = HumanService.create_human(macro_detail_dict=macro)
    rig = HumanService.add_builtin_rig(basemesh, "mixamo")
    HumanService.add_mhclo_asset(mhclo("eyes", "low-poly"), basemesh, asset_type="Eyes", subdiv_levels=0, material_type="MAKESKIN")
    HumanService.add_mhclo_asset(mhclo("eyebrows", c["brows"]), basemesh, asset_type="Eyebrows", subdiv_levels=0, material_type="MAKESKIN")
    HumanService.add_mhclo_asset(mhclo("eyelashes", "eyelashes01"), basemesh, asset_type="Eyelashes", subdiv_levels=0, material_type="MAKESKIN")
    if c["hair"]:
        HumanService.add_mhclo_asset(mhclo("hair", c["hair"]), basemesh, asset_type="Hair", subdiv_levels=0, material_type="MAKESKIN")
    for item in c["clothes"]:
        HumanService.add_mhclo_asset(mhclo("clothes", item), basemesh, asset_type="Clothes", subdiv_levels=0, material_type="MAKESKIN")
    skin = os.path.join(DATA, "skins", c["skin"], c["skin"] + ".mhmat")
    HumanService.set_character_skin(skin, basemesh, skin_type="MAKESKIN", material_instances=False)

    # Skin and clothes opaque (MakeHuman wires texture alpha into everything, which makes the face and
    # fabric see-through in a game engine); hair, brows and lashes keep alpha as a hard cut-out.
    for mat in bpy.data.materials:
        if not mat.use_nodes:
            continue
        cutout = any(k in mat.name.lower() for k in ("hair", "brow", "lash", "short0", "ponytail", "braid", "bob0"))
        for node in mat.node_tree.nodes:
            if node.type == "BSDF_PRINCIPLED":
                alpha = node.inputs["Alpha"]
                if not cutout:
                    for link in list(alpha.links):
                        mat.node_tree.links.remove(link)
                    alpha.default_value = 1.0
        mat.surface_render_method = "DITHERED"  # glTF: MASK (cut-out) when alpha is wired, else OPAQUE
        if hasattr(mat, "blend_method"):
            mat.blend_method = "CLIP" if cutout else "OPAQUE"
    # Dye clothes: drop the printed texture (stripes, denim) but keep the normal map, so folds remain
    for mat in bpy.data.materials:
        for item, rgb in c.get("dye", {}).items():
            if item in mat.name and mat.use_nodes:
                for node in mat.node_tree.nodes:
                    if node.type == "BSDF_PRINCIPLED":
                        base = node.inputs["Base Color"]
                        for link in list(base.links):
                            mat.node_tree.links.remove(link)
                        base.default_value = (rgb[0], rgb[1], rgb[2], 1.0)
                        node.inputs["Roughness"].default_value = 0.85
    for img in bpy.data.images:  # mobile: textures at most 1024 px
        if img.size[0] > 1024 or img.size[1] > 1024:
            img.scale(min(img.size[0], 1024), min(img.size[1], 1024))
    for m in basemesh.modifiers:  # no subdivision on export (mobile)
        if m.type == "SUBSURF":
            m.levels = 0
            m.render_levels = 0
    # Mobile budget: decimate heavy meshes (applied on export, before skinning)
    for obj in [rig] + list(rig.children_recursive):
        if obj.type != "MESH":
            continue
        tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
        target = TARGET_TRIS_BODY if obj.name == basemesh.name else TARGET_TRIS_ITEM
        if "helmet" in obj.name:
            target = 6000  # a hard round shell: decimating further breaks its silhouette
        ratio = 1.0 if tris <= target else max(0.02, target / tris)
        print("MESH", obj.name, tris, "ratio %.2f" % ratio)
        if ratio < 1.0:
            dec = obj.modifiers.new("Decimate (mobile)", "DECIMATE")
            dec.ratio = ratio
            dec.use_collapse_triangulate = True
            for i, m in enumerate(obj.modifiers):  # before the armature modifier
                if m.type == "ARMATURE":
                    obj.modifiers.move(len(obj.modifiers) - 1, i)
                    break
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    for child in rig.children_recursive:
        child.select_set(True)
    bpy.context.view_layer.objects.active = rig
    tris = 0
    deps = bpy.context.evaluated_depsgraph_get()
    for obj in [rig] + list(rig.children_recursive):
        if obj.type == "MESH":
            ev = obj.evaluated_get(deps)
            tris += sum(len(p.vertices) - 2 for p in ev.data.polygons)
    path = os.path.join(out_dir, cid + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                              export_animations=False, export_skins=True, export_image_format="WEBP")
    print("BUILT", cid, path, "approx tris", tris)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:]
    build(args[0], args[1])
