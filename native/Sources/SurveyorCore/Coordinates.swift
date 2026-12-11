/// Match RTAB-Map's rtabmap_world_T_opengl_world from app/android/jni/util.h.
/// This keeps displayed positions and external transforms in the exported map's frame.
public enum Coordinates {
    public static func rtabmapFromOpenGL(_ p: SIMD3<Double>) -> SIMD3<Double> {
        SIMD3(-p.z, -p.x, p.y)
    }
}
