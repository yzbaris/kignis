const std = @import("std");
const rl = @import("raylib");

extern fn GenMeshHeightmapSafe(image: *const rl.Image, size: *const rl.Vector3) rl.Mesh;

pub const Terrain = struct {
    model: rl.Model,
    heightmap_image: rl.Image,
    texture: rl.Texture2D,
    pos: rl.Vector3,
    shader: rl.Shader,
    mesh: rl.Mesh,

    pub fn init(heightmap_path: []const u8, texture_path: []const u8, pos: rl.Vector3, size: rl.Vector3, allocator: std.mem.Allocator) !Terrain {
        const heightmap_path_z = try allocator.dupeZ(u8, heightmap_path);
        defer allocator.free(heightmap_path_z);
        const height_map = try rl.loadImage(heightmap_path_z);

        const terrain_mesh = GenMeshHeightmapSafe(&height_map, &size);

        const terrain_texture_z = try allocator.dupeZ(u8, texture_path);
        defer allocator.free(terrain_texture_z);
        const terrain_texture = try rl.loadTexture(terrain_texture_z);

        const model = try rl.loadModelFromMesh(terrain_mesh);

        // --- NEW SHADER CODE ---
        // 1. Load the shader files to the GPU
        const shader = try rl.loadShader("assets/shaders/lighting.vs", "assets/shaders/lighting.fs");

        // 2. Apply the shader to the terrain model
        model.materials[0].shader = shader;
        model.materials[0].maps[@intFromEnum(rl.MaterialMapIndex.albedo)].texture = terrain_texture;

        // 3. Set the Sun's Direction (Pointing down, left, and forward)
        const sun_dir_loc = rl.getShaderLocation(shader, "sunDirection");
        var sun_dir = [3]f32{ -1.0, -1.0, -0.5 };
        rl.setShaderValue(shader, sun_dir_loc, &sun_dir, .vec3);

        // 4. Set the Sun's Color (A warm, bright white/yellow)
        const sun_color_loc = rl.getShaderLocation(shader, "sunColor");
        var sun_color = [3]f32{ 1.0, 0.9, 0.9 }; // RGB values between 0.0 and 1.0
        rl.setShaderValue(shader, sun_color_loc, &sun_color, .vec3);

        // 5. Set the Ambient Light Strength (How dark the shadows are)
        const ambient_loc = rl.getShaderLocation(shader, "ambientStrength");
        var ambient: f32 = 0.7; // 40% base brightness
        rl.setShaderValue(shader, ambient_loc, &ambient, .float);
        // -----------------------
        return Terrain{ .mesh = terrain_mesh, .model = model, .shader = shader, .heightmap_image = height_map, .texture = terrain_texture, .pos = pos };
    }

    pub fn deinit(self: *Terrain) void {
        rl.unloadModel(self.model);
        rl.unloadTexture(self.texture);
        rl.unloadImage(self.heightmap_image);
        rl.unloadShader(self.shader);
    }

    pub fn draw(self: *const Terrain) void {
        rl.drawModel(self.model, self.pos, 1.0, .red);
    }
};
