#include <raylib.h>

// We take pointers to bypass the Zig System V ABI bug
Mesh GenMeshHeightmapSafe(const Image* image, const Vector3* size) {
    // We dereference the pointers (*) right as we hand them to Raylib
    return GenMeshHeightmap(*image, *size);
}
