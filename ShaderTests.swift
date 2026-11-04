import Metal

/// The app compiles its shader at launch and falls back to a plain background if that fails,
/// so a broken shader would otherwise build and pass every other check.
@main enum ShaderTests {
    static func main() {
        guard let device = MTLCreateSystemDefaultDevice() else {
            print("SKIP: no Metal device, wave shader not compiled")
            return
        }
        do {
            let library = try device.makeLibrary(source: waveShader, options: nil)
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = library.makeFunction(name: "wave_vertex")
            descriptor.fragmentFunction = library.makeFunction(name: "wave_fragment")
            descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
            precondition(descriptor.vertexFunction != nil && descriptor.fragmentFunction != nil)
            _ = try device.makeRenderPipelineState(descriptor: descriptor)
            print("PASS: wave shader compiles and links")
        } catch {
            fatalError("Wave shader failed: \(error)")
        }
    }
}
