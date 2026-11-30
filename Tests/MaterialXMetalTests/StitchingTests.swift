import Foundation
import Metal
import MetalSprocketsMaterialX
import Testing

@Suite(.serialized, .requiresGPU)
struct StitchingTests {
    static let document = """
    <?xml version="1.0"?>
    <materialx version="1.39">
      <nodegraph name="NG_test">
        <input name="tint" type="color3" value="0.5, 0.25, 1.0" />
        <texcoord name="uv" type="vector2" />
        <convert name="uv3" type="vector3" nodedef="ND_convert_vector2_vector3">
          <input name="in" type="vector2" nodename="uv" />
        </convert>
        <multiply name="scaled" type="color3">
          <input name="in1" type="color3" interfacename="tint" />
          <input name="in2" type="float" value="2.0" />
        </multiply>
        <mix name="blend" type="color3">
          <input name="fg" type="color3" nodename="scaled" />
          <input name="bg" type="color3" value="0, 0, 0" />
          <input name="mix" type="float" value="0.5" />
        </mix>
        <output name="out" type="color3" nodename="blend" />
      </nodegraph>
    </materialx>
    """

    /// The texture coordinates the shared test helper samples: (0, 0), (0.25, 0), (0.5, 0), (0.75, 0).
    static let sampleTexcoords: [SIMD2<Float>] = (0..<4).map { [Float($0) / 4, 0] }

    func evaluate(_ graph: StitchedGraph, device: MTLDevice) throws -> [SIMD4<Float>] {
        try graph.evaluate(at: Self.sampleTexcoords, device: device)
    }

    @Test func stitchedGraphMatchesExpectedValues() throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let document = try MaterialXDocument(data: Data(Self.document.utf8))
        let stitcher = try GraphStitcher(nodeLibrary: MetalNodeLibrary(device: device))
        let graph = try #require(document.nodeGraph("NG_test"))
        var stitched = try stitcher.stitch(graph, functionName: "materialx_graph")
        #expect(stitched.outputType == .color3)
        #expect(stitched.parameters.map(\.name) == ["tint", "scaled.in2", "blend.bg", "blend.mix"])

        // mix(bg = 0, fg = tint * 2, 0.5) = tint.
        #expect(try evaluate(stitched, device: device)[0] == [0.5, 0.25, 1, 1])

        // Parameters change without re-stitching.
        let tint = try #require(stitched.parameter("tint"))
        stitched.parameterData[tint.slot] = [1, 1, 1, 0]
        #expect(try evaluate(stitched, device: device)[0] == [1, 1, 1, 1])
    }

    /// A graph that reads only the texture coordinate keeps the full signature.
    @Test func texcoordOnlyGraph() throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let source = """
        <materialx version="1.39"><nodegraph name="g">
          <texcoord name="uv" type="vector2" />
          <convert name="uv3" type="vector3" nodedef="ND_convert_vector2_vector3"><input name="in" type="vector2" nodename="uv" /></convert>
          <output name="out" type="vector3" nodename="uv3" />
        </nodegraph></materialx>
        """
        let document = try MaterialXDocument(data: Data(source.utf8))
        let stitcher = try GraphStitcher(nodeLibrary: MetalNodeLibrary(device: device))
        let stitched = try stitcher.stitch(try #require(document.nodeGraph("g")), functionName: "materialx_graph")
        #expect(try evaluate(stitched, device: device).map(\.x) == [0, 0.25, 0.5, 0.75])
    }

    @Test func stitchedFunctionIsAMetalSprocketsVisibleFunction() throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let document = try MaterialXDocument(data: Data(Self.document.utf8))
        let stitcher = try GraphStitcher(nodeLibrary: MetalNodeLibrary(device: device))
        let stitched = try stitcher.stitch(try #require(document.nodeGraph("NG_test")), functionName: "materialx_graph")
        let function = try stitched.visibleFunction()
        #expect(function.linking == .binary)
    }

    @Test func unsupportedNodeThrows() throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let source = """
        <materialx version="1.39"><nodegraph name="g">
          <heighttonormal name="n" type="vector3" />
          <output name="out" type="vector3" nodename="n" />
        </nodegraph></materialx>
        """
        let document = try MaterialXDocument(data: Data(source.utf8))
        let stitcher = try GraphStitcher(nodeLibrary: MetalNodeLibrary(device: device))
        #expect(throws: MaterialXError.self) {
            try stitcher.stitch(try #require(document.nodeGraph("g")), functionName: "f")
        }
    }
}
