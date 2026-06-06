const std = @import("std");
const rl = @import("raylib");

pub fn print_bbox(model: rl.Model, pos: rl.Vector3) void {
    var bbox = rl.getModelBoundingBox(model);
    bbox.min.x += pos.x;
    bbox.min.y += pos.y;
    bbox.min.z += pos.z;
    bbox.max.x += pos.x;
    bbox.max.y += pos.y;
    bbox.max.z += pos.z;

    std.debug.print("BBox Min: x: {d:.2}, y: {d:.2}, z: {d:.2}\n", .{ bbox.min.x, bbox.min.y, bbox.min.z });

    std.debug.print("BBox Max: x: {d:.2}, y: {d:.2}, z: {d:.2}\n", .{ bbox.max.x, bbox.max.y, bbox.max.z });
}

// const debug_material = try rl.loadMaterialDefault();
// const transform = rl.Matrix{
//     .m0 = 1.0,
//     .m4 = 0.0,
//     .m8 = 0.0,
//     .m12 = 0.0,
//     .m1 = 0.0,
//     .m5 = 1.0,
//     .m9 = 0.0,
//     .m13 = 0.0,
//     .m2 = 0.0,
//     .m6 = 0.0,
//     .m10 = 1.0,
//     .m14 = 0.0,
//     .m3 = 0.0,
//     .m7 = 0.0,
//     .m11 = 0.0,
//     .m15 = 1.0,
// };
