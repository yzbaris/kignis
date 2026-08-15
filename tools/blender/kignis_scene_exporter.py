bl_info = {
    "name": "Kignis Scene Exporter",
    "author": "Kignis",
    "version": (0, 1, 0),
    "blender": (3, 0, 0),
    "location": "File > Export > Kignis Scene (.json)",
    "description": "Export the current scene to the Kignis engine's JSON scene format",
    "category": "Import-Export",
}

import json
import math
import os

import bpy
from bpy.props import StringProperty
from bpy_extras.io_utils import ExportHelper, axis_conversion

# Blender is Z-up / -Y-forward. Kignis (raylib/glTF convention) is Y-up / -Z-forward.
# This is the same conversion Blender's built-in glTF/OBJ exporters use.
AXIS_CONVERSION_MATRIX = axis_conversion(
    from_forward="Y", from_up="Z", to_forward="-Z", to_up="Y"
).to_4x4()
AXIS_CONVERSION_MATRIX_INV = AXIS_CONVERSION_MATRIX.inverted()

SUPPORTED_LIGHT_TYPES = {"POINT": "point", "SUN": "sun", "SPOT": "spot"}


def custom_prop(obj, key, default=None):
    return obj.get(key, default)


def convert_transform(obj):
    # A similarity transform (A @ M @ A^-1), not a plain A @ M: the latter leaves a
    # spurious rotation on every object (even ones with zero rotation in Blender),
    # since it doesn't change the rotation's basis correctly.
    converted = AXIS_CONVERSION_MATRIX @ obj.matrix_world @ AXIS_CONVERSION_MATRIX_INV
    position, rotation_quat, scale = converted.decompose()
    euler = rotation_quat.to_euler("XYZ")

    return {
        "position": [position.x, position.y, position.z],
        "rotation": [math.degrees(euler.x), math.degrees(euler.y), math.degrees(euler.z)],
        "scale": [scale.x, scale.y, scale.z],
    }


def build_camera_entity(obj):
    return {
        "id": obj.name,
        "type": "camera",
        "transform": convert_transform(obj),
    }


def build_light_entity(obj):
    light = obj.data
    kignis_type = SUPPORTED_LIGHT_TYPES.get(light.type)
    if kignis_type is None:
        print(f"[kignis_exporter] skipping '{obj.name}': unsupported light type '{light.type}'")
        return None

    color = [max(0, min(255, round(c * 255))) for c in light.color]
    light_data = {
        "light_type": kignis_type,
        "color": color,
        "intensity": light.energy,
    }

    if kignis_type in ("point", "spot"):
        cutoff = getattr(light, "cutoff_distance", 0.0)
        if cutoff:
            light_data["range"] = cutoff

    if kignis_type == "spot":
        light_data["spot_angle"] = math.degrees(light.spot_size)

    return {
        "id": obj.name,
        "type": "light",
        "transform": convert_transform(obj),
        "light": light_data,
    }


def build_terrain_entity(obj):
    entity = {
        "id": obj.name,
        "type": "terrain",
        "transform": convert_transform(obj),
    }

    size = custom_prop(obj, "kignis_terrain_size")
    heightmap_path = custom_prop(obj, "kignis_terrain_heightmap_path")
    texture_path = custom_prop(obj, "kignis_terrain_texture_path")

    if size is None or heightmap_path is None or texture_path is None:
        print(
            f"[kignis_exporter] skipping terrain '{obj.name}': requires "
            "kignis_terrain_size, kignis_terrain_heightmap_path and "
            "kignis_terrain_texture_path custom properties"
        )
        return None

    entity["terrain"] = {
        "size": list(size),
        "heightmap_path": heightmap_path,
        "texture_path": texture_path,
    }
    return entity


def build_actor_entity(obj):
    model_id = custom_prop(obj, "kignis_model_id") or (obj.data.name if obj.data else obj.name)

    entity = {
        "id": obj.name,
        "type": "actor",
        "transform": convert_transform(obj),
        "model": {"id": model_id},
    }

    animation_state_id = custom_prop(obj, "kignis_animation_state_id")
    if animation_state_id:
        entity["animation_state_id"] = animation_state_id

    return entity


def build_entity(obj):
    if custom_prop(obj, "kignis_exclude", False):
        return None

    if obj.type == "CAMERA":
        return build_camera_entity(obj)

    if obj.type == "LIGHT":
        return build_light_entity(obj)

    if obj.type == "MESH":
        if custom_prop(obj, "kignis_type") == "terrain":
            return build_terrain_entity(obj)
        return build_actor_entity(obj)

    return None


def build_scene_dict(scene):
    bpy.context.view_layer.update()

    entities = []
    for obj in scene.objects:
        entity = build_entity(obj)
        if entity is not None:
            entities.append(entity)

    return {
        "version": custom_prop(scene, "kignis_version", "0.0.1"),
        "name": scene.name,
        "sky": {"color": custom_prop(scene, "kignis_sky_color", "ray_white")},
        "entities": entities,
    }


def default_export_path():
    if bpy.data.filepath:
        base = os.path.splitext(os.path.basename(bpy.data.filepath))[0]
        project_root = os.path.dirname(bpy.data.filepath)
        return os.path.join(project_root, "assets", "scenes", base + ".json")
    return os.path.join("assets", "scenes", "demo.json")


class EXPORT_OT_kignis_scene(bpy.types.Operator, ExportHelper):
    """Export the current scene to a Kignis engine scene JSON file"""

    bl_idname = "export_scene.kignis_json"
    bl_label = "Export Kignis Scene"

    filename_ext = ".json"
    filter_glob: StringProperty(default="*.json", options={"HIDDEN"})

    def invoke(self, context, event):
        self.filepath = default_export_path()
        return super().invoke(context, event)

    def execute(self, context):
        scene_dict = build_scene_dict(context.scene)

        os.makedirs(os.path.dirname(self.filepath), exist_ok=True)
        with open(self.filepath, "w", encoding="utf-8") as f:
            json.dump(scene_dict, f, indent=2)

        self.report({"INFO"}, f"Exported Kignis scene to {self.filepath}")
        return {"FINISHED"}


def menu_func_export(self, context):
    self.layout.operator(EXPORT_OT_kignis_scene.bl_idname, text="Kignis Scene (.json)")


classes = (EXPORT_OT_kignis_scene,)


def register():
    for cls in classes:
        bpy.utils.register_class(cls)
    bpy.types.TOPBAR_MT_file_export.append(menu_func_export)


def unregister():
    bpy.types.TOPBAR_MT_file_export.remove(menu_func_export)
    for cls in classes:
        bpy.utils.unregister_class(cls)


if __name__ == "__main__":
    register()
